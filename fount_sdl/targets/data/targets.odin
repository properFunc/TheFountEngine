package targets_data

import sdl "vendor:sdl3"

// Scale applies to each axis
Scale :: enum u8 {Full = 0, Half = 1, Quarter = 2}

Target :: struct {
	format: sdl.GPUTextureFormat,
	scale: Scale,
}

// Round odd dimensions down without producing an empty attachment
dimensions :: proc "contextless" (width, height: u32, scale: Scale) -> (w, h: u32) {
	return max(1, width >> u8(scale)), max(1, height >> u8(scale))
}
