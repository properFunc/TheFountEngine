package buffers_data

import gpu "fount:fount_sdl/device/data"
import sdl "vendor:sdl3"

// One owner for all handles until release
Storage :: struct {
	gfx: gpu.Graphics,
	buffer: ^sdl.GPUBuffer,
	spare: ^sdl.GPUBuffer,
	transfer: ^sdl.GPUTransferBuffer,
	size: u32,
	usage: sdl.GPUBufferUsageFlags,
	initialized: bool,
	mapped: bool,
}

// One owner from the first upload through the end of the copy pass
Uploads :: struct {
	cmd: ^sdl.GPUCommandBuffer,
	pass: ^sdl.GPUCopyPass,
}

// Half-open range of changed elements
Change :: struct {
	first, end: int,
}
