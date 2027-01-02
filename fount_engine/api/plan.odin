package fount_api

import sdl "vendor:sdl3"

// Borrow all slices through execution, including uniform bytes
Draw :: struct {
	clip: ^Clip,
	pipeline: Handle,
	vertices, instances: u32,
	textures: []sdl.GPUTextureSamplerBinding,
	storage: ^sdl.GPUBuffer,
	resources: ^Resources,
	vertex: [2][]u8,
	fragment: []u8,
	group, camera: u8,
	world, batched: bool,
	first: u32,
}

Compute :: struct {
	pipeline: ^sdl.GPUComputePipeline,
	input, output: ^sdl.GPUBuffer,
	groups: [3]u32,
	uniform: []u8,
}

// Zero group pins a stage or draw in submission order
Stage :: Stage_Of(Draw)

Stage_Of :: struct($T: typeid) {
	group: u8,
	target, depth: ^sdl.GPUTexture,
	load, depth_load: sdl.GPULoadOp,
	depth_store: sdl.GPUStoreOp,
	settings: ^Pass_Settings,
	transfer: ^Texture_Transfer,
	draws: []T,
	compute: ^Compute,
}

reads :: proc "contextless" (stage: ^Stage_Of($T), buffer: ^sdl.GPUBuffer) -> bool {
	if stage.compute != nil { return stage.compute.input == buffer }
	for &d in stage.draws {
		if d.storage == buffer { return true }
		if r := d.resources; r != nil {
			if r.indirect == buffer { return true }
			for scope in r.vertex + r.fragment {
				if r.buffers[scope] == buffer { return true }
			}
		}
	}
	return false
}

uses_attachment :: proc "contextless" (stage: ^Stage_Of($T), texture: ^sdl.GPUTexture) -> bool {
	if texture == nil { return false }
	if stage.target == texture || stage.depth == texture || (stage.settings != nil && stage.settings.resolve == texture) { return true }
	for &d in stage.draws {
		for binding in d.textures {
			if binding.texture == texture { return true }
		}
	}
	return false
}

conflict :: proc "contextless" (a, b: ^Stage_Of($T)) -> bool {
	if a.compute != nil || b.compute != nil {
		if a.compute != nil && b.compute != nil && a.compute.output == b.compute.output { return true }
		if a.compute != nil && reads(b, a.compute.output) { return true }
		return b.compute != nil && reads(a, b.compute.output)
	}
	if a.settings != nil && uses_attachment(b, a.settings.resolve) { return true }
	if b.settings != nil && uses_attachment(a, b.settings.resolve) { return true }
	return uses_attachment(a, b.target) || uses_attachment(a, b.depth) ||
	       uses_attachment(b, a.target) || uses_attachment(b, a.depth)
}

// Move only across independent neighbors, keeping the pass list small
plan :: proc "contextless" (
	stages: []Stage_Of($T), order: []int, allow_frame := false, camera_count: int = 256, q: ^Frame_Queue = nil,
) -> bool {
	remaining := len(order)
	for &s in stages {
		when T == Draw {
			remaining -= len(s.draws)
			if remaining < 0 { return false }
		}
		for &d in s.draws {
			if int(d.camera) >= camera_count || (d.camera != 0 && !d.world) { return false }
			if d.world && len(d.vertex[int(d.batched)]) != 0 { return false }
			r := d.resources
			if r == nil { continue }
			if d.storage != nil && r.vertex != {} { return false }
			if r.indirect != nil {
				if d.batched || d.instances != 1 || r.indirect_offset%4 != 0 { return false }
			} else if r.indirect_offset != 0 { return false }
			for scope in r.vertex + r.fragment {
				if r.buffers[scope] == nil { return false }
			}
		}
		if s.transfer != nil {
			if s.group != 0 || s.compute != nil || s.target != nil || s.depth != nil || len(s.draws) != 0 { return false }
			continue
		}
		if s.compute != nil {
			c := s.compute
			if s.target != nil || s.depth != nil || len(s.draws) != 0 { return false }
			if c.pipeline == nil || c.output == nil || c.output == c.input { return false }
		} else if s.target == nil && (!allow_frame || s.group != 0) {
			return false
		}
	}
	for &s, i in stages {
		if s.group == 0 { continue }
		for j := i; j > 0 && stages[j-1].group > stages[j].group; j -= 1 {
			if conflict(&stages[j-1], &stages[j]) { break }
			stages[j-1], stages[j] = stages[j], stages[j-1]
		}
	}

	scratch: []^Draw
	at := 0
	for &s in stages {
		for i := 0; i < len(s.draws); {
			if s.draws[i].group == 0 {
				when T == Draw { order[at+i] = i }
				i += 1
				continue
			}
			end := i+1
			sorted := true
			for end < len(s.draws) && s.draws[end].group != 0 {
				when T == ^Draw {
					if s.draws[end].group < s.draws[end-1].group { sorted = false }
				}
				end += 1
			}
			when T == Draw {
				group_indices(s.draws[i:end], order[at+i:at+end], i)
			} else {
				if sorted { i = end; continue }
				if scratch == nil { scratch = reserve_storage(q, ^Draw, q.draw_count) or_return }
				group_indices(s.draws[i:end], scratch)
				copy(s.draws[i:end], scratch[:end-i])
			}
			i = end
		}
		at += len(s.draws)
	}
	return true
}
