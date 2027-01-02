#+build !freestanding
package fount_api

import "core:testing"
import sdl "vendor:sdl3"

@(test)
gpu_resources :: proc(t: ^testing.T) {
	if !testing.expect(t, sdl.Init(sdl.INIT_VIDEO)) { return }
	defer sdl.Quit()
	device := sdl.CreateGPUDevice({.SPIRV}, true, "vulkan")
	if !testing.expectf(t, device != nil, "%s", sdl.GetError()) { return }
	defer sdl.DestroyGPUDevice(device)
	check_target_resize(t, device)
	grouped_uploads(t, device)
	scope_updates(t, device)
	batch_uploads(t, device)
	delta_preserves_unwritten_elements(t, device)
}

delta_preserves_unwritten_elements :: proc(t: ^testing.T, device: ^sdl.GPUDevice) {

	stream: Stream([8]u32, {.INDEX})
	if !testing.expect(t, create_stream(&stream, Graphics(device))) { return }
	defer release_stream(&stream)
	read := sdl.CreateGPUTransferBuffer(device, {usage = .DOWNLOAD, size = stream.size})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)

	// Queue several replacements before waiting so earlier copies can still be in flight
	for i in 0..<4 {
		dst := map_stream(&stream)
		if !testing.expect(t, dst != nil) { return }
		cmd := sdl.AcquireGPUCommandBuffer(device)
		if !testing.expect(t, cmd != nil) { return }
		dst^ = {}
		switch i {
		case 0:
			testing.expect(t, !upload_count(&stream, cmd, -1))
			testing.expect(t, !upload_count(&stream, cmd, 9))
			testing.expect(t, upload_count(&stream, cmd, 0))
			dst = map_stream(&stream)
			if !testing.expect(t, dst != nil) { return }
			dst[0] = 99
			testing.expect(t, upload_count(&stream, cmd, 1))
			dst = map_stream(&stream)
			if !testing.expect(t, dst != nil) { return }
			testing.expect(t, !upload_delta(&stream, cmd, {{1, 2}}))
			dst^ = {1,2,3,4,5,6,7,8}
			testing.expect(t, upload_stream(&stream, cmd))
		case 1:
			dst[1], dst[2], dst[5] = 20, 30, 60
			testing.expect(t, !upload_delta(&stream, cmd, {{1, 3}, {2, 4}}))
			testing.expect(t, !upload_delta(&stream, cmd, {{7, 9}}))
			testing.expect(t, upload_delta(&stream, cmd, {{1, 3}, {5, 6}}))
		case 2:
			dst[0], dst[7] = 10, 80
			testing.expect(t, upload_delta(&stream, cmd, {{0, 1}, {7, 8}}))
		case 3:
			testing.expect(t, upload_delta(&stream, cmd, {}))
			copy := sdl.BeginGPUCopyPass(cmd)
			sdl.DownloadFromGPUBuffer(copy, {stream.buffer, 0, stream.size}, {read, 0})
			sdl.EndGPUCopyPass(copy)
		}
		if !testing.expect(t, sdl.SubmitGPUCommandBuffer(cmd)) { return }
	}
	if !testing.expect(t, sdl.WaitForGPUIdle(device)) { return }
	result := cast(^[8]u32)sdl.MapGPUTransferBuffer(device, read, false)
	if !testing.expect(t, result != nil) { return }
	defer sdl.UnmapGPUTransferBuffer(device, read)
	testing.expect_value(t, result^, [8]u32{10,20,30,4,5,60,7,80})
}

