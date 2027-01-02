package common

// Saturate each product and running sum before later terms can cancel
matrix_mul_sat :: proc{matrix_q16_sat, matrix_q32_sat}
// Wrap each product and running sum at the input width
matrix_mul_wrap :: proc{matrix_q16_wrap, matrix_q32_wrap}
// Trap on the first overflowing product or running sum
matrix_mul_trap :: proc{matrix_q16_trap, matrix_q32_trap}
