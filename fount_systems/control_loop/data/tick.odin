package control_loop_data

tick_modulus :: 1000

// Keep the full tick for ordering, elapsed ticks and snapshot identity
Tick :: distinct i64

tick_number :: proc(tick: Tick) -> u16 {
	return u16(tick %% tick_modulus)
}

// A number alone identifies a tick only within half a cycle of the reference
tick_near :: proc(reference: Tick, number: u16) -> (tick: Tick, ok: bool) {
	if reference < 0 || number >= tick_modulus { return 0, false }

	half :: tick_modulus / 2
	delta := Tick(number) - Tick(tick_number(reference))
	if abs(delta) == half { return 0, false }

	if delta > half { delta -= tick_modulus }
	if delta < -half { delta += tick_modulus }

	tick = reference + delta
	return tick, tick >= 0
}
