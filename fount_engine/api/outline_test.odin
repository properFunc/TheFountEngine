#+build !freestanding
package fount_api

import "core:testing"
import "core:fmt"
import "core:time"

@(test)
sprite_coverage :: proc(t: ^testing.T) {
	alpha: [8*8]u8
	empty, ok := fit_sprite(alpha[:], 8, 8)
	testing.expect(t, ok && empty.vertices == 0)
	_, ok = fit_sprite(alpha[:7], 8, 8)
	testing.expect(t, !ok)
	for &a in alpha { a = 255 }
	full, _ := fit_sprite(alpha[:], 8, 8)
	testing.expect(t, full.vertices == 6)
	for &a, i in alpha {
		a = u8(abs(i%8-3) + abs(i/8-3) <= 3)
	}
	shape, _ := fit_sprite(alpha[:], 8, 8)
	testing.expect(t, shape.vertices == 18)
	for a, i in alpha {
		if a == 0 { continue }
		for dx in 0..=1 {
			for dy in 0..=1 {
				p := [2]f32{f32(i%8+dx)/8, f32(i/8+dy)/8}
				for v, j in shape.points {
					e := shape.points[(j+1)%8]-v
					testing.expect(t, e.x*(p.y-v.y) >= e.y*(p.x-v.x))
				}
			}
		}
	}
}

when #config(BENCH_QUEUE, false) {
	@(test)
	fit_cost :: proc(t: ^testing.T) {
		N :: 10000
		for pattern in 0..<4 {
			alpha: [128*128]u8
			for &a, i in alpha {
				switch pattern {
				case 0: a = u8(abs(i%128-64)+abs(i/128-64) <= 60)
				case 1: a = u8(i == 8192+64)
				case 2: a = 255
				case 3: a = u8(i%128 >= 3 && i%128 <= 124)
				}
			}
			start := time.tick_now()
			sum: u32
			for i in 0..<N {
				alpha[8192+64] = u8(1+i%255)
				shape, _ := fit_sprite(alpha[:], 128, 128)
				sum += shape.vertices
			}
			names := [?]string{"diamond", "sparse", "full", "inset"}
			fmt.println(names[pattern], time.tick_since(start)/N, sum)
			testing.expect(t, sum > 0)
		}
	}
}

@(test)
unaligned_alpha_edges :: proc(t: ^testing.T) {
	data: [3*33]u8
	for width in 1..=33 {
		plane := data[:width*3]
		for x in 0..<width {
			plane[width+x] = u8(1 << uint(x%8))
			s, ok := fit_sprite(plane, width, 3)
			plane[width+x] = 0
			left := max(0, f32(x)-0.5) / f32(width)
			right := min(1, (f32(x)+1.5) / f32(width))
			testing.expect(t, ok && s.vertices == 6 && s.points[0].x == right && s.points[2].x == left)
			testing.expect(t, s.points[0].y == f32(1)/6 && s.points[2].y == f32(5)/6)
		}
	}
}

@(test)
projected_triangle_limit :: proc(t: ^testing.T) {
	s := Sprite_Outline{vertices=18, min_area=0.0625}
	m := perspective(16,16).projection
	testing.expect(t, select_outline(&s, m, 16, 16, 2, 4) == &s)
	testing.expect(t, select_outline(&s, m, 16, 16, 3, 4) == &unit_quad)
	testing.expect(t, select_outline(&s, m, 16, 16, 3, 0) == &s)
	empty: Sprite_Outline
	testing.expect(t, select_outline(&empty, m, 16, 16, 3, 4).vertices == 0)
}

@(test)
sprite_mip_coverage :: proc(t: ^testing.T) {
	alpha: [32*32]u8
	rgba: [32*32][4]u8
	for &p in rgba { p = {255, 127, 33, 0} }
	for i in 0..<32 {
		at := 32*13+i
		alpha[at], rgba[at][3] = 1, 1
		for mip in 0..<4 {
			a, ok := sprite_bounds(alpha[:], 32, 32, u32(mip))
			b, valid := sprite_bounds(rgba[:], 32, 32, u32(mip))
			testing.expect(t, ok && valid && a == b)
			block := i32(1) << uint(mip)
			x, y := i32(i)/block*block, 13/block*block
			testing.expect(t, a.left <= max(0, 2*x-block) && a.right >= min(64, 2*x+3*block))
			testing.expect(t, a.top <= max(0, 2*y-block) && a.bottom >= min(64, 2*y+3*block))
		}
		alpha[at], rgba[at][3] = 0, 0
	}
	_, ok := sprite_bounds(alpha[:31*32], 31, 32, 1)
	testing.expect(t, !ok)
}

@(test)
compressed_mip_bounds :: proc(t: ^testing.T) {
	blocks: [20][16]u8
	for &block in blocks {
		block = {0xfc,0xfd,255,255,255,255,255,255, 255,255,0,0,0,0,0,0}
	}
	bytes := (cast([^]u8)&blocks)[:size_of(blocks)]
	image := ASTC_6x6{20,20,{bytes[:256],bytes[256:]},false}
	b, ok := astc_bounds(image)
	testing.expect(t, ok && sprite_outline(b).vertices == 0)

	// Bottom right block of the smaller mip extends beyond both edges
	blocks[19][15] = 255
	b, ok = astc_bounds(image)
	testing.expect(t, ok && b.left == 22 && b.top == 22 && b.right == 40 && b.bottom == 40)

	// Unknown encodings must contribute even with zero trailing bytes
	blocks[0][0] = 0
	b, ok = astc_bounds(image)
	testing.expect(t, ok && b.left == 0 && b.top == 0 && b.max_diff == 18 && b.min_diff == -18)

	image.levels[1] = bytes[257:]
	_, ok = astc_bounds(image)
	testing.expect(t, !ok)
}
