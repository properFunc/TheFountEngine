package fount_api

import sdl "vendor:sdl3"

Scope :: enum {Frame, Scene, Material, Instance}
Scopes :: bit_set[Scope]

// Selected buffers occupy consecutive slots in scope order for each shader
Resources :: struct {
	buffers: [Scope]^sdl.GPUBuffer,
	vertex, fragment: Scopes,
	// One GPUIndirectDrawCommand at a byte offset in an INDIRECT buffer
	indirect: ^sdl.GPUBuffer,
	indirect_offset: u32,
}

// The first upload is mandatory even when the initial value is unchanged
write_scope :: proc "contextless" (
	group: ^Uploads, stream: ^Stream($T, $Usage), value: ^T, changed: bool,
) -> bool {
	#assert(.GRAPHICS_STORAGE_READ in Usage)
	if group.cmd == nil || stream.mapped { return false }
	if stream.initialized && !changed { return true }
	dst := map_stream(stream)
	if dst == nil { return false }
	dst^ = value^
	return record_bytes(&stream.storage, group, stream.size)
}

@(private)
Buffer_Slots :: [len(Scope)]^sdl.GPUBuffer

@(private)
bind_scopes :: proc "contextless" (
	pass: ^Pass, bound: ^Buffer_Slots, resources: ^Resources, selected: Scopes, $vertex: bool,
) {
	first := len(bound)
	count := 0
	for scope in Scope {
		if scope not_in selected { continue }
		buffer := resources.buffers[scope]
		if bound[count] != buffer {
			first = min(first, count)
			bound[count] = buffer
		}
		count += 1
	}
	if first >= count { return }
	when vertex {
		sdl.BindGPUVertexStorageBuffers(pass.raw, u32(first), &bound[first], u32(count-first))
	} else {
		sdl.BindGPUFragmentStorageBuffers(pass.raw, u32(first), &bound[first], u32(count-first))
	}
}
