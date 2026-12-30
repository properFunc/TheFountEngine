package transforms

import "core:testing"
import transforms_data "data"

@(test)
angle16_full_turn :: proc(t: ^testing.T) {
	// Hash rounded reference cosine then sine as raw 32-bit words
	hash := u64(0xcbf29ce484222325)
	for i in 0..<65536 {
		z := transforms_data.Angle16(i)
		d := direction16(z)
		if cos16(z) != d.x || sin16(z) != d.y {
			testing.expectf(t, false, "Direction mismatch at tick %d", i)
			return
		}
		hash = (hash ~ u64(u32(d.x))) * 0x100000001b3
		hash = (hash ~ u64(u32(d.y))) * 0x100000001b3
	}
	testing.expect(t, hash == 0x5cb102c9056880cd)
}
