package targets

import sdl "vendor:sdl3"
import data "data"

@(export, link_name = "fount_release_targets")
release :: proc "contextless" (device: ^sdl.GPUDevice, images: []^sdl.GPUTexture) {
	for &image in images {
		if image != nil {
			sdl.ReleaseGPUTexture(device, image)
			image = nil
		}
	}
}

// The caller supplies empty slots for a replacement set
@(export, link_name = "fount_create_targets")
create :: proc "contextless" (
	device: ^sdl.GPUDevice, width, height: u32,
	layout: []data.Target, images: []^sdl.GPUTexture,
) -> bool {
	if width == 0 || height == 0 || len(layout) != len(images) { return false }
	for image in images {
		if image != nil { return false }
	}
	for spec, i in layout {
		if spec.format == .INVALID || u8(spec.scale) > u8(data.Scale.Quarter) {
			release(device, images[:i])
			return false
		}
		usage := sdl.GPUTextureUsageFlags{.COLOR_TARGET, .SAMPLER}
		#partial switch spec.format {
		case .D16_UNORM, .D24_UNORM, .D32_FLOAT, .D24_UNORM_S8_UINT, .D32_FLOAT_S8_UINT:
			usage = {.DEPTH_STENCIL_TARGET}
		}
		w, h := data.dimensions(width, height, spec.scale)
		images[i] = sdl.CreateGPUTexture(device, {
			type = .D2, format = spec.format, usage = usage,
			width = w, height = h,
			layer_count_or_depth = 1, num_levels = 1,
		})
		if images[i] == nil {
			sdl.Log("Target %d failed: %s", i32(i), sdl.GetError())
			release(device, images[:i])
			return false
		}
	}
	return true
}
