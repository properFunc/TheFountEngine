package fount_api

import sdl "vendor:sdl3"

// Matches the Pose2 shader's 16 byte stride without relying on CPU padding
Sprite_Instance :: struct {
	xy: [2]f32,
	angle_geometry: u32,
	depth: f32,
}

#assert(size_of(Sprite_Instance) == 16)

Sprite_Info :: struct {
	vertices: u32,
	min_area: f32,
}

// Entries zero through N-1 follow the source array, N is the fallback quad
Sprite_Table :: struct($N: int) {
	gfx: Graphics,
	buffer: ^sdl.GPUBuffer,
	entries: [N]Sprite_Info,
}

create_sprite_table :: proc "contextless" (
	table: ^Sprite_Table($N), gfx: Graphics, shapes: ^[N]Sprite_Outline,
) -> (ok: bool) {
	#assert(N > 0 && N <= 65535)
	if gfx == nil || table.buffer != nil { return false }
	for &shape in shapes {
		if shape.vertices > 18 || shape.vertices%3 != 0 { return false }
	}
	stream: Stream([N+1][8][2]f32, {.GRAPHICS_STORAGE_READ})
	if !create_stream(&stream, gfx) { return false }
	defer if !ok { release_stream(&stream) }
	points := map_stream(&stream)
	if points == nil { return false }
	for &shape, i in shapes {
		points[i] = shape.points
		// Collapse unused triangles when a batch contains longer fans
		for j in int(shape.vertices/3)+2..<8 { points[i][j] = shape.points[0] }
	}
	points[N] = unit_quad.points
	device := cast(^sdl.GPUDevice)gfx
	cmd := sdl.AcquireGPUCommandBuffer(device)
	if cmd == nil { return false }
	if !upload_stream(&stream.storage, cmd) {
		_ = sdl.CancelGPUCommandBuffer(cmd)
		return false
	}
	if !sdl.SubmitGPUCommandBuffer(cmd) { return false }
	sdl.ReleaseGPUTransferBuffer(device, stream.transfer)
	table.gfx, table.buffer = gfx, stream.buffer
	for &shape, i in shapes { table.entries[i] = {shape.vertices, shape.min_area} }
	return true
}

release_sprite_table :: proc "contextless" (table: ^Sprite_Table($N)) {
	if table.buffer == nil { return }
	sdl.ReleaseGPUBuffer(cast(^sdl.GPUDevice)table.gfx, table.buffer)
	table^ = {}
}

@(private)
Sprite_Pack :: struct {
	entries: []Sprite_Info,
	indices: []u16,
	area, threshold, scale, offset: f32,
	vertices: u32,
}

@(private)
emit_sprite :: proc "contextless" (src: ^Sprite_Pack, i: int, p: Pose_Instance, inside: bool, out: ^Sprite_Instance) -> bool {
	if !inside { return false }
	id := int(src.indices[i])
	info := src.entries[id]
	if info.vertices == 0 { return false }
	if src.threshold > 0 {
		w := src.scale*p.depth + src.offset
		if w == 0 || src.area*info.min_area < src.threshold*w*w {
			id = len(src.entries)
			info.vertices = 6
		}
	}
	src.vertices = max(src.vertices, info.vertices)
	out^ = {{p.pose.x, p.pose.y}, u32(id)<<16 | u32(p.pose.z), p.depth}
	return true
}

// Each draw borrows its own bindings through execution or preparation
draw_sprites :: proc "contextless" (
	frame: ^Frame, pipeline: $P, stream: ^Stream([$Capacity]Sprite_Instance, $Usage),
	table: ^Sprite_Table($N), bindings: ^Resources, batch: Pose2_Batch, indices: []u16,
	textures: []Texture_Binding = nil, fragment: []u8 = nil, min_triangle_pixels: f32 = 4,
) -> (call: Draw, ok: bool) {
	#assert(.GRAPHICS_STORAGE_READ in Usage)
	#assert(P == Handle || P == Program)
	when P == Program {
		if !pipeline.camera { return {}, false }
	}
	if frame.cmd == nil || table.buffer == nil || stream.gfx != table.gfx || !(min_triangle_pixels >= 0) { return {}, false }
	if len(indices) != len(batch.poses) || int(batch.camera) >= max(1, len(frame.cameras)) { return {}, false }
	for id in indices { if int(id) >= N { return {}, false } }
	m := &camera_at(frame, batch.camera).projection
	src := Sprite_Pack{
		entries=table.entries[:], indices=indices, threshold=min_triangle_pixels,
		scale=m[3,2], offset=m[3,3], area=projected_area(m^, frame.width, frame.height),
	}
	dst := map_stream(stream)
	if dst == nil { return {}, false }
	n := pack_pose2(frame, batch, dst[:], emit_sprite, &src)
	finish_count(frame, &stream.storage, n, Capacity, size_of(Sprite_Instance)) or_return
	bindings^ = {vertex={.Material,.Instance}}
	bindings.buffers[.Material] = table.buffer
	bindings.buffers[.Instance] = stream.buffer
	handle: Handle
	when P == Program { handle = pipeline.handle } else { handle = pipeline }
	return draw(handle, src.vertices, u32(n), resources=bindings, world=true,
		textures=textures, fragment=fragment, camera=batch.camera), true
}
