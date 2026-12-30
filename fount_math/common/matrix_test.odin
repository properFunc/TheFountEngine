package common

import common_data "data"
import "core:testing"

@(test)
matrix_shape_and_scale :: proc(t: ^testing.T) {
	one :: 1 << 32
	a := matrix[2,3]common_data.Q32{one, 0, -one, 0, one, one}
	b := matrix[3,2]common_data.Q32{1, 2, 3, 4, 5, 6}
	expected := matrix[2,2]common_data.Q32{-4, -4, 8, 10}
	testing.expect(t, matrix_mul_sat(a, b) == expected)
	testing.expect(t, matrix_mul_wrap(a, b) == expected)
	testing.expect(t, matrix_mul_trap(a, b) == expected)
}

@(test)
matrix_product_rounding :: proc(t: ^testing.T) {
	a := matrix[2,2]common_data.Q32{1, 1, -1, -1}
	b := matrix[2,2]common_data.Q32{3<<30, 5<<30, 3<<30, 5<<30}
	testing.expect(t, matrix_mul_sat(a, b) == matrix[2,2]common_data.Q32{0, 4, 0, -4})

	x := matrix[2,2]common_data.Q16{1, 1, -1, -1}
	y := matrix[2,2]common_data.Q16{32768, 0, 32768, 0}
	testing.expect(t, matrix_mul_trap(x, y) == matrix[2,2]common_data.Q16{0, 0, -2, 0})
}

@(test)
matrix_four_rows :: proc(t: ^testing.T) {
	one :: 1 << 16
	hi :: max(common_data.Q16)
	lo :: min(common_data.Q16)
	a := matrix[4,2]common_data.Q16{hi, 1, lo, -1, 3, 2, -3, 4}
	b := matrix[2,2]common_data.Q16{one, -one, one, 0}
	sat := matrix[4,2]common_data.Q16{hi, -hi, lo, hi, 5, -3, 1, 3}
	wrap := matrix[4,2]common_data.Q16{lo, -hi, hi, lo, 5, -3, 1, 3}
	testing.expect(t, matrix_mul_sat(a, b) == sat)
	testing.expect(t, matrix_mul_wrap(a, b) == wrap)
}

@(test)
matrix_overflow_before_cancellation :: proc(t: ^testing.T) {
	one :: 1 << 32
	hi :: max(common_data.Q32)
	a := matrix[2,3]common_data.Q32{hi, 1, -1, 0, 0, 0}
	b := matrix[3,2]common_data.Q32{one, 0, one, 0, one, 0}
	testing.expect(t, matrix_mul_sat(a, b) == matrix[2,2]common_data.Q32{hi-1, 0, 0, 0})
	testing.expect(t, matrix_mul_wrap(a, b) == matrix[2,2]common_data.Q32{hi, 0, 0, 0})
}
