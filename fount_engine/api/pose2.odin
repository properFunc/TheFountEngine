package fount_api

import sdl "vendor:sdl3"
import buffers "fount:fount_sdl/buffers/data"

Pose_Instance :: buffers.Pose_Instance

// Optional history columns share the pose slice's index space
Pose2_Batch :: struct {
	poses: #soa[]Pose_Instance,
	half_size: [2]f32,
	previous_x, previous_y: []f32,
	camera: u8,
	unculled: bool,
}

// Stable compaction into the caller's destination, including mapped transfer memory
pack_pose2 :: proc "contextless" (
	frame: ^Frame, batch: Pose2_Batch, dst: []$T,
	$emit: proc "contextless" (src: $Source, index: int, pose: Pose_Instance, inside: bool, out: ^T) -> bool,
	src: Source,
) -> int {
	n := len(batch.poses)
	if n > len(dst) { return -1 }
	if batch.previous_x != nil && len(batch.previous_x) != n { return -1 }
	if batch.previous_y != nil && len(batch.previous_y) != n { return -1 }

	if int(batch.camera) >= max(1, len(frame.cameras)) { return -1 }
	view, alpha := camera_at(frame, batch.camera).frustum, frame.interpolation
	count := 0
	for item, i in batch.poses {
		p := item
		if batch.previous_x != nil {
			x := batch.previous_x[i]
			p.pose.x = x + (p.pose.x - x) * alpha
		}
		if batch.previous_y != nil {
			y := batch.previous_y[i]
			p.pose.y = y + (p.pose.y - y) * alpha
		}
		inside := batch.unculled || visible(view, {p.pose.x, p.pose.y}, batch.half_size, p.depth)
		if emit(src, i, p, inside, &dst[count]) { count += 1 }
	}
	return count
}

@(private)
keep_pose2 :: proc "contextless" (_: rawptr, _: int, p: Pose_Instance, inside: bool, out: ^Pose_Instance) -> bool {
	if inside { out^ = p }
	return inside
}

@(private)
Projected_Size :: struct {
	scale, offset, max_w: f32,
}

@(private)
keep_fitted :: proc "contextless" (size: ^Projected_Size, _: int, p: Pose_Instance, inside: bool, out: ^Pose_Instance) -> bool {
	if !inside { return false }
	size.max_w = max(size.max_w, abs(size.scale*p.depth + size.offset))
	out^ = p
	return true
}

@(private)
projected_area :: proc "contextless" (projection: matrix[4,4]f32, width, height: u32) -> f32 {
	if projection[3,0] != 0 || projection[3,1] != 0 { return 0 }
	det := projection[0,0]*projection[1,1] - projection[0,1]*projection[1,0]
	return abs(det) * f32(width)*f32(height) * 0.25
}

// Use the smallest projected instance so the batch stays one draw
@(private)
select_outline :: proc "contextless" (
	shape: ^Sprite_Outline, projection: matrix[4,4]f32, width, height: u32, max_w, min_pixels: f32,
) -> ^Sprite_Outline {
	if shape.vertices == 0 || min_pixels == 0 { return shape }
	if max_w == 0 { return &unit_quad }
	area := projected_area(projection, width, height)
	if area * shape.min_area < min_pixels * max_w * max_w { return &unit_quad }
	return shape
}

// Unit quads use the half diagonal as a conservative bound at every angle
draw_pose2 :: proc "contextless" (
	frame: ^Frame, pipeline: $P, stream: ^Stream([$N]Pose_Instance, $Usage),
	poses: #soa[]Pose_Instance, previous_x: []f32 = nil, previous_y: []f32 = nil,
	textures: []sdl.GPUTextureSamplerBinding = nil, fragment: []u8 = nil,
	camera: u8 = 0, outline: ^Sprite_Outline = nil, min_triangle_pixels: f32 = 4,
) -> (call: Draw, ok: bool) {
	#assert(.GRAPHICS_STORAGE_READ in Usage)
	#assert(P == Handle || P == Program)
	when P == Program {
		if !pipeline.camera { return {}, false }
	}
	if frame.cmd == nil || !(min_triangle_pixels >= 0) { return {}, false }
	if int(camera) >= max(1, len(frame.cameras)) { return {}, false }
	dst := map_stream(stream)
	if dst == nil { return {}, false }
	batch := Pose2_Batch{poses, {0.707107, 0.707107}, previous_x, previous_y, camera, false}
	shape := outline
	n: int
	if outline != nil && min_triangle_pixels > 0 {
		m := &camera_at(frame, camera).projection
		size := Projected_Size{scale=m[3,2], offset=m[3,3]}
		n = pack_pose2(frame, batch, dst[:], keep_fitted, &size)
		shape = select_outline(outline, m^, frame.width, frame.height, size.max_w, min_triangle_pixels)
	} else {
		n = pack_pose2(frame, batch, dst[:], keep_pose2, rawptr(nil))
	}
	finish_count(frame, &stream.storage, n, N, size_of(Pose_Instance)) or_return
	handle: Handle
	when P == Program { handle = pipeline.handle } else { handle = pipeline }
	call = draw(handle, 6, u32(n), storage=stream.buffer, world=true, textures=textures, fragment=fragment, camera=camera)
	if shape != nil {
		call.vertices = shape.vertices
		call.vertex[1] = uniform(&shape.points)
	}
	return call, true
}
