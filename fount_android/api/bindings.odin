package android_api

import window "fount:fount_sdl"
import controls_data "fount:fount_android/controls/data"
import application_data "fount:fount_android/application/data"

Touch :: controls_data.Touch
Area :: controls_data.Area
Event :: application_data.Event

// Archive and caller must share the Odin target and event layout
foreign import lib "system:fount_android"

@(link_prefix = "fount_android_")
foreign lib {
	translate :: proc "contextless" (touch: ^Touch, #by_ptr raw: window.Event) -> Event ---
	wait_event :: proc "contextless" (touch: ^Touch) -> (Event, bool) ---
	tapped :: proc "contextless" (event: Event, area: Area) -> bool ---
}
