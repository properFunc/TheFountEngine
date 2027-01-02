package main

import transforms_data "fount:fount_math/transforms/data"
import "core:fmt"
import "base:intrinsics"
import "core:time"
import t "fount:fount_math/transforms"

measure :: proc(
	z, delta: []transforms_data.Angle16,
	update: proc([]transforms_data.Angle16, []transforms_data.Angle16),
) -> time.Duration {
	start := time.tick_now()
	for _ in 0..<4096 {
		update(z, delta)
	}
	return time.tick_since(start)
}

main :: proc() {
	angle_count :: 16387
	a := make([]transforms_data.Angle16, angle_count)
	defer delete(a)
	b := make([]transforms_data.Angle16, angle_count)
	defer delete(b)
	delta := make([]transforms_data.Angle16, angle_count)
	defer delete(delta)
	for &d, i in delta {
		d = transforms_data.Angle16(3*i + 1)
	}

	// Alternate the first run to share warm cache effects
	for pass in 0..<6 {
		plain, lanes: time.Duration
		if pass % 2 == 0 {
			plain = measure(a, delta, t.advance_angles)
			lanes = measure(b, delta, explicit_simd)
		} else {
			lanes = measure(b, delta, explicit_simd)
			plain = measure(a, delta, t.advance_angles)
		}
		for v, i in a {
			assert(v == b[i])
		}
		fmt.println("Plain", plain, "Eight lanes", lanes)
	}
}

explicit_simd :: #force_no_inline proc(z, delta: []transforms_data.Angle16) {
	assert(len(z) == len(delta))

	Lanes :: #simd[8]transforms_data.Angle16
	i := 0
	for ; i + 8 <= len(z); i += 8 {
		dst := (^Lanes)(&z[i])
		a := intrinsics.unaligned_load(dst)
		b := intrinsics.unaligned_load((^Lanes)(&delta[i]))
		intrinsics.unaligned_store(dst, a + b)
	}

	for ; i < len(z); i += 1 {
		z[i] += delta[i]
	}
}
