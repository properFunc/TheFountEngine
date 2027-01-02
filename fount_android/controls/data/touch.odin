package controls_data

import sdl "vendor:sdl3"

Point :: [2]f32

Area :: struct {
	min, max: Point,
}

// First finger owns the gesture until release or cancellation
Touch :: struct {
	active, dragging: bool,
	device: sdl.TouchID,
	finger: sdl.FingerID,
	start: Point,
}
