#+build !freestanding
package fount_api

import "core:testing"
import sdl "vendor:sdl3"

@(test)
target_sizes :: proc(t: ^testing.T) {
	w, h := target_dimensions(961, 543, .Full)
	testing.expect(t, w == 961 && h == 543)
	w, h = target_dimensions(961, 543, .Half)
	testing.expect(t, w == 480 && h == 271)
	w, h = target_dimensions(961, 543, .Quarter)
	testing.expect(t, w == 240 && h == 135)
	w, h = target_dimensions(1, 3, .Quarter)
	testing.expect(t, w == 1 && h == 1)
}

check_target_resize :: proc(t: ^testing.T, device: ^sdl.GPUDevice) {
	ID :: enum u16 {Scene = 0, Depth = 1, Glow = 2}
	set := Targets(ID){gfx = Graphics(device)}
	set.layout = {
		.Scene = {.R8G8B8A8_UNORM, .Full},
		.Depth = {.D16_UNORM, .Full},
		.Glow  = {.R8G8B8A8_UNORM, .Quarter},
	}
	defer release_targets(&set)
	frame := Frame{width = 97, height = 51}
	changed, ok := resize_targets(&set, &frame)
	if !testing.expect(t, changed && ok) { return }
	original := set.images
	changed, ok = resize_targets(&set, &frame)
	testing.expect(t, !changed && ok && set.images == original)

	frame.width = 0
	changed, ok = resize_targets(&set, &frame)
	testing.expect(t, !changed && !ok && set.images == original)

	// Force failure after two allocations and retry with the previous set intact
	frame.width, frame.height = 1, 3
	set.layout[.Glow].format = .INVALID
	changed, ok = resize_targets(&set, &frame)
	testing.expect(t, !changed && !ok && set.images == original)
	testing.expect(t, set.width == 97 && set.height == 51)
	set.layout[.Glow].format = .R8G8B8A8_UNORM
	changed, ok = resize_targets(&set, &frame)
	testing.expect(t, changed && ok)
	for image, i in set.images {
		testing.expect(t, image != nil && image != original[i])
	}
	release_targets(&set)
	testing.expect(t, set.images == {} && set.width == 0 && set.height == 0)
}
