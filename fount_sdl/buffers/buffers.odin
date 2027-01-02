package buffers

import gpu "fount:fount_sdl/device/data"
import sdl "vendor:sdl3"
import data "data"

@(export, link_name = "fount_create_stream")
create :: proc "contextless" (s: ^data.Storage, device: ^sdl.GPUDevice, size: u32, usage: sdl.GPUBufferUsageFlags) -> bool {
	if s.buffer != nil { return false }
	buffer := sdl.CreateGPUBuffer(device, {usage = usage, size = size})
	if buffer == nil { return false }

	transfer := sdl.CreateGPUTransferBuffer(device, {usage = .UPLOAD, size = size})
	if transfer == nil {
		sdl.ReleaseGPUBuffer(device, buffer)
		return false
	}

	s^ = {gfx = gpu.Graphics(device), buffer = buffer, transfer = transfer, size = size, usage = usage}
	return true
}

@(export, link_name = "fount_map_stream")
map_write :: proc "contextless" (s: ^data.Storage) -> rawptr {
	if s.mapped || s.transfer == nil { return nil }
	ptr := sdl.MapGPUTransferBuffer(cast(^sdl.GPUDevice)s.gfx, s.transfer, true)
	s.mapped = ptr != nil
	return ptr
}

@(export, link_name = "fount_upload_stream")
upload :: proc "contextless" (s: ^data.Storage, cmd: ^sdl.GPUCommandBuffer) -> bool {
	return upload_bytes(s, cmd, s.size)
}

@(export, link_name = "fount_upload_bytes")
upload_bytes :: proc "contextless" (s: ^data.Storage, cmd: ^sdl.GPUCommandBuffer, size: u32) -> bool {
	group := data.Uploads{cmd = cmd}
	defer end_uploads(&group)
	return record_bytes(s, &group, size)
}

@(export, link_name = "fount_upload_delta")
upload_delta :: proc "contextless" (s: ^data.Storage, cmd: ^sdl.GPUCommandBuffer, changes: []data.Change, stride: u32) -> bool {
	group := data.Uploads{cmd = cmd}
	defer end_uploads(&group)
	return record_delta(s, &group, changes, stride)
}

@(export, link_name = "fount_end_uploads")
end_uploads :: proc "contextless" (group: ^data.Uploads) {
	if group.pass != nil { sdl.EndGPUCopyPass(group.pass) }
	group^ = {}
}

copy_pass :: proc "contextless" (group: ^data.Uploads) -> ^sdl.GPUCopyPass {
	if group.pass == nil { group.pass = sdl.BeginGPUCopyPass(group.cmd) }
	return group.pass
}

@(export, link_name = "fount_record_bytes")
record_bytes :: proc "contextless" (s: ^data.Storage, group: ^data.Uploads, size: u32) -> bool {
	if !s.mapped || size > s.size { return false }
	sdl.UnmapGPUTransferBuffer(cast(^sdl.GPUDevice)s.gfx, s.transfer)
	s.mapped = false
	s.initialized = size == s.size
	if size == 0 { return true }

	copy := copy_pass(group)
	sdl.UploadToGPUBuffer(copy, {transfer_buffer = s.transfer}, {buffer = s.buffer, size = size}, true)
	return true
}

@(export, link_name = "fount_release_stream")
release :: proc "contextless" (s: ^data.Storage) {
	if s.buffer == nil { return }
	device := cast(^sdl.GPUDevice)s.gfx
	if s.mapped { sdl.UnmapGPUTransferBuffer(device, s.transfer) }
	sdl.ReleaseGPUTransferBuffer(device, s.transfer)
	sdl.ReleaseGPUBuffer(device, s.buffer)
	if s.spare != nil { sdl.ReleaseGPUBuffer(device, s.spare) }
	s^ = {}
}

// Cycle only the first write so all regions land in the same backing store
@(export, link_name = "fount_record_delta")
record_delta :: proc "contextless" (
	s: ^data.Storage, group: ^data.Uploads,
	changes: []data.Change, stride: u32,
) -> bool {
	if !s.mapped || !s.initialized || stride == 0 { return false }
	count := int(s.size / stride)
	last := 0
	for change in changes {
		if change.first < last || change.end <= change.first || change.end > count { return false }
		last = change.end
	}

	if len(changes) == 1 && changes[0].first == 0 && last == count {
		return record_bytes(s, group, s.size)
	}
	device := cast(^sdl.GPUDevice)s.gfx
	if len(changes) > 0 && s.spare == nil {
		s.spare = sdl.CreateGPUBuffer(device, {usage = s.usage, size = s.size})
		if s.spare == nil { return false }
	}

	sdl.UnmapGPUTransferBuffer(device, s.transfer)
	s.mapped = false
	if len(changes) == 0 { return true }

	copy := copy_pass(group)
	cursor: u32
	for change in changes {
		start := u32(change.first)*stride
		end := u32(change.end)*stride
		if start > cursor {
			sdl.CopyGPUBufferToBuffer(copy, {s.buffer, cursor}, {s.spare, cursor}, start-cursor, cursor == 0)
		}
		sdl.UploadToGPUBuffer(copy, {s.transfer, start}, {s.spare, start, end-start}, start == 0)
		cursor = end
	}
	if cursor < s.size {
		sdl.CopyGPUBufferToBuffer(copy, {s.buffer, cursor}, {s.spare, cursor}, s.size-cursor, false)
	}
	s.buffer, s.spare = s.spare, s.buffer
	return true
}