grouped_uploads :: proc(t: ^testing.T, device: ^sdl.GPUDevice) {
	fill :: proc "contextless" (value: u32, dst: ^[2]u32) {
		dst^ = {value, value+1}
	}
	pack :: proc "contextless" (count: int, dst: ^[2]u32) -> int {
		return count
	}
	pack_pair :: proc "contextless" (first, second: u32, dst: ^[2]u32) -> int {
		dst^ = {first, second}
		return 2
	}
	pack_scaled :: proc "contextless" (src: ^[2]u32, index: int, scale: f32, bias: u32, dst: ^[2]u32) -> int {
		dst[0] = u32(f32(src[index])*scale) + bias
		return 1
	}
	patch :: proc "contextless" (ranges: []Change, dst: ^[2]u32) -> []Change {
		dst[1] = 30
		return ranges
	}

	a, b, c: Stream([2]u32, {.INDEX})
	defer release_stream(&a)
	defer release_stream(&b)
	defer release_stream(&c)
	if !testing.expect(t, create_stream(&a, Graphics(device)) &&
	   create_stream(&b, Graphics(device)) && create_stream(&c, Graphics(device))) { return }
	read := sdl.CreateGPUTransferBuffer(device, {usage = .DOWNLOAD, size = 20})
	if !testing.expect(t, read != nil) { return }
	defer sdl.ReleaseGPUTransferBuffer(device, read)
	frame := Frame{cmd = sdl.AcquireGPUCommandBuffer(device)}
	if !testing.expect(t, frame.cmd != nil) { return }
	defer if frame.cmd != nil { _ = sdl.CancelGPUCommandBuffer(frame.cmd) }

	group := begin_uploads(&frame)
	defer end_uploads(&group)
	_, invalid := write_count(&group, &b, pack, 3)
	testing.expect(t, !invalid && !b.mapped)
	_, empty := write_count(&group, &b, pack, 0)
	testing.expect(t, empty && group.pass == nil)
	if !testing.expect(t, write_stream(&group, &c, fill, u32(20))) { return }
	end_uploads(&group)

	group = begin_uploads(&frame)
	pair, wrote := write_count(&group, &a, pack_pair, u32(10), u32(11))
	if !testing.expect(t, wrote && pair == 2) { return }
	first := group.pass
	values := [2]u32{5, 20}
	count, ok := write_count(&group, &b, pack_scaled, &values, 1, f32(2), u32(2))
	testing.expect(t, ok && count == 1 && first != nil && first == group.pass)
	testing.expect(t, !write_delta(&group, &c, patch, []Change{{1, 3}}) && !c.mapped)
	if !testing.expect(t, write_delta(&group, &c, patch, []Change{{1, 2}})) { return }
	testing.expect(t, group.pass == first)
	end_uploads(&group)
	testing.expect(t, !write_stream(&group, &a, fill, u32(99)))

	pass := sdl.BeginGPUCopyPass(frame.cmd)
	sdl.DownloadFromGPUBuffer(pass, {a.buffer, 0, 8}, {read, 0})
	sdl.DownloadFromGPUBuffer(pass, {b.buffer, 0, 4}, {read, 8})
	sdl.DownloadFromGPUBuffer(pass, {c.buffer, 0, 8}, {read, 12})
	sdl.EndGPUCopyPass(pass)
	submitted := sdl.SubmitGPUCommandBuffer(frame.cmd)
	frame.cmd = nil
	if !testing.expect(t, submitted && sdl.WaitForGPUIdle(device)) { return }
	result := cast(^[5]u32)sdl.MapGPUTransferBuffer(device, read, false)
	if !testing.expect(t, result != nil) { return }
	defer sdl.UnmapGPUTransferBuffer(device, read)
	testing.expect_value(t, result^, [5]u32{10, 11, 42, 20, 30})
}

batch_uploads :: proc(t: ^testing.T, device: ^sdl.GPUDevice) {
	stream: Stream([3]u32, {.GRAPHICS_STORAGE_READ})
	if !testing.expect(t, create_stream(&stream, Graphics(device))) { return }
	defer release_stream(&stream)
	frame := Frame{cmd=sdl.AcquireGPUCommandBuffer(device)}
	if !testing.expect(t, frame.cmd != nil) { return }
	order: [2]int
	stages := [?]Stage{
		render(nil, {draw(nil, 3), draw(nil, 6)}),
		render(nil, {draw(nil, 9)}, .LOAD),
	}
	spans := [?][]Block(u32){{{group=1, records={5,7}}}, {{records={8,9}}}}
	testing.expect(t, !write_batches(&frame, &stream, stages[:], spans[:], order[:]) && !stream.mapped)
	stages[0] = render(nil, {draw(nil, 3), draw(nil, 6)})
	spans[1][0].records = {8}
	if testing.expect(t, write_batches(&frame, &stream, stages[:], spans[:], order[:])) {
		testing.expect(t, len(stages[0].draws) == 1 && stages[0].draws[0].vertices == 6)
		testing.expect(t, stages[0].draws[0].storage == stream.buffer && stages[1].draws[0].first == 2)
	}
	testing.expect(t, sdl.SubmitGPUCommandBuffer(frame.cmd))
}
