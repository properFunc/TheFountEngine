#+build !freestanding
package control_loop

import "core:testing"
import "core:time"
import data "data"

trace: [dynamic; 10]int

@(test)
execution_order :: proc(t: ^testing.T) {
	loop: data.Loop
	defer destroy(&loop)
	trace = {}

	subscribe(&loop, .Graphics_Update, 0, proc(f: ^data.Loop, dt: f64) { append(&trace, 5) })
	subscribe(&loop, .Update, 20, proc(f: ^data.Loop, dt: f64) { append(&trace, 3) })
	subscribe(&loop, .Update, 20, proc(f: ^data.Loop, dt: f64) { append(&trace, 4) })
	subscribe(&loop, .Update, 10, proc(f: ^data.Loop, dt: f64) { append(&trace, 2) })
	subscribe_physics(&loop, 100, proc(f: ^data.Loop, tick: data.Tick) { append(&trace, 1) })

	clock: data.Clock
	frame_ns := (time.Second + data.framerate - 1) / data.framerate
	advance(&loop, &clock, frame_ns, data.framerate)
	advance(&loop, &clock, frame_ns, data.framerate)
	testing.expect_value(t, len(trace), 10)
	for value, i in trace {
		testing.expect_value(t, value, i % 5 + 1)
	}
}

@(test)
quit_between_frames :: proc(t: ^testing.T) {
	loop: data.Loop
	defer destroy(&loop)
	clock: data.Clock

	subscribe_physics(&loop, 0, proc(loop: ^data.Loop, tick: data.Tick) {
		loop.quit = true
	})

	// The first physics tick arrives before the first 60 Hz frame
	finished := advance(&loop, &clock, 12 * time.Millisecond, 60)
	testing.expect(t, loop.quit && !finished)

	finished = advance(&loop, &clock, 5 * time.Millisecond, 60)
	testing.expect(t, finished && loop.frame_index == 1)
}

@(test)
fixed_ticks :: proc(t: ^testing.T) {
	loop: data.Loop
	clock: data.Clock

	// One slow presentation interval spans more than the old eight-tick cap
	advance(&loop, &clock, 100 * time.Millisecond, 10)
	testing.expect_value(t, loop.tick, data.Tick(8))
	testing.expect_value(t, loop.frame_index, u64(1))
	testing.expect_value(t, clock.physics_pending, i64(0))

	advance(&loop, &clock, 0, 10)
	testing.expect_value(t, loop.tick, data.Tick(8))
}

present_trace: [dynamic; 10]int

@(test)
blocking_present :: proc(t: ^testing.T) {
	loop: data.Loop
	defer destroy(&loop)
	clock: data.Clock
	present_trace = {}

	subscribe_physics(&loop, 0, proc(loop: ^data.Loop, tick: data.Tick) {
		append(&present_trace, int(tick))
	})
	subscribe(&loop, .Graphics_Update, 0, proc(loop: ^data.Loop, dt: f64) {
		append(&present_trace, -1)
	})

	// Two 60 Hz presents span three separate 90 Hz ticks
	frame := (time.Second + 59) / 60
	advance(&loop, &clock, frame, 60)
	advance(&loop, &clock, frame, 60)

	expected := [?]int{0, -1, 1, 2, -1}
	testing.expect_value(t, len(present_trace), len(expected))
	for value, i in present_trace {
		testing.expect_value(t, value, expected[i])
	}
}

calls: int

@(test)
toggle_after_graphics :: proc(t: ^testing.T) {
	loop: data.Loop
	defer destroy(&loop)
	calls = 0

	target :: proc(f: ^data.Loop, dt: f64) { calls += 1 }
	physics :: proc(f: ^data.Loop, tick: data.Tick) { calls += 1 }

	// Disabling during the first tick must leave the entire frame intact
	subscribe_physics(&loop, 10, physics)
	subscribe_physics(&loop, 0, proc(f: ^data.Loop, tick: data.Tick) {
		if tick == 0 {
			disable(f, physics)
			disable(f, target)
		}
	})

	for phase in data.Phase {
		subscribe(&loop, phase, 10, target)
	}

	// Conflicting requests in graphics resolve before the third frame
	subscribe(&loop, .Graphics_Update, 0, proc(f: ^data.Loop, dt: f64) {
		if f.frame_index == 1 {
			disable(f, target)
			enable(f, target)
			enable(f, physics)
		}
	})

	clock: data.Clock
	elapsed := (2 * time.Second + data.framerate - 1) / data.framerate
	advance(&loop, &clock, elapsed, data.framerate)
	testing.expect_value(t, calls, 4)
	advance(&loop, &clock, elapsed, data.framerate)
	testing.expect_value(t, calls, 4)
	advance(&loop, &clock, elapsed, data.framerate)
	testing.expect_value(t, calls, 8)
}

