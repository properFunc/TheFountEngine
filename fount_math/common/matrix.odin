package common

// Apply overflow rules to each product to run matrix multiplication
matrix_mul_sat :: proc{matrix_q16_sat, matrix_q32_sat}
matrix_mul_wrap :: proc{matrix_q16_wrap, matrix_q32_wrap}
matrix_mul_trap :: proc{matrix_q16_trap, matrix_q32_trap}
