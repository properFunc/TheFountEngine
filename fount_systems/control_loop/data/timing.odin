package control_loop_data

import "core:time"
import fixed "fount:fount_math/common/data"

framerate :: 90
update_framerate :: 200
max_skipped_updates :: 2
#assert(framerate > 0 && framerate <= 65536)
tick_time :: fixed.Q16((65536 + framerate / 2) / framerate)

Clock :: struct {
	next_tick: Tick,

	// Each accumulator reaches one step at a billion scaled nanoseconds
	physics_pending: i64,
	frame_pending: i64,

	update_elapsed: time.Duration,
	graphics_elapsed: time.Duration,

	// Physics accumulates this frame, update and graphics are smoothed estimates
	physics_cost: time.Duration,
	update_cost: time.Duration,
	graphics_cost: time.Duration,
	update_credit: f64,
	skipped_updates: int,
}
