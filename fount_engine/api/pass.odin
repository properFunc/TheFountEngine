package fount_api

import sdl "vendor:sdl3"

Pass :: struct {
	clip: ^Clip,
	cmd: ^sdl.GPUCommandBuffer,
	raw: ^sdl.GPURenderPass,
	pipeline: Handle,
}

// Keep a loaded attachment on its current backing store
begin_pass :: proc "contextless" (
	frame: ^Frame, target: ^sdl.GPUTexture,
	load: sdl.GPULoadOp = .CLEAR,
	depth: ^sdl.GPUTexture = nil,
	depth_load: sdl.GPULoadOp = .CLEAR,
	depth_store: sdl.GPUStoreOp = .STORE,
	settings: ^Pass_Settings = nil,
) -> Pass {
	color := sdl.GPUColorTargetInfo{
		texture = target, load_op = load, store_op = .STORE,
		cycle = target != frame.target && load != .LOAD,
	}
	if settings != nil {
		c := settings.color
		color.clear_color = {c[0], c[1], c[2], c[3]}
		if settings.resolve != nil {
			color.store_op = .RESOLVE
			color.resolve_texture = settings.resolve
		}
	}
	info: sdl.GPUDepthStencilTargetInfo
	attachment: ^sdl.GPUDepthStencilTargetInfo
	if depth != nil {
		info = {
			texture = depth, clear_depth = 1, load_op = depth_load, store_op = depth_store,
			stencil_load_op = .DONT_CARE, stencil_store_op = .DONT_CARE, cycle = depth_load != .LOAD,
		}
		attachment = &info
	}
	raw := sdl.BeginGPURenderPass(frame.cmd, &color, 1, attachment)
	if settings != nil && settings.region.width > 0 {
		v := settings.region
		sdl.SetGPUViewport(raw, {v.x, v.y, v.width, v.height, 0, 1})
	}
	return {cmd = frame.cmd, raw = raw}
}

end_pass :: proc "contextless" (pass: ^Pass) {
	sdl.EndGPURenderPass(pass.raw)
	pass^ = {}
}

vertex_uniform :: proc "contextless" (pass: ^Pass, value: ^$T, slot: u32 = 0) {
	sdl.PushGPUVertexUniformData(pass.cmd, slot, value, size_of(T))
}

fragment_uniform :: proc "contextless" (pass: ^Pass, value: ^$T, slot: u32 = 0) {
	sdl.PushGPUFragmentUniformData(pass.cmd, slot, value, size_of(T))
}

// Bindings start at slot zero and persist until replaced within this pass
draw_now :: proc "contextless" (
	pass: ^Pass, pipeline: Handle, vertices: u32, instances: u32 = 1,
	textures: []sdl.GPUTextureSamplerBinding = nil,
	storage: ^sdl.GPUBuffer = nil,
	indirect: ^sdl.GPUBuffer = nil, indirect_offset: u32 = 0,
) {
	if indirect == nil && (instances == 0 || vertices == 0) { return }
	if pass.pipeline != pipeline {
		sdl.BindGPUGraphicsPipeline(pass.raw, pipeline)
		pass.pipeline = pipeline
	}
	if len(textures) > 0 {
		sdl.BindGPUFragmentSamplers(pass.raw, 0, raw_data(textures), u32(len(textures)))
	}
	if storage != nil {
		buffer := storage
		sdl.BindGPUVertexStorageBuffers(pass.raw, 0, &buffer, 1)
	}
	if indirect != nil {
		sdl.DrawGPUPrimitivesIndirect(pass.raw, indirect, indirect_offset, 1)
	} else {
		sdl.DrawGPUPrimitives(pass.raw, vertices, instances, 0, 0)
	}
}
