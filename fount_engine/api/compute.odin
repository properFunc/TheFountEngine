package fount_api

import sdl "vendor:sdl3"

Buffer :: ^sdl.GPUBuffer
Compute_Pipeline :: ^sdl.GPUComputePipeline
Indirect_Draw_Bytes :: size_of(sdl.GPUIndirectDrawCommand)

create_buffer :: proc "contextless" (gfx: Graphics, bytes: u32, usage: sdl.GPUBufferUsageFlags) -> Buffer {
	if gfx == nil || bytes == 0 || usage == {} { return nil }
	return sdl.CreateGPUBuffer(cast(^sdl.GPUDevice)gfx, {size = bytes, usage = usage})
}

release_buffer :: proc "contextless" (gfx: Graphics, buffer: Buffer) {
	if buffer != nil { sdl.ReleaseGPUBuffer(cast(^sdl.GPUDevice)gfx, buffer) }
}

// Matches dispatch with one writable buffer and optional input and uniform
create_buffer_pipeline :: proc "contextless" (
	gfx: Graphics, code: []u8, threads: [3]u32, input: bool, uniform: bool = false,
) -> Compute_Pipeline {
	if gfx == nil || len(code) == 0 || len(code) % 4 != 0 { return nil }
	for n in threads {
		if n == 0 { return nil }
	}
	return sdl.CreateGPUComputePipeline(cast(^sdl.GPUDevice)gfx, {
		code = raw_data(code),
		code_size = uint(len(code)),
		entrypoint = "main",
		format = {.SPIRV},
		num_readonly_storage_buffers = u32(input),
		num_readwrite_storage_buffers = 1,
		num_uniform_buffers = u32(uniform),
		threadcount_x = threads.x,
		threadcount_y = threads.y,
		threadcount_z = threads.z,
	})
}

release_compute_pipeline :: proc "contextless" (gfx: Graphics, pipeline: Compute_Pipeline) {
	if pipeline != nil { sdl.ReleaseGPUComputePipeline(cast(^sdl.GPUDevice)gfx, pipeline) }
}
