package fount_api

import "core:mem"
import sdl "vendor:sdl3"

uniform :: proc "contextless" (value: ^$T) -> []u8 {
	return (cast([^]u8)value)[:size_of(T)]
}

@(private)
Uniform_State :: struct {
	vertex: [2][]u8,
	fragment, compute: []u8,
}

// Each slot persists for the command buffer, including across pass boundaries
@(private)
uniform_changed :: proc "contextless" (previous: ^[]u8, bytes: []u8) -> bool {
	if len(bytes) == 0 { return false }
	if len(previous^) == len(bytes) {
		if raw_data(previous^) == raw_data(bytes) || mem.compare(previous^, bytes) == 0 { return false }
	}
	previous^ = bytes
	return true
}

dispatch :: proc "contextless" (frame: ^Frame, c: ^Compute, uniforms: ^Uniform_State) {
	output := sdl.GPUStorageBufferReadWriteBinding{buffer = c.output}
	pass := sdl.BeginGPUComputePass(frame.cmd, nil, 0, &output, 1)
	sdl.BindGPUComputePipeline(pass, c.pipeline)
	if c.input != nil { sdl.BindGPUComputeStorageBuffers(pass, 0, &c.input, 1) }
	if uniform_changed(&uniforms.compute, c.uniform) {
		sdl.PushGPUComputeUniformData(frame.cmd, 0, raw_data(c.uniform), u32(len(c.uniform)))
	}
	sdl.DispatchGPUCompute(pass, c.groups.x, c.groups.y, c.groups.z)
	sdl.EndGPUComputePass(pass)
}

same_bindings :: proc "contextless" (bound, required: []sdl.GPUTextureSamplerBinding) -> bool {
	if len(required) > len(bound) { return false }
	for pair, i in required {
		if pair != bound[i] { return false }
	}
	return true
}

@(private)
push_draw_uniforms :: proc "contextless" (
	frame: ^Frame, uniforms: ^Uniform_State, vertex: [2][]u8, fragment: []u8,
	camera: u8, world, batched: bool, first: ^u32,
) {
	values := vertex
	if batched { values[0] = uniform(first) }
	if world { values[int(batched)] = uniform(&camera_at(frame, camera).projection) }
	for bytes, slot in values {
		if uniform_changed(&uniforms.vertex[slot], bytes) {
			sdl.PushGPUVertexUniformData(frame.cmd, u32(slot), raw_data(bytes), u32(len(bytes)))
		}
	}
	if uniform_changed(&uniforms.fragment, fragment) {
		sdl.PushGPUFragmentUniformData(frame.cmd, 0, raw_data(fragment), u32(len(fragment)))
	}
}

render_stage :: proc "contextless" (frame: ^Frame, s: ^Stage, order: []int, uniforms: ^Uniform_State) {
	pass := begin_pass(frame, s.target, s.load, s.depth, s.depth_load, s.depth_store, s.settings)
	defer end_pass(&pass)
	bound: []sdl.GPUTextureSamplerBinding
	vertex, fragment: Buffer_Slots
	for index in order {
		d := &s.draws[index]
		if d.instances == 0 || d.vertices == 0 { continue }
		apply_clip(&pass, frame, s.settings, d.clip)
		push_draw_uniforms(frame, uniforms, d.vertex, d.fragment, d.camera, d.world, d.batched, &d.first)
		textures := d.textures
		if same_bindings(bound, textures) {
			textures = nil
		} else {
			bound = textures
		}
		indirect: ^sdl.GPUBuffer
		offset: u32
		if r := d.resources; r != nil {
			indirect, offset = r.indirect, r.indirect_offset
			bind_scopes(&pass, &vertex, r, r.vertex, true)
			bind_scopes(&pass, &fragment, r, r.fragment, false)
		}
		storage := d.storage
		if storage == vertex[0] {
			storage = nil
		} else if storage != nil {
			vertex[0] = storage
		}
		draw_now(&pass, d.pipeline, d.vertices, d.instances, textures, storage, indirect, offset)
	}
}

execute :: proc{execute_stages, execute_prepared}

// Scratch needs one index per draw and the stage list is reordered in place
execute_stages :: proc "contextless" (frame: ^Frame, stages: []Stage, scratch: []int = nil) -> bool {
	local: [256]int = ---
	order := scratch != nil ? scratch : local[:]
	if frame.cmd == nil || !plan(stages, order, camera_count=max(1, len(frame.cameras))) { return false }
	uniforms: Uniform_State
	at := 0
	for &s in stages {
		if s.transfer != nil {
			transfer_texture(frame, s.transfer)
		} else if s.compute != nil {
			dispatch(frame, s.compute, &uniforms)
		} else {
			render_stage(frame, &s, order[at:at+len(s.draws)], &uniforms)
			at += len(s.draws)
		}
	}
	return true
}