update_dt, graphics_dt: f64

@(test)
independent_deltas :: proc(t: ^testing.T) {
	loop: data.Loop
	defer destroy(&loop)
	clock: data.Clock
	update_dt, graphics_dt = 0, 0
	subscribe(&loop, .Update, 0, proc(l: ^data.Loop, dt: f64) { update_dt = dt })
	subscribe(&loop, .Graphics_Update, 0, proc(l: ^data.Loop, dt: f64) { graphics_dt = dt })

	clock.update_cost = time.Millisecond
	clock.graphics_cost = 6 * time.Millisecond
	advance(&loop, &clock, 5 * time.Millisecond, 200)
	testing.expect_value(t, update_dt, 0.0)
	testing.expect_value(t, graphics_dt, 0.005)

	clock.graphics_cost = 0
	advance(&loop, &clock, 5 * time.Millisecond, 200)
	testing.expect_value(t, update_dt, 0.010)
	testing.expect_value(t, graphics_dt, 0.005)
	advance(&loop, &clock, 15 * time.Millisecond, 200)
	testing.expect_value(t, loop.frame_index, u64(3))
	testing.expect_value(t, graphics_dt, 0.015)
}

@(test)
independent_rates :: proc(t: ^testing.T) {
	rates := [?]i64{1, 10, 60, 200}
	for frame_rate in rates {
		loop: data.Loop
		clock: data.Clock
		for _ in 0..<1000 {
			advance(&loop, &clock, time.Millisecond, frame_rate)
		}
		testing.expect_value(t, clock.next_tick, data.Tick(data.framerate))
		testing.expect_value(t, loop.frame_index, u64(frame_rate))
	}
}

@(test)
fractional_budget :: proc(t: ^testing.T) {
	clock := data.Clock{update_cost = 4 * time.Millisecond}
	for i in 0..<12 {
		testing.expect_value(t, update_due(&clock, 3 * time.Millisecond), i % 4 != 0)
	}
	for i in 0..<6 {
		testing.expect_value(t, update_due(&clock, 0), i % 3 == 2)
	}
}

@(test)
interpolation_fraction :: proc(t: ^testing.T) {
	loop: data.Loop
	clock: data.Clock
	clock.frame_pending = i64(time.Second)
	clock.physics_pending = i64(time.Second) / 2
	advance(&loop, &clock, 0)
	testing.expect_value(t, loop.interpolate_delta, 0.5)

	clock.frame_pending = i64(time.Second)
	clock.physics_pending = i64(time.Second) * 9 + i64(time.Second) / 4
	advance(&loop, &clock, 0)
	testing.expect_value(t, loop.interpolate_delta, 0.25)
}

@(test)
tick_wrap :: proc(t: ^testing.T) {
	loop: data.Loop
	clock := data.Clock{next_tick = 998}

	advance(&loop, &clock, 12 * time.Millisecond)
	saved := loop.tick
	testing.expect_value(t, data.tick_number(saved), u16(998))

	advance(&loop, &clock, 55 * time.Millisecond)
	testing.expect_value(t, data.tick_number(loop.tick), u16(3))
	testing.expect_value(t, loop.tick - saved, data.Tick(5))

	rollback, ok := data.tick_near(loop.tick, 998)
	testing.expect(t, ok && rollback == saved)
	replay, found := data.tick_near(saved, 3)
	testing.expect(t, found && replay == loop.tick)

	invalid := [?]u16{503, 1000}
	for number in invalid {
		_, valid := data.tick_near(loop.tick, number)
		testing.expect(t, !valid)
	}
}
