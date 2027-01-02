package common

import common_data "data"
import "base:intrinsics"

@(private)
matrix_q16_sat :: proc "contextless" (
	a: matrix[$Row_Count, $Inner_Count]common_data.Q16,
	b: matrix[Inner_Count, $Column_Count]common_data.Q16,
) -> (out: matrix[Row_Count, Column_Count]common_data.Q16) {
	when Row_Count == 4 {
		return four_rows(a, b, .sat)
	}

	for col in 0..<Column_Count {
		for k in 0..<Inner_Count {
			for row in 0..<Row_Count {
				product := mul_q16_sat(a[row, k], b[k, col])
				out[row, col] = intrinsics.saturating_add(out[row, col], product)
			}
		}
	}
	return
}

@(private)
matrix_q16_wrap :: proc "contextless" (
	a: matrix[$Row_Count, $Inner_Count]common_data.Q16,
	b: matrix[Inner_Count, $Column_Count]common_data.Q16,
) -> (out: matrix[Row_Count, Column_Count]common_data.Q16) {
	when Row_Count == 4 {
		return four_rows(a, b, .wrap)
	}

	for col in 0..<Column_Count {
		for k in 0..<Inner_Count {
			for row in 0..<Row_Count {
				product := mul_q16_wrap(a[row, k], b[k, col])
				out[row, col] += product
			}
		}
	}
	return
}

@(private)
matrix_q16_trap :: proc "contextless" (
	a: matrix[$Row_Count, $Inner_Count]common_data.Q16,
	b: matrix[Inner_Count, $Column_Count]common_data.Q16,
) -> (out: matrix[Row_Count, Column_Count]common_data.Q16) {
	for col in 0..<Column_Count {
		for k in 0..<Inner_Count {
			for row in 0..<Row_Count {
				product := mul_q16_trap(a[row, k], b[k, col])
				sum, overflow := intrinsics.overflow_add(out[row, col], product)
				if overflow {
					intrinsics.trap()
				}
				out[row, col] = sum
			}
		}
	}
	return
}

@(private)
four_rows :: proc "contextless" (
	a: matrix[4, $Inner_Count]common_data.Q16,
	b: matrix[Inner_Count, $Column_Count]common_data.Q16,
	$policy: common_data.Overflow,
) -> (out: matrix[4, Column_Count]common_data.Q16) {
	#assert(policy == .sat || policy == .wrap)

	// Each lane accumulates one row of the output column
	for col in 0..<Column_Count {
		sum: common_data.Q16x4
		for k in 0..<Inner_Count {
			x := common_data.Q16x4{a[0, k], a[1, k], a[2, k], a[3, k]}
			y := common_data.Q16x4(b[k, col])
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
