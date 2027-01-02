package pipeline

import sdl "vendor:sdl3"
import data "data"

// Submit into empty slots in declaration order or roll back the entire batch
@(export, link_name = "fount_create_pipelines")
create_pipelines :: proc "contextless" (device: ^sdl.GPUDevice, shaders: []data.Shader, specs: []data.Pipeline, out: []data.Handle) -> bool {
	if len(out) != len(specs) { return false }
	for handle in out {
		if handle != nil { return false }
	}
	if len(specs) == 0 { return true }
	if len(shaders) == 0 { return false }

	// Keep mutable state separate from borrowed descriptions
	Slot :: struct {
		handle: ^sdl.GPUShader,
		last: int,
		stage: sdl.GPUShaderStage,
	}
	memory := sdl.calloc(uint(len(shaders)), size_of(Slot))
	if memory == nil { return false }
	defer sdl.free(memory)
	slots := (cast([^]Slot)memory)[:len(shaders)]
	for spec, i in specs {
		if uint(spec.vertex) >= uint(len(shaders)) || uint(spec.fragment) >= uint(len(shaders)) ||
		   spec.vertex == spec.fragment ||
		   spec.color == .INVALID || (spec.depth_write && spec.depth == .INVALID) {
			sdl.Log("Invalid pipeline description %d", i32(i))
			return false
		}
		for index, j in ([2]int{spec.vertex, spec.fragment}) {
			slot := &slots[index]
			stage: sdl.GPUShaderStage = j == 0 ? .VERTEX : .FRAGMENT
			if slot.last != 0 && slot.stage != stage { return false }
			slot.stage = stage
			slot.last = i+1
		}
	}

	built := 0
	defer {
		if built != len(specs) {
			release(device, out[:built])
			for slot in slots {
				if slot.handle != nil { sdl.ReleaseGPUShader(device, slot.handle) }
			}
		}
	}

	for spec, i in specs {
		stages := [2]int{spec.vertex, spec.fragment}
		for index in stages {
			slot := &slots[index]
			if slot.handle != nil { continue }
			shader := &shaders[index]
			info := sdl.GPUShaderCreateInfo{
				code = raw_data(shader.code), code_size = uint(len(shader.code)), entrypoint = "main",
				format = {.SPIRV}, stage = slot.stage,
				num_samplers = shader.samplers, num_uniform_buffers = shader.uniforms,
				num_storage_buffers = shader.buffers, num_storage_textures = shader.storage_textures,
			}
			infer := shader.samplers | shader.uniforms | shader.buffers | shader.storage_textures == 0
			if !infer && shader.camera { info.num_uniform_buffers += 1 }
			if !reflect(shader.code, slot.stage, &info, infer) { return false }
			if shader.camera && (slot.stage != .VERTEX || info.num_uniform_buffers == 0 || info.num_uniform_buffers > 2) { return false }
			slot.handle = sdl.CreateGPUShader(device, info)
			if slot.handle == nil {
				sdl.Log("Shader %d failed: %s", i32(index), sdl.GetError())
				return false
			}
		}

		color := sdl.GPUColorTargetDescription{format = spec.color, blend_state = spec.blend}
		depth := spec.depth != .INVALID
		out[i] = sdl.CreateGPUGraphicsPipeline(device, {
			vertex_shader = slots[spec.vertex].handle,
			fragment_shader = slots[spec.fragment].handle,
			vertex_input_state = spec.input, primitive_type = .TRIANGLELIST,
			rasterizer_state = {enable_depth_clip = true},
			depth_stencil_state = {
				enable_depth_test = depth, enable_depth_write = spec.depth_write, compare_op = .LESS,
			},
			target_info = {
				color_target_descriptions = &color, num_color_targets = 1,
				has_depth_stencil_target = depth, depth_stencil_format = spec.depth,
			},
		})
		if out[i] == nil {
			sdl.Log("Pipeline %d failed: %s", i32(i), sdl.GetError())
			return false
		}
		built += 1
		for index in stages {
			slot := &slots[index]
			if slot.last == i+1 {
				sdl.ReleaseGPUShader(device, slot.handle)
				slot.handle = nil
			}
		}
	}
	return true
}

@(export, link_name = "fount_release")
release :: proc "contextless" (device: ^sdl.GPUDevice, handles: []data.Handle) {
	for &handle in handles {
		if handle != nil {
			sdl.ReleaseGPUGraphicsPipeline(device, handle)
			handle = nil
		}
	}
}
