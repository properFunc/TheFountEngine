package platform

import sdl "vendor:sdl3"

// One device per window for now
// Create and destroy on the window thread while the window is alive
create_swapchain :: proc(window: ^sdl.Window) -> ^sdl.GPUDevice {
	device := sdl.CreateGPUDevice({.SPIRV}, ODIN_DEBUG, "vulkan")
	if device == nil { return nil }

	if !sdl.ClaimWindowForGPUDevice(device, window) {
		sdl.DestroyGPUDevice(device)
		return nil
	}

	return device
}

destroy_swapchain :: proc(device: ^sdl.GPUDevice, window: ^sdl.Window) {
	sdl.ReleaseWindowFromGPUDevice(device, window)
	sdl.DestroyGPUDevice(device)
}
