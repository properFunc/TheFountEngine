#+build freestanding
package fount_api

import "base:runtime"
import sdl "vendor:sdl3"
import buffers "fount:fount_sdl/buffers/data"

foreign import lib "system:fount"

foreign lib {
	@(link_name = "fount_run_app")
	run_raw :: proc "c" (hooks: ^Hooks) -> i32 ---
	@(link_name = "fount_create_pipelines")
	create_pipelines_raw :: proc "contextless" (device: ^sdl.GPUDevice, shaders: []Shader, specs: []Pipeline, out: []Handle) -> bool ---
	@(link_name = "fount_release")
	release_raw :: proc "contextless" (device: ^sdl.GPUDevice, handles: []Handle) ---
	@(link_name = "fount_run")
	run :: proc "c" () -> i32 ---
}

foreign lib {
	@(private, link_name = "fount_create_stream")
	create_storage :: proc "contextless" (s: ^buffers.Storage, device: ^sdl.GPUDevice, size: u32, usage: sdl.GPUBufferUsageFlags) -> bool ---
	@(private, link_name = "fount_map_stream")
	map_storage :: proc "contextless" (s: ^buffers.Storage) -> rawptr ---
	@(link_name = "fount_end_uploads")
	end_uploads :: proc "contextless" (group: ^buffers.Uploads) ---
	@(private, link_name = "fount_record_bytes")
	record_bytes :: proc "contextless" (s: ^buffers.Storage, group: ^buffers.Uploads, size: u32) -> bool ---
	@(private, link_name = "fount_record_delta")
	record_delta :: proc "contextless" (s: ^buffers.Storage, group: ^buffers.Uploads, changes: []buffers.Change, stride: u32) -> bool ---
	@(link_name = "fount_upload_stream")
	upload_stream :: proc "contextless" (s: ^buffers.Storage, cmd: ^sdl.GPUCommandBuffer) -> bool ---
	@(private, link_name = "fount_upload_bytes")
	upload_bytes :: proc "contextless" (s: ^buffers.Storage, cmd: ^sdl.GPUCommandBuffer, size: u32) -> bool ---
	@(private, link_name = "fount_upload_delta")
	upload_ranges :: proc "contextless" (s: ^buffers.Storage, cmd: ^sdl.GPUCommandBuffer, changes: []buffers.Change, stride: u32) -> bool ---
	@(link_name = "fount_release_stream")
	release_stream :: proc "contextless" (s: ^buffers.Storage) ---
}

foreign lib {
	@(private, link_name = "fount_create_targets")
	create_images :: proc "contextless" (device: ^sdl.GPUDevice, width, height: u32, layout: []Target, images: []^sdl.GPUTexture) -> bool ---
	@(private, link_name = "fount_release_targets")
	release_images :: proc "contextless" (device: ^sdl.GPUDevice, images: []^sdl.GPUTexture) ---
}

// Freestanding app objects have no Odin entry point
android_main :: proc "contextless" (launch: proc "contextless" () -> i32) -> i32 {
	context = runtime.default_context()
	#force_no_inline runtime._startup_runtime()
	defer runtime._cleanup_runtime()
	return launch()
}
