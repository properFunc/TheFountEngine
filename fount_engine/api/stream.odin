package fount_api

import sdl "vendor:sdl3"
import buffers "fount:fount_sdl/buffers/data"

// Payload describes the entire upload, including the element count
Stream :: struct($Payload: typeid, $Usage: sdl.GPUBufferUsageFlags) {
	using storage: buffers.Storage,
}

create_stream :: proc "contextless" (s: ^Stream($T, $Usage), gfx: Graphics) -> bool {
	#assert(size_of(T) > 0 && size_of(T) <= 0xffff_ffff)
	#assert(Usage != {})
	#assert(!(.VERTEX in Usage && .INDEX in Usage))
	return create_storage(&s.storage, cast(^sdl.GPUDevice)gfx, size_of(T), Usage)
}

// Write only the elements being uploaded before the upload invalidates this pointer
map_stream :: proc "contextless" (s: ^Stream($T, $Usage)) -> ^T {
	return cast(^T)map_storage(&s.storage)
}

// Only the leading count elements are valid after this replacement
upload_count :: proc "contextless" (s: ^Stream([$N]$T, $Usage), cmd: ^sdl.GPUCommandBuffer, count: int) -> bool {
	if uint(count) > uint(N) { return false }
	return upload_bytes(&s.storage, cmd, u32(count*size_of(T)))
}

Change :: buffers.Change

// Write changed elements at their original indices and submit ranges in ascending order
upload_delta :: proc "contextless" (s: ^Stream([$N]$T, $Usage), cmd: ^sdl.GPUCommandBuffer, changes: []Change) -> bool {
	return upload_ranges(&s.storage, cmd, changes, size_of(T))
}
