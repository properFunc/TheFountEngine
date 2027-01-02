package fount_api

import sdl "vendor:sdl3"

// Raw LDR blocks in row order, largest mip first, no container headers
ASTC_6x6 :: struct {
	width, height: int,
	levels: [][]u8,
	srgb: bool,
}

@(private)
astc_bytes :: proc "contextless" (image: ASTC_6x6) -> int {
	w, h := image.width, image.height
	if w <= 0 || h <= 0 || w > 65536 || h > 65536 { return 0 }
	if len(image.levels) == 0 || len(image.levels) > 17 { return 0 }
	scale := 1 << uint(len(image.levels)-1)
	if w%scale != 0 || h%scale != 0 { return 0 }
	total := 0
	for level in image.levels {
		if len(level) != ((w+5)/6)*((h+5)/6)*16 { return 0 }
		total += len(level)
		w, h = w/2, h/2
	}
	return total
}

// Only skip canonical constant UNORM blocks with zero alpha
@(private)
transparent_block :: #force_inline proc "contextless" (block: []u8) -> bool {
	return alpha_word(&block[0]) == 0xffff_ffff_ffff_fdfc && block[14] == 0 && block[15] == 0
}

astc_bounds :: proc "contextless" (image: ASTC_6x6) -> (Sprite_Bounds, bool) {
	if astc_bytes(image) == 0 { return {}, false }
	w, h := image.width, image.height
	bounds := empty_bounds(2*w, 2*h)
	for level, mip in image.levels {
		scale := 1 << uint(mip)
		cols, rows := (w+5)/6, (h+5)/6
		for y in 0..<rows {
			row := level[y*cols*16:][:cols*16]
			left, right := 0, cols
			for left < cols && transparent_block(row[left*16:]) { left += 1 }
			if left == cols { continue }
			for transparent_block(row[(right-1)*16:]) { right -= 1 }
			include_span(&bounds,
				max(0, 12*left-1)*scale, max(0, 12*y-1)*scale,
				min(2*w, 12*right+1)*scale, min(2*h, 12*(y+1)+1)*scale)
		}
		w, h = w/2, h/2
	}
	return bounds, true
}

// Borrow an idle transfer buffer for the entire compressed chain
texture_astc :: proc "contextless" (gfx: Graphics, image: ASTC_6x6, scratch: ^Stream($T, $Usage)) -> ^sdl.GPUTexture {
	if gfx == nil || gfx != scratch.gfx || scratch.mapped { return nil }
	size := astc_bytes(image)
	if size == 0 || size > int(scratch.size) { return nil }
	device := cast(^sdl.GPUDevice)gfx
	format: sdl.GPUTextureFormat = .ASTC_6x6_UNORM
	if image.srgb { format = .ASTC_6x6_UNORM_SRGB }
	if !sdl.GPUTextureSupportsFormat(device, format, .D2, {.SAMPLER}) { return nil }
	dst := cast([^]u8)sdl.MapGPUTransferBuffer(device, scratch.transfer, true)
	if dst == nil { return nil }
	offset := 0
	for level in image.levels {
		offset += copy(dst[offset:size], level)
	}
	sdl.UnmapGPUTransferBuffer(device, scratch.transfer)
	w, h := u32(image.width), u32(image.height)
	texture := sdl.CreateGPUTexture(device, {
		type=.D2, format=format, usage={.SAMPLER}, width=w, height=h,
		layer_count_or_depth=1, num_levels=u32(len(image.levels)),
	})
	if texture == nil { return nil }
	cmd := sdl.AcquireGPUCommandBuffer(device)
	if cmd != nil {
		pass := sdl.BeginGPUCopyPass(cmd)
		offset = 0
		for level, mip in image.levels {
			sdl.UploadToGPUTexture(pass, {transfer_buffer=scratch.transfer, offset=u32(offset)},
				{texture=texture, mip_level=u32(mip), w=w, h=h, d=1}, false)
			offset += len(level)
			w, h = w/2, h/2
		}
		sdl.EndGPUCopyPass(pass)
		if sdl.SubmitGPUCommandBuffer(cmd) { return texture }
	}
	sdl.ReleaseGPUTexture(device, texture)
	return nil
}
