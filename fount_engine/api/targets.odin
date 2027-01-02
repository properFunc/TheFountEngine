package fount_api

import "base:intrinsics"
import "core:slice"
import sdl "vendor:sdl3"
import data "fount:fount_sdl/targets/data"

Target :: data.Target
target_dimensions :: data.dimensions

// Keep graphics handle and layout fixed until release
Targets :: struct($ID: typeid) where intrinsics.type_is_enum(ID) {
	images: [ID]^sdl.GPUTexture,
	width, height: u32,
	gfx: Graphics,
	layout: [ID]Target,
}

release_targets :: proc "contextless" (set: ^Targets($ID)) {
	release_images(cast(^sdl.GPUDevice)set.gfx, slice.enumerated_array(&set.images))
	set.width, set.height = 0, 0
}

// Changed means all previous image handles and cached contents are invalid
resize_targets :: proc "contextless" (set: ^Targets($ID), frame: ^Frame) -> (changed, ok: bool) {
	#assert(min(ID) == ID(0) && intrinsics.type_enum_is_contiguous(ID))
	if set.gfx == nil || frame.width == 0 || frame.height == 0 { return false, false }
	if set.width == frame.width && set.height == frame.height { return false, true }

	next: [ID]^sdl.GPUTexture
	layout := slice.enumerated_array(&set.layout)
	images := slice.enumerated_array(&next)
	device := cast(^sdl.GPUDevice)set.gfx
	if !create_images(device, frame.width, frame.height, layout, images) { return false, false }
	release_images(device, slice.enumerated_array(&set.images))
	set.images = next
	set.width, set.height = frame.width, frame.height
	return true, true
}
