package main

import fount "fount:fount_sdl"

run :: proc "contextless" () -> i32 {
	window := fount.open("Fount", 960, 540)
	if window == nil { return 1 }
	defer fount.close(window)

	event: fount.Event
	for fount.wait_event(&event) {
		#partial switch event.type {
		case .QUIT, .WINDOW_CLOSE_REQUESTED:
			return 0
		case .FINGER_DOWN, .MOUSE_BUTTON_DOWN:
			if !fount.quit() { return 2 }
		}
	}
	return 3
}

main :: proc() {
	if run() != 0 { panic("Window test failed") }
}
