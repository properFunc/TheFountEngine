package control_loop

import "core:time"
import data "data"

when ODIN_OS != .Freestanding {
	tick_now :: time.tick_now
	sleep :: time.sleep
}

@(private)
lap :: proc(last: ^time.Tick) -> time.Duration {
	now := tick_now()
	elapsed := time.tick_diff(last^, now)
	last^ = now
	return elapsed
}

// Physics runs at its own fixed rate between variable updates
// A false poll exits between steps, callback quit takes effect after graphics
main_loop :: proc(
	loop: ^data.Loop,
	update_framerate: i64 = data.update_framerate,
	poll: proc(^data.Loop) -> bool = nil,
) {
	assert(!loop.running)
	if update_framerate < 1 || update_framerate > 65536 {
		panic("Frame rate outside supported range")
	}

	loop.running = true
	defer loop.running = false

	clock: data.Clock
	loop.frame_index = 0
	loop.tick = -1
	loop.interpolate_delta = 0
	loop.quit = false

	last := tick_now()
	for {
		if poll != nil && !poll(loop) { return }

		physics_wait := time_until_step(clock.physics_pending, data.framerate)
		frame_wait := time_until_step(clock.frame_pending, update_framerate)

		// Callback execution already used part of this interval
		// @todo Adjust the wait to compensate for clock drift in multiplayer
		wait := min(physics_wait, frame_wait) - time.tick_diff(last, tick_now())
		if wait > 0 {
			sleep(wait)
		}

		elapsed := lap(&last)
		frame_finished := advance(loop, &clock, elapsed, update_framerate)
		if frame_finished && loop.quit { return }
	}
}

// Pending time is scaled by rate, round the wait up to a whole nanosecond
@(private)
time_until_step :: proc(pending, rate: i64) -> time.Duration {
	remaining := i64(time.Second) - pending
	return time.Duration((remaining + rate - 1) / rate)
}

@(private)
advance :: proc(
	loop: ^data.Loop,
	clock: ^data.Clock,
	elapsed: time.Duration,
	frame_rate: i64 = data.update_framerate,
) -> (frame_finished: bool) {
	// Scaling elapsed time by each rate keeps fractional ticks and frames exact
	clock.physics_pending += i64(elapsed) * data.framerate
	clock.frame_pending += i64(elapsed) * frame_rate
	clock.update_elapsed += elapsed
	clock.graphics_elapsed += elapsed

	// A blocking present can span several physics frames, each gets one fixed tick
	start := tick_now()
	for clock.physics_pending >= i64(time.Second) {
		clock.physics_pending -= i64(time.Second)
		loop.tick = clock.next_tick
		dispatch(loop, &loop.physics, loop.tick)
		clock.next_tick += 1
	}
	clock.physics_cost += lap(&start)

	if clock.frame_pending < i64(time.Second) { return false }

	// Missed presentation slots collapse into one frame
	clock.frame_pending %= i64(time.Second)
	loop.interpolate_delta = f64(clock.physics_pending) / f64(time.Second)

	// Reserve measured physics time and estimated graphics time before scheduling update
	budget := time.Second / time.Duration(frame_rate) - clock.physics_cost - clock.graphics_cost
	clock.physics_cost = 0

  // Allows the update function to budget operation
  // costs without needing a full scheduler
  // uodates are spread through multiple frames when needed
	if update_due(clock, budget) {
		update_seconds := time.duration_seconds(clock.update_elapsed)
		dispatch(loop, &loop.phases[.Update], update_seconds)
		clock.update_elapsed = 0
		clock.update_cost = smooth_cost(clock.update_cost, lap(&start))
	}

	// Graphics runs even when update keeps its elapsed time for the next frame
	graphics_seconds := time.duration_seconds(clock.graphics_elapsed)
	dispatch(loop, &loop.phases[.Graphics_Update], graphics_seconds)
	clock.graphics_elapsed = 0
	clock.graphics_cost = smooth_cost(clock.graphics_cost, time.tick_diff(start, tick_now()))

	if loop.toggles_pending {
		apply_toggles(loop)
	}
	loop.frame_index += 1
	return true
}

@(private)
dispatch :: proc(loop: ^data.Loop, list: ^#soa[dynamic]data.Subscription($T), value: $V) {
	for flags, i in list.flags {
		if flags.enabled {
			list.run[i](loop, value)
		}
	}
}

@(private)
smooth_cost :: proc(previous, sample: time.Duration) -> time.Duration {
	if previous == 0 { return sample }
	return previous + (sample - previous) / 8
}

// Carry fractional budget forward to spread skipped updates across frames
@(private)
update_due :: proc(clock: ^data.Clock, budget: time.Duration) -> bool {
	if clock.update_cost <= budget {
		clock.update_credit = 0
		clock.skipped_updates = 0
		return true
	}

	// One credit pays for one update, the skip limit can force one sooner
	clock.update_credit += f64(max(budget, 0)) / f64(clock.update_cost)
	if clock.update_credit < 1 && clock.skipped_updates < data.max_skipped_updates {
		clock.skipped_updates += 1
		return false
	}

	clock.update_credit = max(0, clock.update_credit - 1)
	clock.skipped_updates = 0
	return true
}

destroy :: proc(loop: ^data.Loop) {
	assert(!loop.running)

	delete(loop.physics)
	for &list in loop.phases {
		delete(list)
	}

	loop^ = {}
}
