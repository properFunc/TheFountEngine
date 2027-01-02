package pipeline_data

import sdl "vendor:sdl3"

// SPIR-V and resource counts are borrowed for one submission
Shader :: struct {
	code: []u8,
	samplers, uniforms, buffers, storage_textures: u32,
	camera: bool,
	vertices: u32,
}

Pipeline :: struct {
	vertex, fragment: int,
	color: sdl.GPUTextureFormat,
	blend: sdl.GPUColorTargetBlendState,
	depth: sdl.GPUTextureFormat,
	depth_write: bool,
	input: sdl.GPUVertexInputState,
}

Handle :: ^sdl.GPUGraphicsPipeline
