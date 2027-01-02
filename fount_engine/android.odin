#+build freestanding
package fount_engine

import platform "fount:fount_sdl"
import data "fount:fount_systems/control_loop/data"
import android "fount:fount_android/api"

Input :: android.Touch

poll_events :: proc(loop: ^data.Loop) -> bool {
	raw: platform.Event
	for platform.poll_event(&raw) {
		app := container_of(loop, App, "loop")
		event := android.translate(&app.input, raw)
		if event.kind == .Close { return false }
		if app.hooks.primary_down != nil {
			app.hooks.primary_down^ = app.input.active
			continue
		}
		quit_area := android.Area{min = {0.8, 0}, max = {1, 0.2}}
		if android.tapped(event, quit_area) { return false }
	}
	return true
}
