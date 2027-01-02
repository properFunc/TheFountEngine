#+build !freestanding
package fount_android

import "core:testing"
import "controls"
import controls_data "controls/data"
import sdl "vendor:sdl3"

@(test)
gesture :: proc(t: ^testing.T) {
	touch: Touch
	raw: sdl.Event
	raw.type = .FINGER_DOWN
	raw.tfinger.x = 0.9
	raw.tfinger.y = 0.1
	translate(&touch, raw)
	raw.type = .FINGER_UP
	raw.tfinger.x = 0.903
	tap := translate(&touch, raw)
	testing.expect(t, tap.kind == .Tap && tap.position == Point{0.903, 0.1})

	raw.type = .FINGER_DOWN
	translate(&touch, raw)
	raw.type = .FINGER_MOTION
	raw.tfinger.x = 0.5
	testing.expect(t, translate(&touch, raw).kind == .Drag)
	raw.type = .FINGER_UP

	// Another finger cannot release the active drag
	raw.tfinger.fingerID = 2
	testing.expect(t, translate(&touch, raw).kind == .None)
	raw.tfinger.fingerID = 0
	raw.tfinger.x = 0.903
	testing.expect(t, translate(&touch, raw).kind == .Drag_End)

	raw.type = .FINGER_DOWN
	translate(&touch, raw)
	raw.type = .FINGER_CANCELED
	testing.expect(t, translate(&touch, raw).kind == .Cancel)
	raw.type = .FINGER_UP
	testing.expect(t, translate(&touch, raw).kind == .None)

	raw.type = .WINDOW_CLOSE_REQUESTED
	testing.expect(t, translate(&touch, raw).kind == .Close)
}

@(test)
tap_area :: proc(t: ^testing.T) {
	area := controls_data.Area{min = {0.8, 0}, max = {1, 0.2}}
	testing.expect(t, controls.tapped({kind = .Tap, position = {0.8, 0.2}}, area))
	testing.expect(t, !controls.tapped({kind = .Tap, position = {0.7, 0.1}}, area))
	testing.expect(t, !controls.tapped({kind = .Drag_End, position = {0.9, 0.1}}, area))
}
