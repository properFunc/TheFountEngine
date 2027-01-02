package control_loop_data

Phase :: enum { Update, Graphics_Update }
Physics_Callback :: proc(loop: ^Loop, tick: Tick)
Callback :: proc(loop: ^Loop, delta_time: f64)

// Dispatch reads enabled until graphics finishes
Subscription_Flags :: bit_field u8 {
	enabled:      bool | 1,
	next_enabled: bool | 1,
}

#assert(size_of(Subscription_Flags) == 1)

Subscription :: struct($T: typeid) {
	run:   T,
	order: u16,
	flags: Subscription_Flags,
}

Loop :: struct {
	physics: #soa[dynamic]Subscription(Physics_Callback),
	phases: [Phase]#soa[dynamic]Subscription(Callback),

	frame_index: u64,
	// Latest physics tick, negative before the first dispatch
	tick: Tick,
	// Fraction of the next physics interval at presentation
	interpolate_delta: f64,

	quit: bool,
	running: bool,
	toggles_pending: bool,
}
