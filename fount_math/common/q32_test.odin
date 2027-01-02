package common

import common_data "data"
import "core:testing"

@(test)
rounding :: proc(t: ^testing.T) {
	one :: 1 << 32
	cases := []struct{a, b, expected: common_data.Q32}{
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
		{min(common_data.Q32), one, min(common_data.Q32)},
		{max(common_data.Q32), one, max(common_data.Q32)},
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
	testing.expect_value(t, mul_q32_sat(min(common_data.Q32), -one), max(common_data.Q32))
	testing.expect_value(t, mul_q32_wrap(min(common_data.Q32), -one), min(common_data.Q32))
	testing.expect_value(t, mul_q32_sat(min(common_data.Q32), 2*one), min(common_data.Q32))
	testing.expect_value(t, mul_q32_wrap(min(common_data.Q32), 2*one), common_data.Q32(0))
}

@(test)
dot2_add_mixed_tie :: proc(t: ^testing.T) {
	half := common_data.Q16(1 << 15)
	result := dot2_add(half, common_data.Q32(1), half, common_data.Q32(0), common_data.Q32(1), false, .trap, .nearest_even)
	testing.expect(t, result == 2)
}

@(test)
radians_q32 :: proc(t: ^testing.T) {
	cases := []struct{angle, s, c: common_data.Q32}{
		{-9223372036854775808, 4171745439, 1021412778},
		{9223372036854775807, -4171745440, 1021412777},
		{-1, -1, 4294967296},
		{0, 0, 4294967296},
		{1, 1, 4294967296},
		{4294967296, 3614090360, 2320580734},
		{3373259426, 3037000500, 3037000500},
		{6746518852, 4294967296, 0},
		{10119778278, 3037000500, -3037000500},
		{13493037705, 0, -4294967296},
		{16866297131, -3037000500, -3037000500},
		{20239556557, -4294967296, 0},
		{23612815983, -3037000500, 3037000500},
		{26986075409, 0, 4294967296},
	}
	for v in cases {
		s, c := sincos_q32(v.angle)
		testing.expect(t, s == sin_q32(v.angle) && c == cos_q32(v.angle))
		testing.expectf(t, s == v.s && c == v.c, "Raw angle %d gave %d, %d", v.angle, s, c)
	}
}
