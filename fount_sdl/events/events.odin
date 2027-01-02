package events

import sdl "vendor:sdl3"
import events_data "data"

when #config(FOUNT_LINK_SDL, false) {
	foreign import lib "system:fount_sdl"

	@(link_prefix = "fount_sdl_")
	foreign lib {
		quit :: proc "contextless" () -> bool ---
		poll_event :: proc "contextless" (event: ^events_data.Event) -> bool ---
		wait_event :: proc "contextless" (event: ^events_data.Event) -> bool ---
	}
} else {
	// Wake the event loop without tearing down SDL under the caller
	@(export, link_name = "fount_sdl_quit")
	quit :: proc "contextless" () -> bool {
		event := events_data.Event{type = .QUIT}
		return sdl.PushEvent(&event)
	}

	@(export, link_name = "fount_sdl_poll_event")
	poll_event :: proc "contextless" (event: ^events_data.Event) -> bool {
		return sdl.PollEvent(event)
	}

	// Blocks the main thread until an event arrives or SDL reports failure
	@(export, link_name = "fount_sdl_wait_event")
	wait_event :: proc "contextless" (event: ^events_data.Event) -> bool {
		return sdl.WaitEvent(event)
	}
}
