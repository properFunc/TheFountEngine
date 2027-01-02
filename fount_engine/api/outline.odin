package fount_api

import "base:intrinsics"

// Fan vertices use packed UV pairs in four std140 vec4 slots
Sprite_Outline :: struct {
	points: [8][2]f32,
	vertices: u32,
	min_area: f32,
}

@(private)
unit_quad := Sprite_Outline{
	points={1={1,0}, 2={1,1}, 3={0,1}},
	vertices=6, min_area=0.5,
}

@(private)
alpha_word :: #force_inline proc "contextless" (p: ^$Pixel) -> u64 {
	word := u64(intrinsics.unaligned_load(cast(^u64le)p))
	when Pixel == [4]u8 { return word & 0xff00_0000_ff00_0000 }
	else { return word }
}

@(private)
has_alpha :: #force_inline proc "contextless" (p: $Pixel) -> bool {
	when Pixel == [4]u8 { return p[3] != 0 }
	else { return p != 0 }
}

// Bake alongside the texture, using the highest mip the sampler can access
Sprite_Bounds :: struct {
	width, height: i32,
	left, top, right, bottom: i32,
	min_sum, max_sum, min_diff, max_diff: i32,
}

fit_sprite :: proc "contextless" (alpha: []u8, width, height: int) -> (shape: Sprite_Outline, ok: bool) {
	bounds := sprite_bounds(alpha, width, height) or_return
	return sprite_outline(bounds), true
}

// Clamped bilinear sampling with power of two reductions
sprite_bounds :: proc "contextless" (
	alpha: []$Pixel, width, height: int, max_mip: u32 = 0,
) -> (Sprite_Bounds, bool) {
	#assert(Pixel == u8 || Pixel == [4]u8)
	if width <= 0 || height <= 0 || width > 65536 || height > 65536 { return {}, false }
	if len(alpha) != width*height || max_mip > 16 { return {}, false }
	scale := 1 << max_mip
	if width%scale != 0 || height%scale != 0 { return {}, false }
	// Last occupied texel in a reduction block plus half a filtered texel
	pad := 3*scale-2
	w, h := 2*width, 2*height
	if has_alpha(alpha[0]) && has_alpha(alpha[width-1]) && has_alpha(alpha[len(alpha)-width]) && has_alpha(alpha[len(alpha)-1]) {
		return {i32(w), i32(h), 0, 0, i32(w), i32(h), 0, i32(w+h), -i32(h), i32(w)}, true
	}
	bounds := empty_bounds(w, h)
	Lanes :: 8/size_of(Pixel)
	Bits :: 8*size_of(Pixel)
	for y in 0..<height {
		row := alpha[y*width:][:width]
		x0, x1 := 0, width
		if width >= Lanes {
			// Overlap the last word without crossing a row
			first := alpha_word(&row[0])
			for first == 0 && x0 < width-Lanes {
				x0 = min(width-Lanes, x0+Lanes)
				first = alpha_word(&row[x0])
			}
			if first == 0 { continue }
			x0 += int(intrinsics.count_trailing_zeros(first))/Bits

			last := alpha_word(&row[width-Lanes])
			for last == 0 {
				x1 = max(Lanes, x1-Lanes)
				last = alpha_word(&row[x1-Lanes])
			}
			x1 -= int(intrinsics.count_leading_zeros(last))/Bits
		} else {
			for x0 < width && !has_alpha(row[x0]) { x0 += 1 }
			if x0 == width { continue }
			for !has_alpha(row[x1-1]) { x1 -= 1 }
		}
		x0, x1 = max(0, 2*x0-pad), min(w, 2*x1+pad)
		y0, y1 := max(0, 2*y-pad), min(h, 2*y+2+pad)
		include_span(&bounds, x0, y0, x1, y1)
	}
	return bounds, true
}

@(private)
empty_bounds :: proc "contextless" (w, h: int) -> Sprite_Bounds {
	return {i32(w), i32(h), i32(w), i32(h), 0, 0, i32(w+h), 0, i32(w), -i32(h)}
}

@(private)
include_span :: proc "contextless" (b: ^Sprite_Bounds, left, top, right, bottom: int) {
	x0, y0, x1, y1 := i32(left), i32(top), i32(right), i32(bottom)
	b.left, b.right = min(b.left, x0), max(b.right, x1)
	b.top, b.bottom = min(b.top, y0), max(b.bottom, y1)
	b.min_sum, b.max_sum = min(b.min_sum, x0+y0), max(b.max_sum, x1+y1)
	b.min_diff, b.max_diff = min(b.min_diff, x0-y1), max(b.max_diff, x1-y0)
}

// Trusted output of sprite_bounds in half texels
sprite_outline :: proc "contextless" (b: Sprite_Bounds) -> Sprite_Outline {
	if b.right == 0 { return {} }
	w, h := b.width, b.height
	corners := [8][2]i32{
		{b.min_sum-b.top, b.top}, {b.max_diff+b.top, b.top},
		{b.right, b.right-b.max_diff}, {b.right, b.max_sum-b.right},
		{b.max_sum-b.bottom, b.bottom}, {b.min_diff+b.bottom, b.bottom},
		{b.left, b.left-b.min_diff}, {b.left, b.min_sum-b.left},
	}
	out: Sprite_Outline
	n := 0
	for point, i in corners {
		if point == corners[(i+7)%8] { continue }
		out.points[n] = {f32(point.x)/f32(w), f32(point.y)/f32(h)}
		n += 1
	}
	out.vertices = u32(3*(n-2))
	out.min_area = 0.5
	for i in 2..<n {
		a := out.points[i-1] - out.points[0]
		b := out.points[i] - out.points[0]
		out.min_area = min(out.min_area, 0.5 * (a.x*b.y - a.y*b.x))
	}
	return out
}
