package transforms

import "fount:fount_math/common"
import common_data "fount:fount_math/common/data"
import transforms_data "data"

direction16 :: proc "contextless" (z: transforms_data.Angle16) -> transforms_data.Vec2(common_data.Q16) {
	s, c := sincos16(z)
	return {c, s}
}

// Identical or disjoint slices
advance_angles :: proc(z, delta: []transforms_data.Angle16) {
	assert(len(z) == len(delta))

	for i in 0..<len(z) {
		z[i] += delta[i]
	}
}

// Reflect into the first octant, swapping sine for cosine above 45 degrees
sin16 :: proc "contextless" (z: transforms_data.Angle16) -> common_data.Q16 {
	quarter :: i64(transforms_data.Quarter_Turn)
	phase := i64(z) & (2*quarter - 1)
	phase = min(phase, 2*quarter - phase)
	ticks := min(phase, quarter - phase)

	x := (ticks * transforms_data.Radians_Per_Tick_Q55 + (1 << 23)) >> 24
	value := common_data.Q16(common.trig_octant(x, phase > quarter/2))
	return -value if i64(z) >= 2*quarter else value
}

cos16 :: proc "contextless" (z: transforms_data.Angle16) -> common_data.Q16 {
	return sin16(z + transforms_data.Quarter_Turn)
}

@(private)
quarter_ticks :: int(transforms_data.Quarter_Turn)

sincos16 :: proc "contextless" (z: transforms_data.Angle16) -> (s, c: common_data.Q16) {
	// Fold into the first octant and select the nearest table midpoint
	phase := int(z) & (quarter_ticks-1)
	ticks := min(phase, quarter_ticks-phase)
	index := min(ticks >> 5, len(transforms_data.Directions)-1)
	pair := transforms_data.Directions[index]
	base_sin, base_cos := i64(pair.s), i64(pair.c)

	// Rotate by at most 16 ticks using Q32 radians and half their square
	delta := i64(ticks - (32*index + 16))
	x := (delta * transforms_data.Radians_Per_Tick_Q55 + (1 << 22)) >> 23
	y := (x*x + (1 << 32)) >> 33
	s = common_data.Q16((base_sin + ((base_cos*x - base_sin*y) >> 32) + 32768) >> 16)
	c = common_data.Q16((base_cos + ((-base_sin*x - base_cos*y) >> 32) + 32768) >> 16)

	// Undo the octant reflection before rotating back into the original quadrant
	if phase > quarter_ticks/2 {
		s, c = c, s
	}
	if z & transforms_data.Quarter_Turn != 0 {
		s, c = c, -s
	}
	if z & (2 * transforms_data.Quarter_Turn) != 0 {
		s, c = -s, -c
	}
	return
}
