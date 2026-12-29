package fount_math

import "base:intrinsics"

// Signed raw units with 32 fractional bits
Q32 :: distinct i64

// Preserve exact products and round inexact products to the adjacent even raw value
mul_q32_sat :: proc "contextless" (a, b: Q32) -> Q32 {
	product := i128(a) * i128(b)
	bias := u32(0) - u32((u64(product) >> 32) & 1)
	value := product + i128(bias)

	high := i64(value >> 64)
	if i64(i32(high)) == high {
		return Q32(value >> 32)
	}
	return max(Q32) ~ Q32(high >> 63)
}

// Rounded product with 32 fractional bits before narrowing to i64
rounded_q32_product :: proc "contextless" (a, b: Q32) -> i128 {
	product := i128(a) * i128(b)
	bias := u32(0) - u32((u64(product) >> 32) & 1)
	return (product + i128(bias)) >> 32
}

mul_q32_wrap :: proc "contextless" (a, b: Q32) -> Q32 {
	value := #force_inline rounded_q32_product(a, b)
	return Q32(value)
}

mul_q32_trap :: proc "contextless" (a, b: Q32) -> Q32 {
	value := #force_inline rounded_q32_product(a, b)
	if i128(Q32(value)) != value {
		intrinsics.trap()
	}
	return Q32(value)
}
