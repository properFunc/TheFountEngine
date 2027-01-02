package queue_test

import "core:fmt"
import "core:slice"
import "core:testing"
import "core:time"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

Mode :: enum {
	Immediate, Bind_Once, Ordered, Deferred, Joined, Joined_Ordered,
	Streamed, Vulkan_Base, Vulkan_Repush, Batched, Batched_Joined, Scoped, Prepared, Resident, Static,
}
Panels :: 256
Size :: 256

// Two producers each own eight rows of opaque tiles on the same target
record_panels :: proc(
	frame: ^api.Frame, mode: Mode, pipelines: []api.Handle,
	textures: []sdl.GPUTextureSamplerBinding, indices: ^[Panels]u32,
) -> bool {
	if mode == .Immediate || mode == .Bind_Once {
		for row_group in 0..<2 {
			load: sdl.GPULoadOp = row_group == 0 ? .CLEAR : .LOAD
			pass := api.begin_pass(frame, frame.target, load)
			for i in 0..<Panels/2 {
				api.vertex_uniform(&pass, &indices[row_group*Panels/2+i])
				bind := mode == .Immediate || i == 0
				api.draw(&pass, pipelines[i%2], 6, textures=bind ? textures : nil)
			}
			api.end_pass(&pass)
		}
		return true
	}

	draws: [Panels]api.Draw = ---
	ordered := mode == .Ordered || mode == .Joined_Ordered
	for &d, i in draws {
		d = {pipeline=pipelines[i%2], group=ordered ? 0 : u8(1+i%2), vertices=6, instances=1,
		     textures=textures, vertex={api.uniform(&indices[i]), nil}}
	}
	if mode == .Joined || mode == .Joined_Ordered {
		return api.execute(frame, {{target=frame.target, load=.CLEAR, draws=draws[:]}})
	}
	return api.execute(frame, {
		{target=frame.target, load=.CLEAR, draws=draws[:Panels/2]},
		{target=frame.target, load=.LOAD, draws=draws[Panels/2:]},
	})
}

Panel_Stream :: api.Stream([Panels]u32, {.GRAPHICS_STORAGE_READ})

Shared_Stream :: api.Stream([4]f32, {.GRAPHICS_STORAGE_READ})
Shared :: [3]Shared_Stream

stream_panels :: proc(
	frame: ^api.Frame, mode: Mode, pipelines: []api.Handle, textures: []sdl.GPUTextureSamplerBinding,
	indices: ^[Panels]u32, stream: ^Panel_Stream, shared: ^Shared, save: ^api.Prepared = nil,
) -> bool {
	resources := api.Resources{
		buffers={.Frame=shared[0].buffer, .Scene=shared[1].buffer,
		         .Material=shared[2].buffer, .Instance=stream.buffer},
		vertex={.Frame,.Instance}, fragment={.Frame,.Scene,.Material},
	}
	bindings := mode == .Scoped ? &resources : nil
	templates := [?]api.Draw{
		api.draw(pipelines[0], 6, textures=textures, resources=bindings),
		api.draw(pipelines[1], 6, textures=textures, resources=bindings),
	}
	blocks: [Panels]api.Block(u32) = ---
	for &b, i in blocks { b = {group=u8(i%2), records=indices[i:i+1]} }
	second := templates
	stages := [?]api.Stage{
		api.render(frame.target, templates[:]),
		api.render(frame.target, second[:], .LOAD),
	}
	spans := [?][]api.Block(u32){blocks[:Panels/2], blocks[Panels/2:]}
	passes := 2
	if mode == .Batched_Joined {
		spans[0] = blocks[:]
		passes = 1
	}
	{
		uploads := api.begin_uploads(frame)
		defer api.end_uploads(&uploads)
		if mode == .Scoped {
			view := [4]f32{0.125,0.125,1,0}
			light := [4]f32{0.6,0,0,0}
			finish := [4]f32{0.5,0.25,0.7,6}
			api.write_scope(&uploads, &shared[0], &view, true) or_return
			api.write_scope(&uploads, &shared[1], &light, false) or_return
			api.write_scope(&uploads, &shared[2], &finish, false) or_return
		}
		api.write_batches(&uploads, stream, stages[:passes], spans[:passes]) or_return
	}
	if save != nil { return api.prepare(save, stages[:passes]) }
	// Control with the same records and shader but one draw per panel
	singles: [Panels]api.Draw = ---
	if mode == .Streamed {
		for &stage, p in stages {
			start := p*(Panels/2)
			part := singles[start:start+Panels/2]
			for &d, i in part {
				d = stage.draws[i/(Panels/4)]
				d.first = u32(start+i)
				d.instances = 1
			}
			stage.draws = part
		}
	}
	if mode == .Vulkan_Base || mode == .Vulkan_Repush {
		probe_uniform_cost(frame, stages[:passes], mode == .Vulkan_Repush)
		return true
	}
	return api.execute(frame, stages[:passes])
}

