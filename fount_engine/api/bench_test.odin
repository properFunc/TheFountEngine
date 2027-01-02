#+build !freestanding
package fount_api

import "core:fmt"
import "core:testing"
import "core:time"
import sdl "vendor:sdl3"

when #config(BENCH_QUEUE, false) {
	@(test)
	queue_cost :: proc(t: ^testing.T) {
		Record :: [8]u32
		src, dst: [1024]Record
		blocks: [256]Block(Record)
		draws: [256]Draw
		order: [256]int
		for &block, i in blocks {
			key := u8(i%8+1)
			block = {group=key, records=src[4*i:4*i+4]}
			draws[i].group = key
			src[4*i][0] = u32(i)
		}
		stages := [?]Stage{{target=(^sdl.GPUTexture)(uintptr(1)), draws=draws[:]}}
		N :: 20000
		sum: int
		start := time.tick_now()
		for i in 0..<N {
			sum += pack_blocks(blocks[:], dst[:], order[:])
			sum += int(dst[i%1024][0])
		}
		pack := time.tick_since(start)
		start = time.tick_now()
		for i in 0..<N {
			if !plan(stages[:], order[:]) {
				testing.expect(t, false)
				return
			}
			sum += order[i%256]
		}
		elapsed := time.tick_since(start)
		fmt.println("256 blocks of 4 records, 8 groups, pack and plan per frame", pack/N, elapsed/N, sum)
		testing.expect(t, order[31] == 248 && order[32] == 1)
	}

	@(test)
	rebuild_cost :: proc(t: ^testing.T) {
		p: Prepared
		defer release(&p)
		values: [256]u32
		draws: [256]Draw
		textures := [?]Texture_Binding{{texture=Texture(uintptr(1))}}
		for &d, i in draws {
			key := u8(1+i%8)
			d = draw(Handle(uintptr(key)), 6, textures=textures[:], vertex=uniform(&values[i]), group=key)
		}
		stages := [?]Stage{render(nil, draws[:])}
		N :: 5000
		start := time.tick_now()
		for _ in 0..<N {
			if !prepare(&p, stages[:]) {
				testing.expect(t, false)
				return
			}
		}
		elapsed := time.tick_since(start)
		bytes := len(p.commands)*size_of(Command) + len(p.uniforms)*size_of([]u8) +
		         len(p.textures)*size_of(Texture_Binding) + len(p.passes)*size_of(Prepared_Pass)
		fmt.println("256 draws, 8 pipelines, rebuild", elapsed/N, "draw", size_of(Draw), "command", size_of(Command), "packed bytes", bytes)
		testing.expect(t, len(p.commands) == len(draws) && len(p.textures) == 1)
	}
}

when #config(BENCH_QUEUE, false) {
	@(test)
	frame_pack_cost :: proc(t: ^testing.T) {
		measure_pack(t, false, false)
		measure_pack(t, true, false)
		measure_pack(t, false, true)
	}

	measure_pack :: proc(t: ^testing.T, $changing, $prefix: bool) {
		bindings := [2]Texture_Binding{{texture=Texture(uintptr(2))}, {texture=Texture(uintptr(3))}}
		value := u32(42)
		full := Resources{vertex={.Frame, .Scene}}
		full.buffers[.Frame] = (^sdl.GPUBuffer)(uintptr(4))
		full.buffers[.Scene] = (^sdl.GPUBuffer)(uintptr(5))
		short := full
		short.vertex = {.Frame}
		q: Frame_Queue
		defer release_queue(&q)
		frame := Frame{target=Texture(uintptr(1))}
		Frames :: 2000
		last: ^Frame_Page
		start := time.tick_now()
		for i in -1..<Frames {
			stage, ok := queue_stage(&q, render(nil))
			if !ok { testing.fail(t); return }
			for k in 0..<4 {
				draws, allocated := reserve_draws(stage, 100)
				if !allocated { testing.fail(t); return }
				for &d, j in draws {
					when prefix {
						d = draw(Handle(uintptr(3)), 6, resources=j%2 == 0 ? &full : &short)
					} else when changing {
						slot := j%2
						d = draw(Handle(uintptr(3)), 6, textures=bindings[slot:slot+1],
							storage=(^sdl.GPUBuffer)(uintptr(4+slot)), fragment=uniform(&value))
					} else {
						d = draw(Handle(uintptr(3)), 6, textures=bindings[:1])
					}
				}
			}
			p: Prepared
			expected_textures := prefix ? 0 : (changing ? 400 : 1)
			expected_buffers := prefix ? 2 : (changing ? 400 : 0)
			if !pack_queue(&q, &frame, &p) || len(p.commands) != 400 ||
			   len(p.textures) != expected_textures || len(p.buffers) != expected_buffers ||
			   len(p.uniforms) != (changing ? 400 : 0) {
				testing.fail(t)
				return
			}
			if i == -1 {
				last = q.current
				start = time.tick_now()
			}
			reset_queue(&q)
		}
		elapsed := time.tick_since(start)
		pages, bytes := 0, 0
		for page := q.first; page != nil; page = page.next {
			pages += 1
			bytes += page.size
		}
		bytes += len(q.bindings.uniforms)*size_of([]u8) + len(q.bindings.textures)*size_of(Texture_Binding) +
		         len(q.bindings.buffers)*size_of(^sdl.GPUBuffer)
		fmt.println(prefix ? "prefix" : (changing ? "changing" : "shared"), "400 draws, four batches, collect through reset", elapsed/Frames, pages, "pages", bytes, "bytes")
		testing.expect(t, last.next == nil)
	}
}
