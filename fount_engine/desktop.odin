#+build !freestanding
package fount_engine

import sdl "vendor:sdl3"
import platform "fount:fount_sdl"
import data "fount:fount_systems/control_loop/data"

Input :: struct {}

poll_events :: proc(loop: ^data.Loop) -> bool {
	raw: platform.Event
	for platform.poll_event(&raw) {
		if raw.type == .QUIT || raw.type == .WINDOW_CLOSE_REQUESTED { return false }
	}
	app := container_of(loop, App, "loop")
	if app.hooks.primary_down != nil {
		app.hooks.primary_down^ = .LEFT in sdl.GetMouseState(nil, nil)
	}
	return true
}
