package fount_api

import "core:math/linalg"
import view_camera "fount:fount_engine/camera"

Camera :: view_camera.Camera
Frustum :: view_camera.Frustum
perspective :: view_camera.perspective

// A bound list replaces the default camera for this execution
@(private)
camera_at :: proc "contextless" (frame: ^Frame, index: u8) -> ^Camera {
	if len(frame.cameras) == 0 { return &frame.camera }
	return &frame.cameras[index]
}

// Keep edge contacts and use the widest visible slice of the box
@(private)
visible_in :: proc "contextless" (view: Frustum, center, half_size: [2]f32, depth: f32, half_depth: f32 = 0) -> bool {
	if view.far == 0 { return true }
	if depth + half_depth < view.near || depth - half_depth > view.far { return false }
	limit := view.half_span_at_unit_depth * min(depth + half_depth, view.far) + half_size
	return abs(center.x) <= limit.x && abs(center.y) <= limit.y
}

visible :: proc{visible_in, scope_visible}

// Camera space with positive depth pointing forward
@(private)
scope_visible :: proc(center: [3]f32, half_size: [3]f32 = {}) -> bool {
	if .Unculled in render_scope().flags { return true }
	return visible_in(camera().frustum, center.xy, half_size.xy, center.z, half_size.z)
}

interpolate :: proc(previous, current: $T) -> T {
	return previous + (current - previous) * interpolation()
}

// Pixel coordinates start at the upper left, Z is normalized device depth
project :: proc(position: [3]f32, area := Region{}) -> ([3]f32, bool) {
	region := area
	if region == {} { region = drawing_region() }
	if !(region.width > 0 && region.height > 0) { return {}, false }
	p := projection() * [4]f32{position.x, position.y, position.z, 1}
	if !(p.w > 0) { return {}, false }
	n := p.xyz / p.w
	return {region.x + (1+n.x)*region.width*0.5, region.y + (1-n.y)*region.height*0.5, n.z}, true
}

unproject :: proc(pixel: [3]f32, area := Region{}) -> ([3]f32, bool) {
	region := area
	if region == {} { region = drawing_region() }
	if !(region.width > 0 && region.height > 0) { return {}, false }
	inverse, ok := linalg.matrix_inverse_lu_decomposition(projection())
	if !ok { return {}, false }
	x := 2*(pixel.x-region.x)/region.width - 1
	y := 1 - 2*(pixel.y-region.y)/region.height
	p := inverse * [4]f32{x, y, pixel.z, 1}
	if !(p.w > 0) { return {}, false }
	return p.xyz / p.w, true
}

Bounds :: struct {
	center, half_size: [3]f32,
}

// Preserve source order and borrow the original slice when nothing changes
filter :: proc(items: []$T, $keep: proc(item: T) -> bool) -> []T {
	render_scope()
	for item, i in items {
		if keep(item) { continue }
		if i+1 == len(items) { return items[:i] }
		out := reserve(T, len(items)-1)
		if out == nil { return nil }
		count := copy(out, items[:i])
		for candidate in items[i+1:] {
			if !keep(candidate) { continue }
			out[count] = candidate
			count += 1
		}
		return out[:count]
	}
	return items
}

cull :: proc{cull_bounds, cull_items}

@(private)
cull_bounds :: proc(items: []Bounds) -> []Bounds {
	return cull_items(items, proc(box: Bounds) -> Bounds { return box })
}

@(private)
cull_items :: proc(items: []$T, $bounds: proc(item: T) -> Bounds) -> []T {
	if .Unculled in render_scope().flags { return items }
	return filter(items, proc(item: T) -> bool {
		box := bounds(item)
		return visible(box.center, box.half_size)
	})
}
