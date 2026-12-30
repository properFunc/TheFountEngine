package common

import "core:testing"
import common_data "data"

@(test)
nearest_quarter_correction :: proc(t: ^testing.T) {
	// Reciprocal rounding puts these inputs across the octant boundary
	signs := [2]int{-1, 1}
	for sign in signs {
		_, q16 := reduce_radians(common_data.Q16(sign) * 42_670_167, i64)
		_, q32 := reduce_radians(common_data.Q32(sign) * 9_223_370_892_288_536_027, i128)
		testing.expect_value(t, q16, sign * 415)
		testing.expect_value(t, q32, sign * 1_367_130_381)
	}
}
