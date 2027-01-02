package app_data

import view "fount:fount_engine/camera"
import gpu "fount:fount_sdl/device/data"
import sdl "vendor:sdl3"

Graphics :: gpu.Graphics

// The engine submits the command buffer after graphics returns
Frame :: struct {
	cmd: ^sdl.GPUCommandBuffer,
	target: ^sdl.GPUTexture,
	width, height: u32,
	interpolation: f32,
	time, delta: f64,
	index: u64,
	camera: view.Camera,
	cameras: []view.Camera,
}

// The app owns state through shutdown, including partially completed loads
Hooks :: struct {
	state: rawptr,
	load: proc "c" (state: rawptr, gfx: Graphics, format: sdl.GPUTextureFormat) -> bool,
	physics: proc "c" (state: rawptr, seconds: f32),
	graphics: proc "c" (state: rawptr, frame: ^Frame) -> bool,
	// Optional first finger or left button state owned by the app through shutdown
	primary_down: ^bool,
	shutdown: proc "c" (state: rawptr),
}
