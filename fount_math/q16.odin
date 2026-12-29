package fount_math

import "base:intrinsics"

// Signed raw units with 16 fractional bits
Q16 :: distinct i32
Q16x4 :: #simd[4]Q16
Q32x4 :: #simd[4]Q32

// Wide products are exact, narrowed products round toward negative infinity
mul_q16_wide :: proc "contextless" (a, b: Q16) -> Q32 {
	return Q32(a) * Q32(b)
}

mul_q16_wrap :: proc "contextless" (a, b: Q16) -> Q16 {
	product := #force_inline mul_q16_wide(a, b)
	return Q16(product >> 16)
}

mul_q16_sat :: proc "contextless" (a, b: Q16) -> Q16 {
	return intrinsics.fixed_point_mul_sat(a, b, 16)
}

mul_q16_trap :: proc "contextless" (a, b: Q16) -> Q16 {
	product := #force_inline mul_q16_wide(a, b)
	value := product >> 16
	if Q32(Q16(value)) != value {
		intrinsics.trap()
	}
	return Q16(value)
}

mul_q16x4_wide :: proc "contextless" (a, b: Q16x4) -> Q32x4 {
	return Q32x4(a) * Q32x4(b)
}

@(private)
scaled_product :: proc "contextless" (a, b: Q16x4) -> Q32x4 {
	return intrinsics.simd_shr(mul_q16x4_wide(a, b), (#simd[4]u64)(16))
}

mul_q16x4_wrap :: proc "contextless" (a, b: Q16x4) -> Q16x4 {
	value := #force_inline scaled_product(a, b)
	return Q16x4(value)
}

mul_q16x4_sat :: proc "contextless" (a, b: Q16x4) -> Q16x4 {
	value := scaled_product(a, b)
	return Q16x4(intrinsics.simd_clamp(value, Q32x4(min(i32)), Q32x4(max(i32))))
}

// Any overflowing lane traps the whole operation
mul_q16x4_trap :: proc "contextless" (a, b: Q16x4) -> Q16x4 {
	value := #force_inline scaled_product(a, b)
	result := Q16x4(value)
	if Q32x4(result) != value {
		intrinsics.trap()
	}
	return result
}
