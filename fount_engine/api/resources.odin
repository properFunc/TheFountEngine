package fount_api

import "base:intrinsics"
import "core:slice"
import sdl "vendor:sdl3"

// A typed pipeline keeps the shader convention alongside the GPU handle
Program :: struct {
	handle: Handle,
	camera: bool,
	key: u8,
	vertices: u32,
}

Pipeline_Set :: struct($ID: typeid) {
	gfx: Graphics,
	shaders: []Shader,
	specs: ^[ID]Pipeline,
}

create_pipelines :: proc{create_handles, create_programs}
release :: proc{release_handles, release_programs, release_prepared}

create_programs :: proc "contextless" (programs: ^[$ID]Program, set: Pipeline_Set(ID)) -> bool {
	for p in programs {
		if p.handle != nil { return false }
	}
	handles: [ID]Handle
	create_handles(&handles, set) or_return
	for &p, id in programs {
		vs := set.shaders[set.specs[id].vertex]
		p = {handles[id], vs.camera, u8(1 + int(id)%255), vs.vertices != 0 ? vs.vertices : 3}
	}
	return true
}

release_programs :: proc "contextless" (gfx: Graphics, programs: ^[$ID]Program) {
	handles: [ID]Handle
	for &p, id in programs {
		handles[id] = p.handle
		p = {}
	}
	release_handles(gfx, &handles)
}

create_handles :: proc "contextless" (handles: ^[$ID]Handle, set: Pipeline_Set(ID)) -> bool {
	#assert(min(ID) == ID(0) && intrinsics.type_enum_is_contiguous(ID))
	if set.gfx == nil || set.specs == nil { return false }
	return create_pipelines_raw(cast(^sdl.GPUDevice)set.gfx, set.shaders, slice.enumerated_array(set.specs), slice.enumerated_array(handles))
}

release_handles :: proc "contextless" (gfx: Graphics, handles: ^[$ID]Handle) {
	release_raw(cast(^sdl.GPUDevice)gfx, slice.enumerated_array(handles))
}

Sampling :: enum {Pixel_Art, Smooth}
Edges :: enum {Clamp, Repeat}

sampler :: proc "contextless" (gfx: Graphics, sampling: Sampling, edges: Edges, max_mip: u32 = 0) -> ^sdl.GPUSampler {
	if gfx == nil { return nil }
	filter: sdl.GPUFilter = .NEAREST
	if sampling == .Smooth { filter = .LINEAR }
	mode: sdl.GPUSamplerAddressMode = .CLAMP_TO_EDGE
	if edges == .Repeat { mode = .REPEAT }
	return sdl.CreateGPUSampler(cast(^sdl.GPUDevice)gfx, {
		min_filter = filter, mag_filter = filter, max_lod = f32(max_mip),
		address_mode_u = mode, address_mode_v = mode,
	})
}

release_sampler :: proc "contextless" (gfx: Graphics, handle: ^sdl.GPUSampler) {
	if handle != nil { sdl.ReleaseGPUSampler(cast(^sdl.GPUDevice)gfx, handle) }
}

release_texture :: proc "contextless" (gfx: Graphics, image: ^sdl.GPUTexture) {
	if image != nil { sdl.ReleaseGPUTexture(cast(^sdl.GPUDevice)gfx, image) }
}

// Borrow an idle upload stream before its first frame
texture_r8 :: proc "contextless" (gfx: Graphics, w, h: u32, pixels: []u8, scratch: ^Stream($T, $Usage), max_mip: u32 = 0) -> ^sdl.GPUTexture {
	if gfx == nil || gfx != scratch.gfx || scratch.mapped || w == 0 || h == 0 { return nil }
	if max_mip >= 32 || (max(w,h) >> max_mip) == 0 { return nil }
	if u64(w)*u64(h) != u64(len(pixels)) || len(pixels) > int(scratch.size) { return nil }
	device := cast(^sdl.GPUDevice)gfx
	dst := cast([^]u8)sdl.MapGPUTransferBuffer(device, scratch.transfer, true)
	if dst == nil { return nil }
	copy(dst[:len(pixels)], pixels)
	sdl.UnmapGPUTransferBuffer(device, scratch.transfer)

	usage: sdl.GPUTextureUsageFlags = {.SAMPLER}
	if max_mip > 0 { usage += {.COLOR_TARGET} }
	image := sdl.CreateGPUTexture(device, {
		type = .D2, format = .R8_UNORM, usage = usage,
		width = w, height = h, layer_count_or_depth = 1, num_levels = max_mip+1,
	})
	if image == nil { return nil }
	cmd := sdl.AcquireGPUCommandBuffer(device)
	if cmd != nil {
		pass := sdl.BeginGPUCopyPass(cmd)
		sdl.UploadToGPUTexture(pass, {transfer_buffer = scratch.transfer}, {texture = image, w = w, h = h, d = 1}, false)
		sdl.EndGPUCopyPass(pass)
		if max_mip > 0 { sdl.GenerateMipmapsForGPUTexture(cmd, image) }
		if sdl.SubmitGPUCommandBuffer(cmd) { return image }
	}
	sdl.ReleaseGPUTexture(device, image)
	return nil
}
