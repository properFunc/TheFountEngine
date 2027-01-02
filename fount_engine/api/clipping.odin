package fount_api

import sdl "vendor:sdl3"

Pixel_Region :: sdl.Rect

@(private)
Clip :: struct {
	parent: ^Clip,
	area: Pixel_Region,
}

// Nested clips intersect in target pixels without rescaling the artwork
clip :: proc(area: Pixel_Region) {
	s := pass_settings(false)
	if s == nil { return }
	node := create(Clip)
	if node == nil { return }
	node.parent = s.clip
	left, top := max(area.x, 0), max(area.y, 0)
	right := clamp(i64(area.x)+i64(area.w), 0, i64(max(i32)))
	bottom := clamp(i64(area.y)+i64(area.h), 0, i64(max(i32)))
	if s.clip != nil {
		p := s.clip.area
		left, top = max(left, p.x), max(top, p.y)
		right, bottom = min(right, i64(p.x+p.w)), min(bottom, i64(p.y+p.h))
	}
	node.area = {left, top, max(0, i32(right)-left), max(0, i32(bottom)-top)}
	s.clip = node
}

end_clip :: proc() {
	r := render_scope()
	if .Failed in r.flags { return }
	if r.stage == nil || r.stage.spec.settings == nil || r.stage.spec.settings.clip == nil {
		panic("No active clip in this pass")
	}
	s := r.stage.spec.settings
	s.clip = s.clip.parent
}

@(private)
apply_clip :: proc "contextless" (pass: ^Pass, frame: ^Frame, settings: ^Pass_Settings, node: ^Clip) {
	if pass.clip == node { return }
	pass.clip = node
	if node != nil {
		sdl.SetGPUScissor(pass.raw, node.area)
		return
	}
	size := settings.extent
	if size == {} { size = {i32(frame.width), i32(frame.height)} }
	sdl.SetGPUScissor(pass.raw, {0, 0, size.x, size.y})
}
