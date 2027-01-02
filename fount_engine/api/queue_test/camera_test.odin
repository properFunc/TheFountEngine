package queue_test

import "core:testing"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

@(test)
swap_camera :: proc(t: ^testing.T) {
	if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
	defer sdl.Quit()
	device := sdl.CreateGPUDevice({.SPIRV}, true, "vulkan")
	if !testing.expectf(t, device != nil, "%s", sdl.GetError()) { return }
	defer sdl.DestroyGPUDevice(device)
	Color :: sdl.GPUTextureFormat.R8G8B8A8_UNORM
	shaders := [?]api.Shader{
		{code=#load(Dir+"pose2.vert"), camera=true},
		{code=#load(Dir+"pose.frag")},
		{code=#load(Dir+"fitted.vert"), camera=true},
		{code=#load(Dir+"table.vert"), camera=true},
	}
	ID :: enum {Quad, Fitted, Table}
	specs := [ID]api.Pipeline{
		.Quad={vertex=0,fragment=1,color=Color},
		.Fitted={vertex=2,fragment=1,color=Color},
		.Table={vertex=3,fragment=1,color=Color},
	}
	pipelines: [ID]api.Program
	if !testing.expect(t, api.create_pipelines(&pipelines, {api.Graphics(device), shaders[:], &specs})) { return }
	defer api.release(api.Graphics(device), &pipelines)
	stream: api.Stream([2]api.Pose_Instance, {.GRAPHICS_STORAGE_READ})
	if !testing.expect(t, api.create_stream(&stream, api.Graphics(device))) { return }
	defer api.release_stream(&stream)
	target := sdl.CreateGPUTexture(device, {
		type=.D2, format=Color, usage={.COLOR_TARGET}, width=16, height=16, layer_count_or_depth=1, num_levels=1,
	})
	if !testing.expect(t, target != nil) { return }
	defer sdl.ReleaseGPUTexture(device, target)
	Image :: [16][16][4]u8
	read := sdl.CreateGPUTransferBuffer(device, {usage=.DOWNLOAD, size=size_of(Image)})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)

	poses: #soa[2]api.Pose_Instance
	poses[0] = {pose={4,0,0}, depth=2}
	poses[1] = {pose={-0.5,0,16384}, depth=2}
	shifted := api.Camera{projection=1}
	shifted.projection[0,3] = 1
	shifted.projection[2,2] = 0.25
	cameras := [?]api.Camera{api.perspective(16,16), shifted}
	prepared: api.Prepared
	defer api.release(&prepared)
	mask: [16*16]u8
	for &a, j in mask {
		if abs(2*(j%16)-15)+abs(2*(j/16)-15) <= 16 { a = 255 }
	}
	shape, fitted := api.fit_sprite(mask[:], 16, 16)
	if !testing.expect(t, fitted && shape.vertices == 18) { return }
	indexed: api.Stream([2]api.Sprite_Instance, {.GRAPHICS_STORAGE_READ})
	if !testing.expect(t, api.create_stream(&indexed, api.Graphics(device))) { return }
	defer api.release_stream(&indexed)
	for &a, i in mask { a = u8(i%16 >= 5 && i%16 < 11) }
	bar, _ := api.fit_sprite(mask[:], 16, 16)
	shapes := [?]api.Sprite_Outline{shape, bar}
	table: api.Sprite_Table(2)
	if !testing.expect(t, api.create_sprite_table(&table, api.Graphics(device), &shapes)) { return }
	defer api.release_sprite_table(&table)
	for i in 0..<7 {
		frame := api.Frame{cmd=sdl.AcquireGPUCommandBuffer(device), target=target, width=16, height=16, camera=cameras[0]}
		if !testing.expect(t, frame.cmd != nil) { return }
		defer if frame.cmd != nil { _ = sdl.CancelGPUCommandBuffer(frame.cmd) }
		if i == 0 {
			quads, ok := api.draw_pose2(&frame, pipelines[.Quad], &stream, poses[:])
			if !testing.expect(t, ok && quads.instances == 1) { return }
			if !testing.expect(t, api.execute(&frame, {api.render(target, {quads})})) { return }
		} else if i >= 5 {
			poses[0].pose.x = 0.5
			batch := api.Pose2_Batch{poses=poses[:], half_size={0.707107,0.707107}}
			bindings: api.Resources
			_, invalid := api.draw_sprites(&frame, pipelines[.Table], &indexed, &table, &bindings, batch, {0,2})
			if !testing.expect(t, !invalid && !indexed.mapped) { return }
			d, ok := api.draw_sprites(&frame, pipelines[.Table], &indexed, &table, &bindings, batch, {0,1},
				min_triangle_pixels=0 if i == 5 else 100)
			if !testing.expect(t, ok && d.instances == 2 && d.vertices == (18 if i == 5 else 6)) { return }
			if !testing.expect(t, len(d.vertex[1]) == 0 && api.prepare(&prepared, {api.render(target, {d})})) { return }
			if !testing.expect(t, api.execute(&frame, &prepared)) { return }
		} else {
			frame.cameras = cameras[:]
			if i == 1 {
				draw, ok := api.draw_pose2(&frame, pipelines[.Fitted], &stream, poses[:], camera=1, outline=&shape, min_triangle_pixels=2)
				if !testing.expect(t, ok && draw.instances == 2 && draw.vertices == 18) { return }
				if !testing.expect(t, api.prepare(&prepared, {api.render(nil, {draw})})) { return }
				frame.cameras = cameras[:1]
				testing.expect(t, !api.execute(&frame, &prepared))
				frame.cameras = cameras[:]
			} else if i == 2 {
				cameras[1].projection[0,3] = 0.5
			}
			if i == 4 {
				draw, ok := api.draw_pose2(&frame, pipelines[.Fitted], &stream, poses[:], camera=1, outline=&shape)
				if !testing.expect(t, ok && draw.vertices == 6) { return }
				if !testing.expect(t, api.execute(&frame, {api.render(target, {draw})})) { return }
			} else if i == 3 {
				cameras[1] = shifted
				left := api.draw(pipelines[.Quad], 6, 2, storage=stream.buffer)
				right := api.draw(pipelines[.Quad], 6, 2, storage=stream.buffer, camera=1)
				if !testing.expect(t, api.execute(&frame, {api.render(target, {left, right})})) { return }
			} else if !testing.expect(t, api.execute(&frame, &prepared)) { return }
		}
		copy := sdl.BeginGPUCopyPass(frame.cmd)
		sdl.DownloadFromGPUTexture(copy, {texture=target,w=16,h=16,d=1}, {transfer_buffer=read})
		sdl.EndGPUCopyPass(copy)
		submitted := sdl.SubmitGPUCommandBuffer(frame.cmd)
		frame.cmd = nil
		if !testing.expect(t, submitted && sdl.WaitForGPUIdle(device)) { return }
		pixels := cast(^Image)sdl.MapGPUTransferBuffer(device, read, false)
		if !testing.expect(t, pixels != nil) { return }
		defer sdl.UnmapGPUTransferBuffer(device, read)
		if i >= 5 {
			// Rotated bar on the left and diamond on the right
			testing.expect(t, pixels[8][1].a == 255 && pixels[5][12].a == 255)
			testing.expect(t, pixels[5][4].a == (0 if i == 5 else 255))
			testing.expect(t, pixels[4][8].a == (0 if i == 5 else 255))
			continue
		}
		if i == 4 {
			testing.expect(t, pixels[4][8].a == 255)
			continue
		}
		if i == 3 {
			testing.expect(t, pixels[8][4].a == 255 && pixels[8][12].a == 255)
			continue
		}
		centers := [3]int{4,12,8}
		x := centers[i]
		if i > 0 { testing.expect(t, pixels[4][x-4].a == 0) }
		testing.expect(t, pixels[8][x].a == 255 && pixels[8][i == 0 ? 15 : 0].a == 0)
		// A quarter turn makes local Y decrease toward screen right
		testing.expect(t, pixels[8][x-2].g > pixels[8][x+2].g)
	}
}
