package fount_api

import "core:slice"
import sdl "vendor:sdl3"
import buffers "fount:fount_sdl/buffers/data"

Uploads :: buffers.Uploads

// Close the group before any draw or other pass on this frame
begin_uploads :: proc "contextless" (frame: ^Frame) -> Uploads {
	return {cmd = frame.cmd}
}

// A failed writer must leave its stream available for the next mapping
discard_mapping :: proc "contextless" (s: ^buffers.Storage) {
	sdl.UnmapGPUTransferBuffer(cast(^sdl.GPUDevice)s.gfx, s.transfer)
	s.mapped = false
}

// Borrow whole records from a mapped word stream until upload
stream_records :: proc "contextless" (words: []u32, $T: typeid) -> []T {
	#assert(size_of(T) > 0 && size_of(T) % size_of(u32) == 0)
	#assert(align_of(T) <= align_of(u32))
	return slice.reinterpret([]T, words)
}

// Word offset immediately after the filled records
words_used :: proc "contextless" (records: []$T) -> int {
	#assert(size_of(T) > 0 && size_of(T) % size_of(u32) == 0)
	return len(records) * (size_of(T) / size_of(u32))
}

write_count :: proc{write_one, write_two, write_three, write_four}

@(private)
finish_count :: proc "contextless" (
	group: ^$Target, s: ^buffers.Storage, count, capacity: int, stride: u32,
) -> (int, bool) {
	#assert(Target == Frame || Target == Uploads)
	if uint(count) > uint(capacity) {
		discard_mapping(s)
		return 0, false
	}
	size := u32(count)*stride
	ok: bool
	when Target == Frame {
		ok = upload_bytes(s, group.cmd, size)
	} else {
		ok = record_bytes(s, group, size)
	}
	if !ok {
		discard_mapping(s)
		return 0, false
	}
	return count, true
}

@(private)
write_one :: proc "contextless" (
	group: ^$Target, s: ^Stream([$N]$T, $Usage),
	$pack: proc "contextless" (src: $Source, dst: ^[N]T) -> int,
	src: Source,
) -> (count: int, ok: bool) {
	if group.cmd == nil { return 0, false }
	dst := map_stream(s)
	if dst == nil { return 0, false }
	return finish_count(group, &s.storage, pack(src, dst), N, size_of(T))
}

@(private)
write_two :: proc "contextless" (
	group: ^$Target, s: ^Stream([$N]$T, $Usage),
	$pack: proc "contextless" (a: $A, b: $B, dst: ^[N]T) -> int,
	a: A, b: B,
) -> (count: int, ok: bool) {
	if group.cmd == nil { return 0, false }
	dst := map_stream(s)
	if dst == nil { return 0, false }
	return finish_count(group, &s.storage, pack(a, b, dst), N, size_of(T))
}

@(private)
write_three :: proc "contextless" (
	group: ^$Target, s: ^Stream([$N]$T, $Usage),
	$pack: proc "contextless" (a: $A, b: $B, c: $C, dst: ^[N]T) -> int,
	a: A, b: B, c: C,
) -> (count: int, ok: bool) {
	if group.cmd == nil { return 0, false }
	dst := map_stream(s)
	if dst == nil { return 0, false }
	return finish_count(group, &s.storage, pack(a, b, c, dst), N, size_of(T))
}

@(private)
write_four :: proc "contextless" (
	group: ^$Target, s: ^Stream([$N]$T, $Usage),
	$pack: proc "contextless" (a: $A, b: $B, c: $C, d: $D, dst: ^[N]T) -> int,
	a: A, b: B, c: C, d: D,
) -> (count: int, ok: bool) {
	if group.cmd == nil { return 0, false }
	dst := map_stream(s)
	if dst == nil { return 0, false }
	return finish_count(group, &s.storage, pack(a, b, c, d, dst), N, size_of(T))
}

write_stream :: proc "contextless" (
	group: ^Uploads, s: ^Stream($T, $Usage),
	$fill: proc "contextless" (src: $Source, dst: ^T), src: Source,
) -> bool {
	if group.cmd == nil { return false }
	dst := map_stream(s)
	if dst == nil { return false }
	fill(src, dst)
	return record_bytes(&s.storage, group, s.size)
}

write_delta :: proc "contextless" (
	group: ^Uploads, s: ^Stream([$N]$T, $Usage),
	$patch: proc "contextless" (src: $Source, dst: ^[N]T) -> []Change, src: Source,
) -> bool {
	if group.cmd == nil || !s.initialized { return false }
	dst := map_stream(s)
	if dst == nil { return false }
	changes := patch(src, dst)
	if record_delta(&s.storage, group, changes, size_of(T)) { return true }
	discard_mapping(&s.storage)
	return false
}