// Vulkan probe only, nonzero first instance is backend dependent
probe_uniform_cost :: proc(frame: ^api.Frame, stages: []api.Stage, repush: bool) {
	for &stage in stages {
		pass := api.begin_pass(frame, stage.target, stage.load)
		for &d, k in stage.draws {
			offset := &d.first
			sdl.PushGPUVertexUniformData(frame.cmd, 0, offset, size_of(u32))
			api.draw(&pass, d.pipeline, d.vertices, textures=k == 0 ? d.textures : nil, storage=k == 0 ? d.storage : nil)
			for i in 1..<d.instances {
				if repush { sdl.PushGPUVertexUniformData(frame.cmd, 0, offset, size_of(u32)) }
				sdl.DrawGPUPrimitives(pass.raw, d.vertices, 1, 0, i)
			}
		}
		api.end_pass(&pass)
	}
}

@(test)
shared_glow :: proc(t: ^testing.T) {
	if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
	defer sdl.Quit()
	device := sdl.CreateGPUDevice({.SPIRV}, false, "vulkan")
	if !testing.expectf(t, device != nil, "%s", sdl.GetError()) { return }
	defer sdl.DestroyGPUDevice(device)
	gfx := api.Graphics(device)
	Color :: sdl.GPUTextureFormat.R8G8B8A8_UNORM
	shaders := [?]api.Shader{
		{code=#load(Dir+"panel.vert")},
		{code=#load(Dir+"matte.frag")},
		{code=#load(Dir+"gloss.frag")},
		{code=#load(Dir+"instanced.vert")},
		{code=#load(Dir+"scoped.vert")},
		{code=#load(Dir+"scoped.frag")},
		{code=#load(Dir+"scoped_gloss.frag")},
	}
	specs := [?]api.Pipeline{
		{vertex=0,fragment=1,color=Color}, {vertex=0,fragment=2,color=Color},
		{vertex=3,fragment=1,color=Color}, {vertex=3,fragment=2,color=Color},
		{vertex=4,fragment=5,color=Color}, {vertex=4,fragment=6,color=Color},
	}
	pipelines: [6]api.Handle
	if !testing.expect(t, api.create_pipelines_raw(device, shaders[:], specs[:], pipelines[:])) { return }
	defer api.release_raw(device, pipelines[:])
	shared: Shared
	defer for &resource in shared { api.release_stream(&resource) }
	for &resource in shared {
		if !testing.expect(t, api.create_stream(&resource, gfx)) { return }
	}
	scratch: Panel_Stream
	if !testing.expect(t, api.create_stream(&scratch, gfx)) { return }
	defer api.release_stream(&scratch)
	surface := api.texture_r8(gfx, 2, 2, {80,170,210,120}, &scratch)
	glow := api.texture_r8(gfx, 2, 2, {0,255,255,0}, &scratch)
	sampler := api.sampler(gfx, .Smooth, .Clamp)
	defer api.release_texture(gfx, surface)
	defer api.release_texture(gfx, glow)
	defer api.release_sampler(gfx, sampler)
	if !testing.expect(t, surface != nil && glow != nil && sampler != nil) { return }
	textures := [?]sdl.GPUTextureSamplerBinding{{surface,sampler},{glow,sampler}}
	target := sdl.CreateGPUTexture(device, {
		type=.D2, format=Color, usage={.COLOR_TARGET}, width=Size, height=Size, layer_count_or_depth=1, num_levels=1,
	})
	if !testing.expect(t, target != nil) { return }
	defer sdl.ReleaseGPUTexture(device, target)
	Image :: [Size*Size][4]u8
	read := sdl.CreateGPUTransferBuffer(device, {usage=.DOWNLOAD, size=size_of(Image)})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)
	indices: [Panels]u32
	for &index, i in indices { index = u32(i) }
	prepared, resident: api.Prepared
	defer api.release(&prepared)
	defer api.release(&resident)
	calls: [Panels]api.Draw
	for &d, i in calls {
		d = api.draw(pipelines[i%2], 6, textures=textures[:], vertex=api.uniform(&indices[i]), group=u8(i%2+1))
	}
	if !testing.expect(t, api.prepare(&prepared, {
		api.render(nil, calls[:Panels/2]),
		api.render(nil, calls[Panels/2:], .LOAD),
	})) { return }
	static_panels: Panel_Stream
	if !testing.expect(t, api.create_stream(&static_panels, gfx)) { return }
	defer api.release_stream(&static_panels)
	setup := api.Frame{cmd=sdl.AcquireGPUCommandBuffer(device)}
	if !testing.expect(t, setup.cmd != nil) { return }
	built := stream_panels(&setup, .Scoped, pipelines[4:], textures[:], &indices, &static_panels, &shared, &resident)
	if !testing.expect(t, sdl.SubmitGPUCommandBuffer(setup.cmd) && built) { return }
	baseline: Image
	N :: #config(PANEL_SAMPLES, 0)
	cpu, submit, wait, total: [Mode][N]time.Duration
	for round in -len(Mode)..<N {
		if N == 0 && round != -len(Mode) { continue }
		for j in 0..<len(Mode) {
			mode := Mode((round+len(Mode)+j)%len(Mode))
			if round >= 0 && round%2 == 1 { mode = Mode(len(Mode)-1-int(mode)) }
			when #config(SCOPE_ONLY, false) {
				if round >= 0 && mode != .Scoped && mode != .Resident && mode != .Static { continue }
			}
			frame := api.Frame{cmd=sdl.AcquireGPUCommandBuffer(device), target=target}
			if !testing.expect(t, frame.cmd != nil) { return }
			start := time.tick_now()
			ok: bool
			switch mode {
			case .Prepared:
				ok = api.execute(&frame, &prepared)
			case .Static:
				ok = api.execute(&frame, &resident)
			case .Resident:
				view := [4]f32{0.125,0.125,1,0}
				uploads := api.begin_uploads(&frame)
				ok = api.write_scope(&uploads, &shared[0], &view, true)
				api.end_uploads(&uploads)
				ok = ok && api.execute(&frame, &resident)
			case .Streamed, .Vulkan_Base, .Vulkan_Repush, .Batched, .Batched_Joined:
				ok = stream_panels(&frame, mode, pipelines[2:4], textures[:], &indices, &scratch, &shared)
			case .Scoped:
				ok = stream_panels(&frame, mode, pipelines[4:], textures[:], &indices, &scratch, &shared)
			case .Immediate, .Bind_Once, .Ordered, .Deferred, .Joined, .Joined_Ordered:
				ok = record_panels(&frame, mode, pipelines[:2], textures[:], &indices)
			}
			record := time.tick_since(start)
			if round == -len(Mode) {
				pass := sdl.BeginGPUCopyPass(frame.cmd)
				sdl.DownloadFromGPUTexture(pass, {texture=target,w=Size,h=Size,d=1}, {transfer_buffer=read})
				sdl.EndGPUCopyPass(pass)
			}
			done := sdl.SubmitGPUCommandBuffer(frame.cmd)
			sent := time.tick_since(start)
			done = done && sdl.WaitForGPUIdle(device)
			elapsed := time.tick_since(start)
			if !testing.expect(t, ok && done) { return }
			if round == -len(Mode) {
				pixels := cast(^Image)sdl.MapGPUTransferBuffer(device, read, false)
				if !testing.expect(t, pixels != nil) { return }
				defer sdl.UnmapGPUTransferBuffer(device, read)
				if mode == .Immediate {
					baseline = pixels^
					for row in 0..<16 {
						center := (16*row+8)*Size+8
						testing.expect(t, baseline[center].g > 0 && baseline[center+16].b > baseline[center].b)
					}
				} else {
					testing.expectf(t, pixels^ == baseline, "%v differs from immediate", mode)
				}
			}
			when N > 0 {
				if round >= 0 {
					submit[mode][round], wait[mode][round] = sent-record, elapsed-sent
					cpu[mode][round], total[mode][round] = record, elapsed
				}
			}
		}
	}
	when N > 0 {
		for mode in Mode {
			when #config(SCOPE_ONLY, false) {
				if mode != .Scoped && mode != .Resident && mode != .Static { continue }
			}
			slice.sort(cpu[mode][:])
			slice.sort(submit[mode][:])
			slice.sort(wait[mode][:])
			slice.sort(total[mode][:])
			percent :: 100.0 * 90 / 1e9
			fmt.printf("%v  record %.3f  submit %.3f  wait %.3f  total %.3f  (%% of 90 FPS)\n",
			           mode, f64(cpu[mode][N/2])*percent, f64(submit[mode][N/2])*percent,
			           f64(wait[mode][N/2])*percent, f64(total[mode][N/2])*percent)
		}
	}
}
