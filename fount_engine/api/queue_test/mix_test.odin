package queue_test

import "core:fmt"
import "core:os"
import "core:mem"
import "core:slice"
import "core:testing"
import "core:time"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

ASTC_File :: #config(SPRITE_ASTC, "")
Mix_Mip :: #config(SPRITE_MIP, 3)
Mix_Width :: 1920
Mix_Height :: 1080
Mask_Side :: 1080
Sprite_Mask :: [Mask_Side*Mask_Side]u8

disc :: proc(x, y, r: f32) -> bool {
	return x*x+y*y <= r*r
}

silhouette :: proc(kind: int, v, x, y: f32) -> bool {
	a := abs(x)
	switch kind {
	case 0: // Bush
		return disc(x+32,y-10,24+v) || disc(x-32,y-9,27) || disc(x,y+v,35)
	case 1: // Rock
		return y >= -36+v && y <= 38 && a <= 54 && 2*a-y < 102+v && a+y < 80
	case 2: // Walker
		return disc(x,y+39,17) || (a < 15 && abs(y) < 26) ||
		       (abs(a-14-y/4) < 7 && abs(y+6) < 17) || (abs(a-6-y*v/28) < 6 && y > 18 && y < 57)
	case 3: // Pine
		return (a < 7 && y > 22 && y < 59) || (y < 35 && 2*a < y+54+v) || (y < 0 && 2*a < y+64)
	case 4: // Crescent
		return disc(x,y,54) && !disc(x-21-v,y+9,48)
	case 5: // Sword
		return (abs(x+y) <= 5+v && a < 52 && y < 49) || (abs(x-y+56) < 6 && abs(x+y) < 33)
	case 6: // Potion
		return disc(x,y-17,35+v) || (a <= 12 && y >= -48 && y < 0) || (a < 19 && abs(y+45) < 6)
	case 7: // Bat
		return disc(x,y,15) || (a < 61 && y > -12-a/2 && y < 25-a/2 && !disc(a-32,y-15,17+v))
	case 8: // Fence
		return (abs(a-42) < 7 && abs(y) < 49) || (abs(abs(y)-14-v) < 5 && a < 61)
	case 9: // Spark
		return 5*min(a,abs(y))+max(a,abs(y)) < 52+v
	}
	return false
}

