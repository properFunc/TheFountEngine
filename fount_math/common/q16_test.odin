package common

import common_data "data"
import "core:testing"
import "core:simd"

@(test)
q16_products :: proc(t: ^testing.T) {
	one :: 1 << 16
	a := common_data.Q16x4{3, -1, min(common_data.Q16), max(common_data.Q16)}
	b := common_data.Q16x4{one/2, one/2, one, one}
	expected := common_data.Q16x4{1, -1, min(common_data.Q16), max(common_data.Q16)}
	testing.expect(t, mul_q16x4_wide(a, b) == common_data.Q32x4{98304, -32768, -(1<<47), (1<<47)-65536})
	testing.expect(t, mul_q16x4_wrap(a, b) == expected)
	testing.expect(t, mul_q16x4_sat(a, b) == expected)
	testing.expect(t, mul_q16x4_trap(a, b) == expected)
	#unroll for i in 0..<4 {
		product := common_data.Q32(i64(simd.extract(a, i)) * i64(simd.extract(b, i)))
		testing.expect_value(t, mul_q16_wide(simd.extract(a, i), simd.extract(b, i)), product)
		testing.expect_value(t, mul_q16_wrap(simd.extract(a, i), simd.extract(b, i)), simd.extract(expected, i))
		testing.expect_value(t, mul_q16_sat(simd.extract(a, i), simd.extract(b, i)), simd.extract(expected, i))
		testing.expect_value(t, mul_q16_trap(simd.extract(a, i), simd.extract(b, i)), simd.extract(expected, i))
	}
}

@(test)
q16_overflow :: proc(t: ^testing.T) {
	one :: 1 << 16
	a := common_data.Q16x4{min(common_data.Q16), min(common_data.Q16), min(common_data.Q16), -3}
	b := common_data.Q16x4{-one, 2*one, min(common_data.Q16), one/2}
	wrap := common_data.Q16x4{min(common_data.Q16), 0, 0, -2}
	sat := common_data.Q16x4{max(common_data.Q16), min(common_data.Q16), max(common_data.Q16), -2}
	testing.expect(t, mul_q16x4_wrap(a, b) == wrap)
	testing.expect(t, mul_q16x4_sat(a, b) == sat)
	#unroll for i in 0..<4 {
		testing.expect_value(t, mul_q16_wrap(simd.extract(a, i), simd.extract(b, i)), simd.extract(wrap, i))
		testing.expect_value(t, mul_q16_sat(simd.extract(a, i), simd.extract(b, i)), simd.extract(sat, i))
	}
}

@(test)
dot2_add_cancellation :: proc(t: ^testing.T) {
	x := min(common_data.Q16)
	testing.expect(t, dot2_add(x, x, x, x, common_data.Q16(7), true, .sat, .floor) == 7)
}

@(test)
radians_q16 :: proc(t: ^testing.T) {
	cases := []struct{angle, s, c: common_data.Q16}{
		{-2147483648, -60808, 24441},
		{2147483647, 60808, 24442},
		{-1, -1, 65536},
		{0, 0, 65536},
		{1, 1, 65536},
		{65536, 55147, 35409},
		{51472, 46341, 46341},
		{102944, 65536, 0},
		{154416, 46341, -46341},
		{205887, 0, -65536},
		{257359, -46341, -46341},
		{308831, -65536, 0},
		{360303, -46341, 46341},
		{411775, 0, 65536},
	}
	for v in cases {
		s, c := sincos_q16(v.angle)
		testing.expect(t, s == sin_q16(v.angle) && c == cos_q16(v.angle))
		testing.expectf(t, s == v.s && c == v.c, "Raw angle %d gave %d, %d", v.angle, s, c)
	}
}
