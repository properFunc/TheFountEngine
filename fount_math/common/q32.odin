package common

import common_data "data"
import "base:intrinsics"

// Preserve exact products and round inexact products to the adjacent even raw value
mul_q32_sat :: proc "contextless" (a, b: common_data.Q32) -> common_data.Q32 {
	product := i128(a) * i128(b)
	// For odd retained values the mask carries only if discarded bits are nonzero
	bias := u32(0) - u32((u64(product) >> 32) & 1)
	value := product + i128(bias)

	// After shifting by 32 the upper word must fit a signed 32-bit integer
	high := i64(value >> 64)
	if i64(i32(high)) == high {
		return common_data.Q32(value >> 32)
	}
	return max(common_data.Q32) ~ common_data.Q32(high >> 63)
}

// Rounded product with 32 fractional bits before narrowing to i64
rounded_q32_product :: proc "contextless" (a, b: common_data.Q32) -> i128 {
	product := i128(a) * i128(b)
	bias := u32(0) - u32((u64(product) >> 32) & 1)
	return (product + i128(bias)) >> 32
}

mul_q32_wrap :: proc "contextless" (a, b: common_data.Q32) -> common_data.Q32 {
	value := #force_inline rounded_q32_product(a, b)
	return common_data.Q32(value)
}

mul_q32_trap :: proc "contextless" (a, b: common_data.Q32) -> common_data.Q32 {
	value := #force_inline rounded_q32_product(a, b)
	if i128(common_data.Q32(value)) != value {
		intrinsics.trap()
	}
	return common_data.Q32(value)
}

@(private)
dot2_add_q32 :: #force_inline proc "contextless" (
	coefficient_x: $Coefficient, x: common_data.Q32,
	coefficient_y: Coefficient, y, offset: common_data.Q32,
	$subtract: bool,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> common_data.Q32 {
	#assert(Coefficient == common_data.Q16 || Coefficient == common_data.Q32)

	fraction_bits :: 16 when Coefficient == common_data.Q16 else 32

	left := i128(coefficient_x) * i128(x)
	right := i128(coefficient_y) * i128(y)
	when subtract {
		right = -right
	}

	// Mixed products leave enough headroom for an exact sum
	sum: i128
	overflow: bool
	when Coefficient == common_data.Q16 {
		sum = left + right
	} else {
		sum, overflow = intrinsics.overflow_add(left, right)
	}
	value := (sum >> fraction_bits) + i128(offset)

	// Only two minimum times minimum products can overflow the sum
	when Coefficient == common_data.Q32 && policy != .wrap {
		if overflow {
			value += 1 << 96
		}
	}

	// The offset affects tie parity but leaves the fractional bits intact
	half :: i128(1) << (fraction_bits - 1)
	remainder := sum & (2 * half - 1)
	when rounding == .nearest_even {
		if remainder > half || (remainder == half && value & 1 != 0) {
			value += 1
		}
	} else when rounding == .adjacent_even || rounding == .default_rule {
		if remainder != 0 {
			value += value & 1
		}
	}

	when policy == .sat {
		return common_data.Q32(clamp(value, i128(min(common_data.Q32)), i128(max(common_data.Q32))))
	} else when policy == .trap {
		if i128(common_data.Q32(value)) != value {
			intrinsics.trap()
		}
	}
	return common_data.Q32(value)
}

sin_q32 :: proc "contextless" (radians: common_data.Q32) -> common_data.Q32 {
	return trig_radians(radians, false)
}

cos_q32 :: proc "contextless" (radians: common_data.Q32) -> common_data.Q32 {
	return trig_radians(radians, true)
}

sincos_q32 :: proc "contextless" (radians: common_data.Q32) -> (s, c: common_data.Q32) {
	return sincos_radians(radians)
}
