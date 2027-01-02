package application_data

import controls_data "fount:fount_android/controls/data"

Event_Kind :: enum {None, Close, Tap, Drag, Drag_End, Cancel}

Event :: struct {
	kind: Event_Kind,
	start, position: controls_data.Point,
}