sprite_mix :: proc(t: ^testing.T, device: ^sdl.GPUDevice, pipes: [Probe_Count]api.Handle,
	sampler: ^sdl.GPUSampler, target: ^sdl.GPUTexture, read: ^sdl.GPUTransferBuffer, scratch: $S, $N: int) {
	Width :: Mix_Width
	Height :: Mix_Height
	viewport := [4]f32{Width,Height,0,0}
	fragment: []u8
	when Stable_UV || Probe { fragment = api.uniform(&viewport) }
	gfx := api.Graphics(device)
	masks: []Sprite_Mask
	defer delete(masks)
	levels: [100][Mix_Mip+1][]u8
	images: [100]api.ASTC_6x6
	data: []u8
	defer delete(data)
	when ASTC_File != "" {
		#assert(#config(SPRITE_MIX, false))
		err: os.Error
		data, err = os.read_entire_file(ASTC_File, context.allocator)
		if !testing.expect(t, err == nil) { return }
		offset := 0
		for &image, i in images {
			for &level, mip in levels[i] {
				cols := ((Mask_Side >> uint(mip))+5)/6
				size := cols*cols*16
				if !testing.expect(t, offset+size <= len(data)) { return }
				level = data[offset:][:size]
				offset += size
			}
			image = {Mask_Side, Mask_Side, levels[i][:], false}
		}
		if !testing.expect(t, offset == len(data)) { return }
	} else {
		masks = make([]Sprite_Mask, 100)
		for &mask, i in masks {
			for &pixel, j in mask {
				Step :: 128.0/Mask_Side
				x := (f32(j%Mask_Side)+0.25)*Step-64
				y := (f32(j/Mask_Side)+0.25)*Step-64
				coverage := 0
				for sample in 0..<4 {
					if silhouette(i%10, f32(i/10), x+f32(sample%2)*Step/2, y+f32(sample/2)*Step/2) {
						coverage += 1
					}
				}
				pixel = u8((coverage*255+2)/4)
			}
		}
		when #config(SPRITE_EXPORT, "") != "" {
			err := os.write_entire_file(#config(SPRITE_EXPORT, ""), mem.slice_to_bytes(masks))
			if !testing.expect(t, err == nil) { return }
		}
		for &mask, i in masks {
			for &prior in masks[:i] {
				if !testing.expectf(t, mask != prior, "duplicate mask %d", i) { return }
			}
		}
	}
	shapes: [100]api.Sprite_Outline
	bounds: [100]api.Sprite_Bounds
	start_bake := time.tick_now()
	for &b, i in bounds {
		ok: bool
		when ASTC_File != "" {
			b, ok = api.astc_bounds(images[i])
		} else {
			b, ok = api.sprite_bounds(masks[i][:], Mask_Side, Mask_Side, Mix_Mip)
		}
		if !ok { testing.fail(t); return }
	}
	fmt.println("100 masks baked", time.tick_since(start_bake))
	when ASTC_File == "" && #config(SPRITE_RGBA, false) {
		rgba := make([][4]u8, Mask_Side*Mask_Side)
		defer delete(rgba)
		bake: time.Duration
		for &mask, i in masks {
			for a, j in mask { rgba[j] = {u8(j), u8(i), 255, a} }
			start := time.tick_now()
			b, ok := api.sprite_bounds(rgba, Mask_Side, Mask_Side, Mix_Mip)
			bake += time.tick_since(start)
			if !testing.expect(t, ok && b == bounds[i]) { return }
			bounds[i] = b
		}
		fmt.println("100 RGBA bounds from reused staging memory", bake)
	}
	fit: [N]time.Duration
	for &elapsed in fit {
		start := time.tick_now()
		for &shape, i in shapes { shape = api.sprite_outline(bounds[i]) }
		elapsed = time.tick_since(start)
		for shape in shapes { testing.expect(t, shape.vertices > 0) }
	}
	slice.sort(fit[:])
	fmt.printf("100 outlines median %v p95 %v\n", fit[N/2], fit[N*95/100])
	table: api.Sprite_Table(100)
	if !testing.expect(t, api.create_sprite_table(&table, gfx, &shapes)) { return }
	defer api.release_sprite_table(&table)
	transformed: [100]api.Stream([4]CPU_Pose, {.GRAPHICS_STORAGE_READ})
	indexed: [100]api.Stream([4]api.Sprite_Instance, {.GRAPHICS_STORAGE_READ})
	indices: [100][4]u16
	streams: [100]api.Stream([4]api.Pose_Instance, {.GRAPHICS_STORAGE_READ})
	bindings: [100]api.Texture_Binding
	defer for &s, i in streams {
		if bindings[i].texture != nil { api.release_texture(gfx, bindings[i].texture) }
		api.release_stream(&s)
		api.release_stream(&indexed[i])
		when Probe { api.release_stream(&transformed[i]) }
	}
	for &s, i in streams {
		when Probe {
			if !testing.expect(t, api.create_stream(&transformed[i], gfx)) { return }
		} else {
			if !testing.expect(t, api.create_stream(&s, gfx)) { return }
		}
		if !testing.expect(t, api.create_stream(&indexed[i], gfx)) { return }
		for &id in indices[i] { id = u16(i) }
		texture: ^sdl.GPUTexture
		when ASTC_File != "" {
			texture = api.texture_astc(gfx, images[i], scratch)
		} else {
			texture = api.texture_r8(gfx, Mask_Side, Mask_Side, masks[i][:], scratch, Mix_Mip)
		}
		if !testing.expect(t, texture != nil) { return }
		bindings[i] = {texture, sampler}
	}
	Image :: [Width*Height][4]u8
	base := new(Image)
	defer free(base)
	for side, scene in ([3]int{135,135,320}) {
		angle := 4173 if scene == 2 else 0
		count := 4 if scene == 1 else 1
		fmt.println("instances per texture", count, "turns", angle)
		frame := api.Frame{target=target, width=Width, height=Height,
			camera=api.perspective(Width, Height, vertical_span=f32(Height)/f32(side))}
		poses: [100]#soa[4]api.Pose_Instance
		for &batch, i in poses {
			for j in 0..<count {
				cell := ((i+27*j)%100)*112/100
				x := (f32(cell%14)-6.5)*135/f32(side)
				y := (f32(cell/14)-3.5)*135/f32(side)
				batch[j] = {pose={x, y, auto_cast angle}, depth=1}
			}
		}
		when Probe { time_pack(&frame, &poses, count) }
		cpu: [Probe_Count][N]time.Duration
		names := Probe_Names when Probe else [3]string{"quad","fit","table"}
		Warm :: 10 when Probe else 9
		for round in -Warm..<N {
			for j in 0..<Probe_Count {
				mode := (round+Warm+j)%Probe_Count
				draws: [100]api.Draw
				resources: [100]api.Resources
				start := time.tick_now()
				frame.cmd = sdl.AcquireGPUCommandBuffer(device)
				for &d, i in draws {
					ok: bool
					when Probe {
						batch := api.Pose2_Batch{poses=poses[i][:count], half_size={0.707107,0.707107}}
						if mode == 4 {
							n, packed := api.write_count(&frame, &transformed[i], pack_cpu_uv, &frame, batch, i)
							if !packed { testing.fail(t); return }
							r := &resources[i]
							r.vertex = {.Material,.Instance}
							r.buffers[.Material] = table.buffer
							r.buffers[.Instance] = transformed[i].buffer
							d = api.draw(pipes[mode], shapes[i].vertices, u32(n), resources=r, world=true, textures=bindings[i:i+1])
							ok = true
						} else {
							d, ok = api.draw_sprites(&frame, pipes[mode], &indexed[i], &table, &resources[i],
								batch, indices[i][:count], textures=bindings[i:i+1], fragment=fragment, min_triangle_pixels=0)
							if mode == 2 { d.fragment = nil }
						}
					} else {
						if mode == 2 {
							d, ok = api.draw_sprites(&frame, pipes[mode], &indexed[i], &table, &resources[i],
								{poses=poses[i][:count], half_size={0.707107,0.707107}}, indices[i][:count],
								textures=bindings[i:i+1], fragment=fragment)
						} else {
							shape := &shapes[i] if mode == 1 else nil
							d, ok = api.draw_pose2(&frame, pipes[mode], &streams[i], poses[i][:count],
								textures=bindings[i:i+1], fragment=fragment, outline=shape, min_triangle_pixels=0)
						}
					}
					if !ok || d.instances != u32(count) { testing.fail(t); return }
				}
				ok := api.execute(&frame, {api.render(target, draws[:])})
				elapsed := time.tick_since(start)
				if !testing.expect(t, ok) { return }
				if round >= 0 { cpu[mode][round] = elapsed }
				if round == -Warm {
					pass := sdl.BeginGPUCopyPass(frame.cmd)
					sdl.DownloadFromGPUTexture(pass, {texture=target,w=Width,h=Height,d=1}, {transfer_buffer=read})
					sdl.EndGPUCopyPass(pass)
				}
				if !testing.expect(t, sdl.SubmitGPUCommandBuffer(frame.cmd) && sdl.WaitForGPUIdle(device)) { return }
				if round != -Warm { continue }
				image := cast(^Image)sdl.MapGPUTransferBuffer(device, read, false)
				if !testing.expect(t, image != nil) { return }
				defer sdl.UnmapGPUTransferBuffer(device, read)
				if mode == 0 {
					base^ = image^
					lit: [112]bool
					for pixel, i in base^ {
						x := i%Width-15
						if pixel.r > 0 && x >= 0 && x < 1890 { lit[i/Width/135*14+x/135] = true }
					}
					visible := 0
					for cell in lit { if cell { visible += 1 } }
					testing.expect(t, visible >= 100)
					continue
				}
				errors, peak, fitted := 0, 0, 0
				for d in draws { if d.vertices > 6 { fitted += 1 } }
				for pixel, i in image^ {
					if pixel == base[i] { continue }
					errors += 1
					for c, k in pixel { peak = max(peak, abs(int(c)-int(base[i][k]))) }
				}
				fmt.printf("%d %s complex %d pixels %d peak %d\n",side,names[mode],fitted,errors,peak)
				when Probe {
					testing.expect(t, fitted == 100)
					if mode == 2 || mode == 4 { testing.expect(t, peak <= 2) }
				} else {
					testing.expect(t, peak <= UV_Error)
				}
			}
		}
		for &samples, i in cpu {
			slice.sort(samples[:])
			fmt.printf("%d %s CPU median %v p95 %v\n",side,names[i],samples[N/2],samples[N*95/100])
		}
	}
}
