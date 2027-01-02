package pipeline

import sdl "vendor:sdl3"

// Validated SPIR-V with one main entry and scalar SDL bindings
@(private)
reflect :: proc "contextless" (code: []u8, stage: sdl.GPUShaderStage, info: ^sdl.GPUShaderCreateInfo, infer: bool) -> bool {
	if len(code) < 20 || len(code)%4 != 0 { return false }
	word :: proc "contextless" (b: []u8, i: int) -> u32 {
		return u32(b[i]) | u32(b[i+1])<<8 | u32(b[i+2])<<16 | u32(b[i+3])<<24
	}
	if word(code, 0) != 0x07230203 { return false }
	bound := word(code, 12)
	if bound == 0 || bound > 4194303 { return false }
	Kind :: enum u8 {Unknown, Uniform, Buffer, Image, Sampler}
	Id :: struct {kind: Kind, set, binding: u8}
	ptr := sdl.calloc(uint(bound), size_of(Id))
	if ptr == nil { return false }
	defer sdl.free(ptr)
	ids := (cast([^]Id)ptr)[:bound]
	model: u32 = stage == .VERTEX ? 0 : 4
	base: u8 = stage == .VERTEX ? 1 : 3
	found := false
	masks: [2]u64
	for i := 20; i < len(code); {
		header := word(code, i)
		op, size := header & 65535, int(header >> 16)*4
		if size == 0 || size > len(code)-i { return false }
		if op == 54 { break } // OpFunction
		inst := code[i:i+size]
		i += size
		if op == 15 && size >= 20 && word(inst,4) == model && string(inst[12:17]) == "main\x00" {
			found = true
			if !infer { return true }
		}
		if !infer || size < 12 { continue }
		a, b := word(inst,4), word(inst,8)
		switch op {
		case 71: // OpDecorate
			if a >= bound { return false }
			switch b {
			case 2: ids[a].kind = .Uniform
			case 3: ids[a].kind = .Buffer
			case 33, 34:
				if size < 16 || word(inst,12) >= 64 { return false }
				value := u8(word(inst,12)+1)
				if b == 33 { ids[a].binding = value } else { ids[a].set = value }
			}
		case 25, 27: // OpTypeImage and OpTypeSampledImage
			if a >= bound { return false }
			ids[a].kind = op == 25 ? .Image : .Sampler
		case 32: // OpTypePointer
			if size < 16 || a >= bound || word(inst,12) >= bound { return false }
			ids[a].kind = ids[word(inst,12)].kind
			if b == 12 { ids[a].kind = .Buffer }
		case 59: // OpVariable
			if a >= bound || b >= bound { return false }
			id := ids[b]
			if id.set == 0 && id.binding == 0 { continue }
			if id.binding == 0 || id.set < base || id.set > base+1 { return false }
			slot := u64(1) << (id.binding-1)
			mask := &masks[id.set-base]
			if mask^ & slot != 0 { return false }
			mask^ |= slot
			kind := ids[a].kind
			if (kind == .Uniform) != (id.set == base+1) { return false }
			switch kind {
			case .Uniform: info.num_uniform_buffers += 1
			case .Buffer: info.num_storage_buffers += 1
			case .Sampler: info.num_samplers += 1
			case .Image: info.num_storage_textures += 1
			case .Unknown: return false
			}
		}
	}
	for mask in masks {
		if mask & (mask+1) != 0 { return false }
	}
	return found
}
