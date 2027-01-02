package queue_test

import "core:testing"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

Dir :: #config(SHADER_DIR, "") + "/"

@(test)
compute_to_graphics :: proc(t: ^testing.T) {
	if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
	defer sdl.Quit()
	device := sdl.CreateGPUDevice({.SPIRV}, true, "vulkan")
	if !testing.expectf(t, device != nil, "%s", sdl.GetError()) { return }
	defer sdl.DestroyGPUDevice(device)
	code := #load(Dir+"tint.comp")
	pipeline := sdl.CreateGPUComputePipeline(device, {
		code=raw_data(code), code_size=uint(len(code)), entrypoint="main", format={.SPIRV},
		num_readonly_storage_buffers=1, num_readwrite_storage_buffers=1,
		threadcount_x=1, threadcount_y=1, threadcount_z=1,
	})
	if !testing.expectf(t, pipeline != nil, "%s", sdl.GetError()) { return }
	defer sdl.ReleaseGPUComputePipeline(device, pipeline)

	Color :: sdl.GPUTextureFormat.R8G8B8A8_UNORM
	shaders := [?]api.Shader{
		{code=#load(Dir+"tile.vert")},
		{code=#load(Dir+"tile.frag")},
	}
	specs := [?]api.Pipeline{{vertex=0,fragment=1,color=Color},{vertex=0,fragment=1,color=Color}}
	handles: [2]api.Handle
	if !testing.expect(t, api.create_pipelines_raw(device, shaders[:], specs[:], handles[:])) { return }
	defer api.release_raw(device, handles[:])

	Tile :: [4]f32
	input: api.Stream([2]Tile, {.COMPUTE_STORAGE_READ})
	if !testing.expect(t, api.create_stream(&input, api.Graphics(device))) { return }
	defer api.release_stream(&input)
	output := sdl.CreateGPUBuffer(device, {size=input.size, usage={.COMPUTE_STORAGE_WRITE,.GRAPHICS_STORAGE_READ}})
	if !testing.expect(t, output != nil) { return }
	defer sdl.ReleaseGPUBuffer(device, output)
	target := sdl.CreateGPUTexture(device, {
		type=.D2, format=Color, usage={.COLOR_TARGET}, width=4, height=2, layer_count_or_depth=1, num_levels=1,
	})
	if !testing.expect(t, target != nil) { return }
	defer sdl.ReleaseGPUTexture(device, target)
	read := sdl.CreateGPUTransferBuffer(device, {usage=.DOWNLOAD, size=32})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)

	blocks := [?]api.Block(Tile){
		{group=2, records={{1,0,0,0}}},
		{group=1, records={{0,1,0,1}}},
	}
	compute := api.Compute{pipeline=pipeline, input=input.buffer, output=output, groups={2,1,1}}
	resources := api.Resources{vertex={.Instance}}
	resources.buffers[.Instance] = output
	Placement :: struct { first: u32, x: f32 }
	placements: [4]Placement
	draws: [4]api.Draw
	stages := [?]api.Stage{
		{group=2, compute=&compute},
		{group=1, target=target, load=.CLEAR, draws=draws[:]},
	}
	frame := api.Frame{cmd=sdl.AcquireGPUCommandBuffer(device)}
	if !testing.expect(t, frame.cmd != nil) { return }
	defer if frame.cmd != nil { _ = sdl.CancelGPUCommandBuffer(frame.cmd) }
	order: [4]int
	too_many := [?]api.Block(Tile){{records={{},{},{}}}}
	testing.expect(t, !api.upload_blocks(&frame, &input, too_many[:], order[:]) && !input.mapped)
	if !testing.expect(t, api.upload_blocks(&frame, &input, blocks[:], order[:])) { return }
	for &d, i in draws {
		k := i%2
		placements[i] = {blocks[k].first, f32(k)}
		d = {group=u8(k+1), pipeline=handles[k], resources=&resources, vertices=3, instances=1,
		     vertex={api.uniform(&placements[i]),nil}}
	}
	// Only the second indirect record draws the right tile
	args: api.Stream([2]sdl.GPUIndirectDrawCommand, {.INDIRECT})
	if !testing.expect(t, api.create_stream(&args, api.Graphics(device))) { return }
	defer api.release_stream(&args)
	mapped := api.map_stream(&args)
	if !testing.expect(t, mapped != nil) { return }
	mapped^ = {{}, {num_vertices=3, num_instances=1}}
	if !testing.expect(t, api.upload_count(&args, frame.cmd, 2)) { return }
	indirect := resources
	indirect.indirect = args.buffer
	indirect.indirect_offset = size_of(sdl.GPUIndirectDrawCommand)
	draws[1].resources = &indirect
	draws[3].resources = &indirect
	prepared: api.Prepared
	defer api.release(&prepared)
	if !testing.expect(t, api.prepare(&prepared, stages[:])) { return }
	for iteration in 0..<3 {
		if iteration == 0 {
			if !testing.expect(t, api.execute(&frame, stages[:], order[:])) { return }
			testing.expect(t, stages[0].compute == &compute && order == [4]int{0,2,1,3})
		} else {
			frame.cmd = sdl.AcquireGPUCommandBuffer(device)
			if !testing.expect(t, frame.cmd != nil) { return }
			// Only the uniform bytes change between prepared submissions
			if iteration == 2 {
				for &placement in placements { placement.x = 1 - placement.x }
			}
			if !testing.expect(t, api.execute(&frame, &prepared)) { return }
		}
		copy := sdl.BeginGPUCopyPass(frame.cmd)
		sdl.DownloadFromGPUTexture(copy, {texture=target,w=4,h=2,d=1}, {transfer_buffer=read})
		sdl.EndGPUCopyPass(copy)
		submitted := sdl.SubmitGPUCommandBuffer(frame.cmd)
		frame.cmd = nil
		if !testing.expect(t, submitted && sdl.WaitForGPUIdle(device)) { return }
		pixels := cast(^[8][4]u8)sdl.MapGPUTransferBuffer(device, read, false)
		if !testing.expect(t, pixels != nil) { return }
		defer sdl.UnmapGPUTransferBuffer(device, read)
		left := iteration == 2 ? 2 : 0
		testing.expect_value(t, pixels[left], [4]u8{0,0,255,255})
		testing.expect_value(t, pixels[2-left], [4]u8{0,255,0,255})
	}
}
