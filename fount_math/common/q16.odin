package common

import common_data "data"
import "base:intrinsics"

// Wide products are exact, narrowed products round toward negative infinity
mul_q16_wide :: proc "contextless" (a, b: common_data.Q16) -> common_data.Q32 {
	return common_data.Q32(a) * common_data.Q32(b)
}

mul_q16_wrap :: proc "contextless" (a, b: common_data.Q16) -> common_data.Q16 {
	product := #force_inline mul_q16_wide(a, b)
	return common_data.Q16(product >> 16)
}

mul_q16_sat :: proc "contextless" (a, b: common_data.Q16) -> common_data.Q16 {
	return intrinsics.fixed_point_mul_sat(a, b, 16)
}

mul_q16_trap :: proc "contextless" (a, b: common_data.Q16) -> common_data.Q16 {
	product := #force_inline mul_q16_wide(a, b)
	value := product >> 16
	if common_data.Q32(common_data.Q16(value)) != value {
		intrinsics.trap()
	}
	return common_data.Q16(value)
}

mul_q16x4_wide :: proc "contextless" (a, b: common_data.Q16x4) -> common_data.Q32x4 {
	return common_data.Q32x4(a) * common_data.Q32x4(b)
}

@(private)
scaled_product :: proc "contextless" (a, b: common_data.Q16x4) -> common_data.Q32x4 {
	return intrinsics.simd_shr(mul_q16x4_wide(a, b), (#simd[4]u64)(16))
}

mul_q16x4_wrap :: proc "contextless" (a, b: common_data.Q16x4) -> common_data.Q16x4 {
	value := #force_inline scaled_product(a, b)
	return common_data.Q16x4(value)
}

mul_q16x4_sat :: proc "contextless" (a, b: common_data.Q16x4) -> common_data.Q16x4 {
	value := scaled_product(a, b)
	return common_data.Q16x4(intrinsics.simd_clamp(value, common_data.Q32x4(min(i32)), common_data.Q32x4(max(i32))))
}

// Any overflowing lane traps the whole operation
mul_q16x4_trap :: proc "contextless" (a, b: common_data.Q16x4) -> common_data.Q16x4 {
	value := #force_inline scaled_product(a, b)
	result := common_data.Q16x4(value)
	if common_data.Q32x4(result) != value {
		intrinsics.trap()
	}
	return result
}

// Subtract selects a negative second term without negating a minimum coefficient
// Round once after adding the offset, then apply overflow policy
dot2_add :: proc{dot2_add_q16, dot2_add_q32}

@(private)
dot2_add_q16 :: #force_inline proc "contextless" (
	coefficient_x: common_data.Q16, x: common_data.Q16,
	coefficient_y: common_data.Q16, y, offset: common_data.Q16,
	$subtract: bool,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> common_data.Q16 {
	left := i64(coefficient_x) * i64(x)
	right := i64(coefficient_y) * i64(y)
	when subtract {
		right = -right
	}

	sum, overflow := intrinsics.overflow_add(left, right)
	value := (sum >> 16) + i64(offset)

	// Only two minimum times minimum products can overflow the sum
	when policy != .wrap {
		if overflow {
			value += 1 << 48
		}
	}

	// The offset affects tie parity but leaves the fractional bits intact
	half :: i64(1) << 15
	remainder := sum & (2 * half - 1)
	when rounding == .nearest_even {
		if remainder > half || (remainder == half && value & 1 != 0) {
			value += 1
		}
	} else when rounding == .adjacent_even {
		if remainder != 0 {
			value += value & 1
		}
	}

	when policy == .sat {
		return common_data.Q16(clamp(value, i64(min(common_data.Q16)), i64(max(common_data.Q16))))
	} else when policy == .trap {
		if i64(common_data.Q16(value)) != value {
			intrinsics.trap()
		}
	}
	return common_data.Q16(value)
}

sin_q16 :: proc "contextless" (radians: common_data.Q16) -> common_data.Q16 {
	return trig_radians(radians, false)
}

cos_q16 :: proc "contextless" (radians: common_data.Q16) -> common_data.Q16 {
	return trig_radians(radians, true)
}

sincos_q16 :: proc "contextless" (radians: common_data.Q16) -> (s, c: common_data.Q16) {
	return sincos_radians(radians)
}
