package queue_test

import "core:fmt"
import "core:slice"
import "core:testing"
import "core:time"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

Stable_UV :: #config(SPRITE_STABLE_UV, false)
UV_Error :: 0 when Stable_UV else 2

when #config(SPRITE_SAMPLES, 0) > 0 {
	@(test)
	sprite_cost :: proc(t: ^testing.T) {
		N :: #config(SPRITE_SAMPLES, 0)
		Size :: 256
		Width :: Mix_Width when #config(SPRITE_MIX, false) else Size
		Height :: Mix_Height when #config(SPRITE_MIX, false) else Size
		Capacity :: Mask_Side*Mask_Side/size_of(api.Pose_Instance) when #config(SPRITE_MIX, false) else Layers*32*32
		Layers :: 8
		Color :: sdl.GPUTextureFormat.R8G8B8A8_UNORM
		Image :: [256*256][4]u8
		if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
		defer sdl.Quit()
		device := sdl.CreateGPUDevice({.SPIRV}, false, "vulkan")
		if !testing.expectf(t, device != nil, "%s", sdl.GetError()) { return }
		defer sdl.DestroyGPUDevice(device)
		fmt.println(sdl.GetStringProperty(sdl.GetGPUDeviceProperties(device), sdl.PROP_GPU_DEVICE_NAME_STRING, "unknown"))
		gfx := api.Graphics(device)
		Prefix :: "stable_" when Stable_UV else ""
		Quad :: "stable_quad.vert" when Stable_UV else "pose2.vert"
		Fragment :: "color.frag" when ASTC_File != "" else "sprite.frag"
		shaders := [?]api.Shader{
			{code=#load(Dir+Quad), camera=true},
			{code=#load(Dir+Prefix+"fitted.vert"), camera=true},
			{code=#load(Dir+Prefix+"table.vert"), camera=true},
			{code=#load(Dir+Prefix+Fragment)},
		}
		pipes: [Probe_Count]api.Handle
		specs: [3]api.Pipeline
		for &s, i in specs {
			s = {vertex=i, fragment=3, color=Color, blend={
				enable_blend=true, color_blend_op=.ADD, alpha_blend_op=.ADD,
				src_color_blendfactor=.SRC_ALPHA, dst_color_blendfactor=.ONE_MINUS_SRC_ALPHA,
				src_alpha_blendfactor=.ONE, dst_alpha_blendfactor=.ONE_MINUS_SRC_ALPHA,
			}}
		}
		when Probe {
			if !testing.expect(t, probe_pipelines(device, specs[2], &pipes)) { return }
		} else {
			if !testing.expect(t, api.create_pipelines_raw(device, shaders[:], specs[:], pipes[:])) { return }
		}
		defer api.release_raw(device, pipes[:])
		stream: api.Stream([Capacity]api.Pose_Instance, {.GRAPHICS_STORAGE_READ})
		if !testing.expect(t, api.create_stream(&stream, gfx)) { return }
		defer api.release_stream(&stream)
		Mip :: Mix_Mip when #config(SPRITE_MIX, false) else 0
		sampler := api.sampler(gfx, .Smooth, .Clamp, Mip)
		if !testing.expect(t, sampler != nil) { return }
		defer api.release_sampler(gfx, sampler)
		target := sdl.CreateGPUTexture(device, {
			type=.D2, format=Color, usage={.COLOR_TARGET}, width=Width, height=Height, layer_count_or_depth=1, num_levels=1,
		})
		if !testing.expect(t, target != nil) { return }
		defer sdl.ReleaseGPUTexture(device, target)
		read := sdl.CreateGPUTransferBuffer(device, {usage=.DOWNLOAD, size=Width*Height*4})
		if !testing.expect(t, read != nil) { return }
		defer sdl.ReleaseGPUTransferBuffer(device, read)
		when #config(SPRITE_MIX, false) {
			sprite_mix(t, device, pipes, sampler, target, read, &stream, N)
			return
		}
		viewport := [4]f32{Size,Size,0,0}
		fragment: []u8
		when Stable_UV { fragment = api.uniform(&viewport) }
		for mask in 0..<2 {
			alpha: [128*128]u8
			for &a, i in alpha {
				x, y := abs(i%128*2-127), abs(i/128*2-127)
				if (mask == 0 && x+y <= 128) || (mask == 1 && x*x+y*y <= 128*128) { a = 255 }
			}
			shape, ok := api.fit_sprite(alpha[:], 128, 128)
			if !testing.expect(t, ok && shape.vertices == 18) { return }
			texture := api.texture_r8(gfx, 128, 128, alpha[:], &stream)
			if !testing.expect(t, texture != nil && sdl.WaitForGPUIdle(device)) { return }
			defer api.release_texture(gfx, texture)
			textures := [?]api.Texture_Binding{{texture, sampler}}
			for side in ([5]int{8,16,32,64,128}) {
				grid := Size/side
				count := grid*grid*Layers
				poses := api.map_stream(&stream)
				if !testing.expect(t, poses != nil) { return }
				for &p, i in poses[:count] {
					x, y := i%grid, i/grid%grid
					p = {pose={f32(x-grid/2)+0.5, f32(y-grid/2)+0.5, 0}, depth=1}
				}
				cmd := sdl.AcquireGPUCommandBuffer(device)
				if !testing.expect(t, cmd != nil && api.upload_count(&stream, cmd, count) && sdl.SubmitGPUCommandBuffer(cmd)) { return }
				frame := api.Frame{target=target, width=Size, height=Size, camera=api.perspective(Size, Size, vertical_span=f32(grid))}
				plans: [2]api.Prepared
				defer for &p in plans { api.release(&p) }
				for &p, mode in plans {
					d := api.draw(pipes[mode], 6, u32(count), storage=stream.buffer, textures=textures[:], fragment=fragment, world=true)
					if mode == 1 {
						d.vertices = shape.vertices
						d.vertex[1] = api.uniform(&shape.points)
					}
					if !testing.expect(t, api.prepare(&p, {api.render(nil, {d})})) { return }
				}
				baseline: Image
				samples: [2][N]time.Duration
				for round in -10..<N {
					for j in 0..<2 {
						mode := (round+j)&1
						frame.cmd = sdl.AcquireGPUCommandBuffer(device)
						if !testing.expect(t, frame.cmd != nil && api.execute(&frame, &plans[mode])) { return }
						if round == -10 {
							pass := sdl.BeginGPUCopyPass(frame.cmd)
							sdl.DownloadFromGPUTexture(pass, {texture=target,w=Size,h=Size,d=1}, {transfer_buffer=read})
							sdl.EndGPUCopyPass(pass)
						}
						start := time.tick_now()
						done := sdl.SubmitGPUCommandBuffer(frame.cmd) && sdl.WaitForGPUIdle(device)
						elapsed := time.tick_since(start)
						if !testing.expect(t, done) { return }
						if round >= 0 { samples[mode][round] = elapsed }
						if round == -10 {
							image := cast(^Image)sdl.MapGPUTransferBuffer(device, read, false)
							if !testing.expect(t, image != nil) { return }
							defer sdl.UnmapGPUTransferBuffer(device, read)
							if mode == 0 {
								baseline = image^
								if !testing.expect(t, baseline[side/2*(Size+1)].r > 0 && baseline[0].r == 0) { return }
							} else if image^ != baseline {
								errors, peak := 0, 0
								for pixel, i in image^ {
									if pixel == baseline[i] { continue }

									errors += 1
									for c, k in pixel { peak = max(peak, abs(int(c)-int(baseline[i][k]))) }
								}
								testing.expectf(t, peak <= UV_Error, "mask %d side %d pixels %d peak %d", mask, side, errors, peak)
							}
						}
					}
				}
				for &s in samples { slice.sort(s[:]) }
				q, f := f64(samples[0][N/2]), f64(samples[1][N/2])
				names := [?]string{"diamond", "circle"}
				fmt.printf("%s %d px %d sprites min %.2f px² quad %.3f%% fitted %.3f%% delta %.1f%%\n",
					names[mask], side, count, shape.min_area*f32(side*side), q*9e-6, f*9e-6, (f/q-1)*100)
			}
		}
	}
}
