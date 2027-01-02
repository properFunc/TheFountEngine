package fount_api

texture :: proc(id: int) -> Texture {
	images := get(Texture)
	if uint(id) >= uint(len(images)) { panic("Texture index outside provided textures") }
	return images[id]
}

buffer :: proc(id: int) -> Buffer {
	buffers := get(Buffer)
	if uint(id) >= uint(len(buffers)) { panic("Buffer index outside provided buffers") }
	return buffers[id]
}

Shader_Stage :: enum u8 {Vertex, Fragment}
Storage_Binding :: struct {
	buffer: Buffer,
	stages: bit_set[Shader_Stage; u8],
}

// Bindings are consumed by the next draw in this pass
bind :: proc{bind_texture, bind_buffer}

@(private)
bind_texture :: proc(slot: u8, pair: Texture_Binding) {
	if pair.texture == nil || pair.sampler == nil { panic("Expected a sampled texture") }
	s := pass_settings(false)
	if s == nil { return }
	n := int(slot)+1
	if n > len(s.textures) {
		items := reserve(Texture_Binding, n)
		if items == nil { return }
		copy(items, s.textures)
		s.textures = items
	}
	s.textures[slot] = pair
}

@(private)
bind_buffer :: proc(slot: Scope, binding: Storage_Binding) {
	if binding.buffer == nil || binding.stages == {} { panic("Expected a buffer and shader stages") }
	r := draw_resources()
	if r == nil { return }
	r.buffers[slot] = binding.buffer
	r.vertex -= {slot}
	r.fragment -= {slot}
	if .Vertex in binding.stages { r.vertex += {slot} }
	if .Fragment in binding.stages { r.fragment += {slot} }
}

// Select a command from a tightly packed GPU draw list
indirect :: proc(commands: Buffer, index: u32 = 0) {
	if commands == nil || index > max(u32) / Indirect_Draw_Bytes { panic("Invalid indirect draw command") }
	r := draw_resources()
	if r == nil { return }
	r.indirect = commands
	r.indirect_offset = index * Indirect_Draw_Bytes
}

@(private)
draw_resources :: proc() -> ^Resources {
	s := pass_settings(false)
	if s == nil { return nil }
	if s.resources == nil { s.resources = create(Resources) }
	return s.resources
}
