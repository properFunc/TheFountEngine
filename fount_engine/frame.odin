package fount_engine

import sdl "vendor:sdl3"
import camera "camera"
import api "fount:fount_engine/api/data"
import data "fount:fount_systems/control_loop/data"

physics :: proc(loop: ^data.Loop, tick: data.Tick) {
	app := container_of(loop, App, "loop")
	app.hooks.physics(app.hooks.state, 1.0 / f32(data.framerate))
}

graphics :: proc(loop: ^data.Loop, seconds: f64) {
	app := container_of(loop, App, "loop")
	app.graphics_time += seconds
	if !present(app, seconds) {
		sdl.Log("Frame failed: %s", sdl.GetError())
		app.status = 4
		loop.quit = true
	}
}

present :: proc(app: ^App, seconds: f64) -> bool {
	frame := api.Frame{interpolation = f32(app.loop.interpolate_delta)}
	frame.cmd = sdl.AcquireGPUCommandBuffer(app.device)
	if frame.cmd == nil { return false }
	if !sdl.WaitAndAcquireGPUSwapchainTexture(frame.cmd, app.window, &frame.target, &frame.width, &frame.height) {
		_ = sdl.CancelGPUCommandBuffer(frame.cmd)
		return false
	}

	// Acquiring a swapchain image commits us to submitting this buffer
	ok := true
	if frame.target != nil {
		frame.time, frame.delta, frame.index = app.graphics_time, seconds, app.frame_index
		app.frame_index += 1
		frame.camera = camera.perspective(frame.width, frame.height)
		ok = app.hooks.graphics(app.hooks.state, &frame)
	}
	return sdl.SubmitGPUCommandBuffer(frame.cmd) && ok
}
