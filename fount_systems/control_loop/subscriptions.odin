package control_loop

import data "data"

// Register before starting the loop, lower orders run first
subscribe_physics :: proc(loop: ^data.Loop, order: u16, run: data.Physics_Callback) {
	assert(!loop.running)
	assert(run != nil)

	register(&loop.physics, order, run)
}

// Equal orders run in registration order within each phase
subscribe :: proc(loop: ^data.Loop, phase: data.Phase, order: u16, run: data.Callback) {
	assert(!loop.running)
	assert(run != nil)

	register(&loop.phases[phase], order, run)
}

// Typed callback lists share the loop ordering rule
register :: proc(list: ^#soa[dynamic]data.Subscription($T), order: u16, run: T) {
	slot := len(list)
	_, err := append_nothing(list)
	if err != nil { panic("System registration failed") }

	// Shift only higher orders so ties stay in registration order
	for slot > 0 && list.order[slot-1] > order {
		list^[slot] = list^[slot-1]
		slot -= 1
	}

	list^[slot] = data.Subscription(T){run, order, {enabled = true, next_enabled = true}}
}

// All matching registrations change after graphics
enable :: proc(loop: ^data.Loop, target: proc(^data.Loop, $T)) {
	set_enabled(loop, target, true)
}

disable :: proc(loop: ^data.Loop, target: proc(^data.Loop, $T)) {
	set_enabled(loop, target, false)
}

@(private)
set_enabled :: proc(loop: ^data.Loop, target: proc(^data.Loop, $T), enabled: bool) {
	when T == data.Tick {
		for run, i in loop.physics.run {
			if run != target { continue }

			loop.physics.flags[i].next_enabled = enabled
			loop.toggles_pending = true
		}
	} else {
		// The same callback can be registered in both phases
		for &list in loop.phases {
			for run, i in list.run {
				if run != target { continue }

				list.flags[i].next_enabled = enabled
				loop.toggles_pending = true
			}
		}
	}
}

// Publish all requests together after the last graphics callback
@(private)
apply_toggles :: proc(loop: ^data.Loop) {
	for &flags in loop.physics.flags {
		flags.enabled = flags.next_enabled
	}
	for &list in loop.phases {
		for &flags in list.flags {
			flags.enabled = flags.next_enabled
		}
	}
	loop.toggles_pending = false
}
