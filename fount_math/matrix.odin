package fount_math

import "base:intrinsics"

// Each dot product applies the policy to every multiply and add in increasing k order
matrix_mul_sat :: proc "contextless" (a: matrix[$R, $K]$T, b: matrix[K, $C]T) -> matrix[R, C]T where T == Q16 || T == Q32 {
	return matrix_product(a, b, .sat)
}

matrix_mul_wrap :: proc "contextless" (a: matrix[$R, $K]$T, b: matrix[K, $C]T) -> matrix[R, C]T where T == Q16 || T == Q32 {
	return #force_inline matrix_product(a, b, .wrap)
}

matrix_mul_trap :: proc "contextless" (a: matrix[$R, $K]$T, b: matrix[K, $C]T) -> matrix[R, C]T where T == Q16 || T == Q32 {
	return #force_inline matrix_product(a, b, .trap)
}

@(private)
Overflow :: enum {sat, wrap, trap}

@(private)
matrix_product :: proc "contextless" (a: matrix[$R, $K]$T, b: matrix[K, $C]T, $policy: Overflow) -> (out: matrix[R, C]T) {
	when R == 4 && T == Q16 && policy != .trap {
		return four_rows(a, b, policy)
	}
	for col in 0..<C {
		for k in 0..<K {
			for row in 0..<R {
				x, y := a[row, k], b[k, col]
				when policy == .sat {
					out[row, col] = intrinsics.saturating_add(out[row, col], multiply_sat(x, y))
				} else when policy == .wrap {
					out[row, col] += multiply_wrap(x, y)
				} else {
					sum, overflow := intrinsics.overflow_add(out[row, col], multiply_trap(x, y))
					if overflow {
						intrinsics.trap()
					}
					out[row, col] = sum
				}
			}
		}
	}
	return
}

@(private)
multiply_sat :: proc{mul_q16_sat, mul_q32_sat}
@(private)
multiply_wrap :: proc{mul_q16_wrap, mul_q32_wrap}
@(private)
multiply_trap :: proc{mul_q16_trap, mul_q32_trap}

@(private)
four_rows :: proc "contextless" (a: matrix[4, $K]Q16, b: matrix[K, $C]Q16, $policy: Overflow) -> (out: matrix[4, C]Q16) {
	for col in 0..<C {
		sum: Q16x4
		for k in 0..<K {
			x := Q16x4{a[0, k], a[1, k], a[2, k], a[3, k]}
			y := Q16x4(b[k, col])
			when policy == .sat {
				sum = intrinsics.simd_saturating_add(sum, mul_q16x4_sat(x, y))
			} else {
				sum += mul_q16x4_wrap(x, y)
			}
		}
		#unroll for row in 0..<4 {
			out[row, col] = intrinsics.simd_extract(sum, row)
		}
	}
	return
}
