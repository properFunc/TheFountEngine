package queue_test

import "core:testing"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

@(test)
render_scopes :: proc(t: ^testing.T) {
	Game :: struct {
		panel: api.Handle,
		hidden: u32,
		stream: api.Stream([2]u32, {.GRAPHICS_STORAGE_READ}),
		cell: u32,
		starts, builds, uploads: int,
	}
	if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
	defer sdl.Quit()
	device := sdl.CreateGPUDevice({.SPIRV}, true, "vulkan")
	if !testing.expect(t, device != nil) { return }
	defer sdl.DestroyGPUDevice(device)
	gfx := api.Graphics(device)
	color :: api.Texture_Format.R8G8B8A8_UNORM
	shaders := [?]api.Shader{{code=#load(Dir+"panel.vert")}, {code=#load(Dir+"pose.frag")}}
	programs: [1]api.Handle
	if !testing.expect(t, api.create_pipelines_raw(device, shaders[:], {{vertex=0, fragment=1, color=color}}, programs[:])) { return }
	defer api.release_raw(device, programs[:])
	game := Game{panel=programs[0], hidden=4}
	if !testing.expect(t, api.create_stream(&game.stream, gfx)) { return }
	defer api.release_stream(&game.stream)
	Image :: [16][16][4]u8
	read := sdl.CreateGPUTransferBuffer(device, {usage=.DOWNLOAD, size=size_of(Image)})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)

	systems: api.Subscriptions(Game)
	defer api.release_subscriptions(&systems)
	api.subscribe(&systems.graphics_start, proc() {
		api.start()
		defer api.end()
		g := api.state(Game)
		g.starts += 1
		api.clear_color({1, 0, 0, 0})
		api.viewport({0, 0, 16, 16})
		api.clip({0, 0, 16, 16})
		api.clip({8, 0, 8, 16})
		api.draw_program(api.draw(g.panel, 6, vertex=api.uniform(&g.hidden)))
		api.end_clip()
		api.end_clip()
		api.draw_program(api.draw(g.panel, 6, vertex=api.uniform(&g.cell)))
	})
	pack :: proc "contextless" (input: api.Pack_Input(Game), dst: ^[2]u32) -> int {
		values := api.get(input, u32)
		if len(values) != 2 || !input.unculled { return -1 }
		input.game.uploads += 1
		return copy(dst[:], values)
	}
	api.subscribe(&systems.graphics, proc() {
		api.start()
		g := api.state(Game)
		records := [2]u32{1, 2}
		api.upload(&g.stream, records[:])
		if !api.end() { return }
		api.start()
		api.upload(&g.stream)
		api.cancel()
		api.end(pack)
		api.start()
		api.upload(&g.stream)
		defer api.end(pack)
		values := api.reserve(u32, 2)
		if values == nil { return }
		values[0], values[1] = 5, 7
		api.provide(values)
		api.culling(false)
		api.target(nil, {load=.LOAD})
		api.draw_program(api.draw(g.panel, 6, vertex=api.uniform(&values[0])))
	})
	api.subscribe(&systems.graphics, proc() {
		api.start()
		defer api.end()
		g := api.state(Game)
		if !api.build(g.cell == 2) { return }
		g.builds += 1
		cell := api.reserve(u32)
		if cell == nil { return }
		cell[0] = 6 + g.cell
		api.target(nil, {load=.LOAD})
		api.draw_program(api.draw(g.panel, 6, vertex=api.uniform(&cell[0])))
	})
	api.subscribe(&systems.graphics, proc() {
		api.start()
		defer api.end()
		if api.get(u32) != nil { api.fail(); return }
		cell := api.reserve(u32)
		if cell == nil { return }
		cell[0] = 9
		api.target(nil, {load=.LOAD})
		api.draw_program(api.draw(api.state(Game).panel, 6, vertex=api.uniform(&cell[0])))
	})
	hooks := api.App_Hooks(Game){state=&game, subscriptions=&systems}
	defer api.release_render_plans(&hooks)
	if !testing.expect(t, api.start_session(&hooks, gfx, color)) { return }
	queue: api.Frame_Queue
	defer api.release_queue(&queue)
	for i in 0..<3 {
		game.cell = u32(i)
		target := sdl.CreateGPUTexture(device, {
			type=.D2, format=color, usage={.COLOR_TARGET}, width=16, height=16, layer_count_or_depth=1, num_levels=1,
		})
		if !testing.expect(t, target != nil) { return }
		defer sdl.ReleaseGPUTexture(device, target)
		frame := api.Frame{cmd=sdl.AcquireGPUCommandBuffer(device), target=target, width=16, height=16}
		if !testing.expect(t, frame.cmd != nil) { return }
		if !testing.expect(t, api.record_graphics(&hooks, &frame, &queue)) {
			_ = sdl.CancelGPUCommandBuffer(frame.cmd)
			return
		}
		pass := sdl.BeginGPUCopyPass(frame.cmd)
		sdl.DownloadFromGPUTexture(pass, {texture=target,w=16,h=16,d=1}, {transfer_buffer=read})
		sdl.EndGPUCopyPass(pass)
		if !testing.expect(t, sdl.SubmitGPUCommandBuffer(frame.cmd) && sdl.WaitForGPUIdle(device)) { return }
		pixels := cast(^Image)sdl.MapGPUTransferBuffer(device, read, false)
		if !testing.expect(t, pixels != nil) { return }
		defer sdl.UnmapGPUTransferBuffer(device, read)
		for pixel, x in pixels[15] {
			expected := x == i || x == 5 || x == (8 if i == 2 else 6) || x == 9
			if !expected { testing.expect_value(t, pixel.r, 255) }
			testing.expectf(t, (pixel.a == 255) == expected, "frame %d cell %d alpha %d", i, x, pixel.a)
		}
	}
	testing.expect(t, game.starts == 1 && game.builds == 2 && game.uploads == 3)
}

@(test)
cached_transfers :: proc(t: ^testing.T) {
	Game :: struct {
		images: [3]api.Texture,
		msaa: api.Texture,
		stream: api.Stream([2]u32, {.GRAPHICS_STORAGE_READ}),
		values: [2]u32,
	}
	if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
	defer sdl.Quit()
	device := sdl.CreateGPUDevice({.SPIRV}, true, "vulkan")
	if !testing.expect(t, device != nil) { return }
	defer sdl.DestroyGPUDevice(device)
	g: Game
	for &image in g.images {
		image = sdl.CreateGPUTexture(device, {
			type=.D2, format=.R8G8B8A8_UNORM, usage={.SAMPLER, .COLOR_TARGET},
			width=4, height=4, layer_count_or_depth=1, num_levels=1,
		})
		if !testing.expect(t, image != nil) { return }
	}
	defer for image in g.images { sdl.ReleaseGPUTexture(device, image) }
	if !testing.expect(t, api.create_stream(&g.stream, api.Graphics(device))) { return }
	defer api.release_stream(&g.stream)
	if sdl.GPUTextureSupportsSampleCount(device, .R8G8B8A8_UNORM, ._4) {
		g.msaa = sdl.CreateGPUTexture(device, {
			type=.D2, format=.R8G8B8A8_UNORM, usage={.COLOR_TARGET}, sample_count=._4,
			width=4, height=4, layer_count_or_depth=1, num_levels=1,
		})
		if !testing.expect(t, g.msaa != nil) { return }
	}
	defer if g.msaa != nil { sdl.ReleaseGPUTexture(device, g.msaa) }
	initial := g.stream.buffer
	read := sdl.CreateGPUTransferBuffer(device, {usage=.DOWNLOAD, size=72})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)
	systems: api.Subscriptions(Game)
	defer api.release_subscriptions(&systems)
	api.subscribe(&systems.graphics, proc() {
		api.start()
		defer api.end()
		g := api.state(Game)
		api.upload(&g.stream, g.values[:])
		api.update({{1,2}})
		if !api.build() { return }
		a, b, c := g.images[0], g.images[1], g.images[2]
		if g.msaa != nil {
			api.target(g.msaa)
			api.resolve(a)
		} else {
			api.target(a)
		}
		api.clear_color({0,1,0,1})
		api.target(c)
		api.clear_color({1,0,0,1})
		api.copy_texture({texture=a,w=4,h=4}, {texture=b,w=4,h=4})
		api.blit({texture=b,w=4,h=4}, {texture=c,x=1,y=1,w=2,h=2})
	})
	hooks := api.App_Hooks(Game){state=&g, subscriptions=&systems}
	defer api.release_render_plans(&hooks)
	q: api.Frame_Queue
	defer api.release_queue(&q)
	for i in 0..<2 {
		g.values = {10+u32(i), 20+u32(i)}
		f := api.Frame{cmd=sdl.AcquireGPUCommandBuffer(device)}
		if !testing.expect(t, api.record_graphics(&hooks, &f, &q)) { return }
		pass := sdl.BeginGPUCopyPass(f.cmd)
		sdl.DownloadFromGPUTexture(pass, {texture=g.images[2],w=4,h=4,d=1}, {transfer_buffer=read})
		sdl.DownloadFromGPUBuffer(pass, {initial, 0, 8}, {read, 64})
		sdl.EndGPUCopyPass(pass)
		if !testing.expect(t, sdl.SubmitGPUCommandBuffer(f.cmd) && sdl.WaitForGPUIdle(device)) { return }
		data := cast(^[18]u32)sdl.MapGPUTransferBuffer(device, read, false)
		if !testing.expect(t, data != nil) { return }
		defer sdl.UnmapGPUTransferBuffer(device, read)
		testing.expect(t, data[0] == 0xff0000ff && data[5] == 0xff00ff00)
		testing.expect(t, data[16] == 10 && data[17] == g.values[1])
	}
}
