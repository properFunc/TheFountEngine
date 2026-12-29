package fount_math

import "core:testing"

@(test)
rounding :: proc(t: ^testing.T) {
	one :: 1 << 32
	cases := []struct{a, b, expected: Q32}{
		{1, one, 1},
		{-1, one, -1},
		{1, one + one/4, 2},
		{-1, one + one/4, -2},
		{1, 3*one/4, 0},
		{1, one/2, 0},
		{3, one/2, 2},
		{-1, one/2, 0},
		{-3, one/2, -2},
		{-1, 3*one/4, 0},
		{min(Q32), one, min(Q32)},
		{max(Q32), one, max(Q32)},
	}
	for c in cases {
		testing.expect_value(t, mul_q32_wrap(c.a, c.b), c.expected)
		testing.expect_value(t, mul_q32_sat(c.a, c.b), c.expected)
		testing.expect_value(t, mul_q32_trap(c.a, c.b), c.expected)
	}
}

@(test)
overflow :: proc(t: ^testing.T) {
	one :: 1 << 32
	testing.expect_value(t, mul_q32_sat(min(Q32), -one), max(Q32))
	testing.expect_value(t, mul_q32_wrap(min(Q32), -one), min(Q32))
	testing.expect_value(t, mul_q32_sat(min(Q32), 2*one), min(Q32))
	testing.expect_value(t, mul_q32_wrap(min(Q32), 2*one), Q32(0))
}
