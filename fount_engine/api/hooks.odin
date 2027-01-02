package fount_api

import sdl "vendor:sdl3"

// The engine borrows the callbacks and game until shutdown returns
App_Hooks :: struct($Game: typeid) {
	state: ^Game,
	subscriptions: ^Subscriptions(Game),
	plans: []^Render_Plan,
	// Optional first finger or left button state owned by the app through shutdown
	primary_down: ^bool,
	shutdown: proc "c" (game: ^Game),
}

run_app :: proc{run_typed, run_raw}

run_typed :: proc "contextless" (hooks: ^App_Hooks($Game)) -> i32 {
	s := hooks.subscriptions
	if s == nil { return 1 }
	Session :: struct {
		hooks: ^App_Hooks(Game),
		queue: Frame_Queue,
	}
	session := Session{hooks=hooks}
	defer release_queue(&session.queue)
	defer release_render_plans(hooks)
	raw := Hooks{state = &session, primary_down = hooks.primary_down}
	raw.load = proc "c" (state: rawptr, gfx: Graphics, format: sdl.GPUTextureFormat) -> bool {
		h := (cast(^Session)state).hooks
		return start_session(h, gfx, format)
	}
	if len(s.physics) > 0 {
		raw.physics = proc "c" (state: rawptr, seconds: f32) {
			h := (cast(^Session)state).hooks
			step_physics(h, seconds)
		}
	}
	if len(s.graphics) > 0 || len(s.graphics_start) > 0 {
		raw.graphics = proc "c" (state: rawptr, frame: ^Frame) -> bool {
			session := cast(^Session)state
			return record_graphics(session.hooks, frame, &session.queue)
		}
	}
	if hooks.shutdown != nil {
		raw.shutdown = proc "c" (state: rawptr) {
			h := (cast(^Session)state).hooks
			h.shutdown(h.state)
		}
	}
	return run_raw(&raw)
}
