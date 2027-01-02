package memory

import "core:mem"
import sdl "vendor:sdl3"

allocator :: proc() -> mem.Allocator {
	return {procedure=allocate}
}

@(private)
allocate :: proc(
	data: rawptr, mode: mem.Allocator_Mode, size, alignment: int,
	old: rawptr, old_size: int, loc := #caller_location,
) -> ([]byte, mem.Allocator_Error) {
	switch mode {
	case .Alloc, .Alloc_Non_Zeroed:
		if size == 0 { return nil, nil }
		ptr := sdl.aligned_alloc(uint(alignment), uint(size))
		if ptr == nil { return nil, .Out_Of_Memory }
		bytes := mem.byte_slice(ptr, size)
		if mode == .Alloc { mem.zero_slice(bytes) }
		return bytes, nil
	case .Free:
		sdl.aligned_free(old)
		return nil, nil
	case .Resize:
		return mem.default_resize_bytes_align(mem.byte_slice(old, old_size), size, alignment, allocator(), loc)
	case .Resize_Non_Zeroed:
		return mem.default_resize_bytes_align_non_zeroed(mem.byte_slice(old, old_size), size, alignment, allocator(), loc)
	case .Query_Features:
		if old != nil {
			(^mem.Allocator_Mode_Set)(old)^ = {.Alloc, .Alloc_Non_Zeroed, .Free, .Resize, .Resize_Non_Zeroed, .Query_Features}
		}
		return nil, nil
	case .Free_All, .Query_Info:
		return nil, .Mode_Not_Implemented
	}
	return nil, .Mode_Not_Implemented
}
