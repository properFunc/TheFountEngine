package common

import common_data "data"
import "base:intrinsics"

@(private)
matrix_q32_sat :: proc "contextless" (
	a: matrix[$Row_Count, $Inner_Count]common_data.Q32,
	b: matrix[Inner_Count, $Column_Count]common_data.Q32,
) -> (out: matrix[Row_Count, Column_Count]common_data.Q32) {
	for col in 0..<Column_Count {
		for k in 0..<Inner_Count {
			for row in 0..<Row_Count {
				product := mul_q32_sat(a[row, k], b[k, col])
				out[row, col] = intrinsics.saturating_add(out[row, col], product)
			}
		}
	}
	return
}

@(private)
matrix_q32_wrap :: proc "contextless" (
	a: matrix[$Row_Count, $Inner_Count]common_data.Q32,
	b: matrix[Inner_Count, $Column_Count]common_data.Q32,
) -> (out: matrix[Row_Count, Column_Count]common_data.Q32) {
	for col in 0..<Column_Count {
		for k in 0..<Inner_Count {
			for row in 0..<Row_Count {
				product := mul_q32_wrap(a[row, k], b[k, col])
				out[row, col] += product
			}
		}
	}
	return
}

@(private)
matrix_q32_trap :: proc "contextless" (
	a: matrix[$Row_Count, $Inner_Count]common_data.Q32,
	b: matrix[Inner_Count, $Column_Count]common_data.Q32,
) -> (out: matrix[Row_Count, Column_Count]common_data.Q32) {
	for col in 0..<Column_Count {
		for k in 0..<Inner_Count {
			for row in 0..<Row_Count {
				product := mul_q32_trap(a[row, k], b[k, col])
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
