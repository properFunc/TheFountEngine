package fount_api

import sdl "vendor:sdl3"

Texture_Region :: sdl.GPUBlitRegion

@(private)
Texture_Transfer :: struct {
	source, destination: Texture_Region,
	blit: bool,
}

// Transfers pin both neighboring passes in description order
@(private)
queue_transfer :: proc(source, destination: Texture_Region, scale: bool) {
	r := render_scope()
	if .Failed in r.flags { return }
	if source.texture == nil || destination.texture == nil || source.texture == destination.texture {
		panic("Texture transfers require two distinct textures")
	}
	if source.w == 0 || source.h == 0 || destination.w == 0 || destination.h == 0 {
		panic("Texture transfers require nonempty regions")
	}
	if !scale && (source.w != destination.w || source.h != destination.h) {
		panic("Use blit to scale between regions")
	}
	job := create(Texture_Transfer)
	if job == nil { return }
	job^ = {source, destination, scale}
	_, ok := queue_stage(r.queue, {transfer=job})
	if !ok { r.flags += {.Failed} }
	r.stage = nil
}

copy_texture :: proc(source, destination: Texture_Region) {
	queue_transfer(source, destination, false)
}

blit :: proc(source, destination: Texture_Region) {
	queue_transfer(source, destination, true)
}

@(private)
transfer_texture :: proc "contextless" (frame: ^Frame, job: ^Texture_Transfer) {
	a, b := job.source, job.destination
	if job.blit {
		sdl.BlitGPUTexture(frame.cmd, {source=a, destination=b, load_op=.LOAD, filter=.LINEAR})
		return
	}
	pass := sdl.BeginGPUCopyPass(frame.cmd)
	sdl.CopyGPUTextureToTexture(pass,
		{a.texture, a.mip_level, a.layer_or_depth_plane, a.x, a.y, 0},
		{b.texture, b.mip_level, b.layer_or_depth_plane, b.x, b.y, 0},
		a.w, a.h, 1, false)
	sdl.EndGPUCopyPass(pass)
}

// Keep the buffer handle captured by cached bindings
update :: proc(changes: []Change) {
	r := render_scope()
	if .Failed in r.flags { return }
	u := r.upload
	if u == nil || u.count != u.capacity { panic("Updates need a full source slice") }
	u.partial, u.changes = true, changes
}
