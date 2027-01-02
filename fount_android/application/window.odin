package application

import window "fount:fount_sdl"
import controls "fount:fount_android/controls"
import controls_data "fount:fount_android/controls/data"
import application_data "data"

open :: window.open
close :: window.close
quit :: window.quit

// Borrow one touch state per window and wait past unrelated SDL events
@(export, link_name = "fount_android_wait_event")
wait_event :: proc "contextless" (touch: ^controls_data.Touch) -> (application_data.Event, bool) {
	raw: window.Event
	for window.wait_event(&raw) {
		event := translate(touch, raw)
		if event.kind != .None { return event, true }
	}
	return {}, false
}

@(export, link_name = "fount_android_translate")
translate :: proc "contextless" (touch: ^controls_data.Touch, #by_ptr raw: window.Event) -> application_data.Event {
	if raw.type == .QUIT || raw.type == .WINDOW_CLOSE_REQUESTED {
		touch^ = {}
		return {kind = .Close}
	}
	return controls.translate(touch, raw)
}
