package fount_api

import sdl "vendor:sdl3"

draw :: proc{draw_now, describe_draw, describe_program}

describe_program :: proc "contextless" (
	program: Program, vertices: u32 = max(u32), instances: u32 = 1,
	textures: []Texture_Binding = nil, storage: ^sdl.GPUBuffer = nil,
	vertex: []u8 = nil, fragment: []u8 = nil, vertex1: []u8 = nil,
	resources: ^Resources = nil, group: u8 = 0, reorderable := false, camera: u8 = 0,
) -> Draw {
	d := describe_draw(program.handle, vertices, instances, textures, storage, vertex, fragment, vertex1, resources, group, program.camera, camera)
	if vertices == max(u32) { d.vertices = program.vertices }
	if program.camera && len(vertex1) == 0 { d.vertex = {nil, vertex} }
	if reorderable && group == 0 { d.group = program.key }
	return d
}

describe_draw :: proc "contextless" (
	pipeline: Handle, vertices: u32, instances: u32 = 1,
	textures: []sdl.GPUTextureSamplerBinding = nil, storage: ^sdl.GPUBuffer = nil,
	vertex: []u8 = nil, fragment: []u8 = nil, vertex1: []u8 = nil, resources: ^Resources = nil, group: u8 = 0,
	world: bool = false, camera: u8 = 0,
) -> Draw {
	return {
		pipeline=pipeline, vertices=vertices, instances=instances, textures=textures, storage=storage,
		vertex={vertex, vertex1}, fragment=fragment, resources=resources, group=group, world=world, camera=camera,
	}
}

render :: proc "contextless" (
	target: ^sdl.GPUTexture, draws: []Draw = nil, load: sdl.GPULoadOp = .CLEAR,
	depth: ^sdl.GPUTexture = nil, depth_load: sdl.GPULoadOp = .CLEAR,
	depth_store: sdl.GPUStoreOp = .STORE, group: u8 = 0,
) -> Stage {
	return {
		target=target, draws=draws, load=load, depth=depth,
		depth_load=depth_load, depth_store=depth_store, group=group,
	}
}
