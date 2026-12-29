package fount_math

import "core:testing"
import "core:simd"

@(test)
q16_products :: proc(t: ^testing.T) {
	one :: 1 << 16
	a := Q16x4{3, -1, min(Q16), max(Q16)}
	b := Q16x4{one/2, one/2, one, one}
	expected := Q16x4{1, -1, min(Q16), max(Q16)}
	testing.expect(t, mul_q16x4_wide(a, b) == Q32x4{98304, -32768, -(1<<47), (1<<47)-65536})
	testing.expect(t, mul_q16x4_wrap(a, b) == expected)
	testing.expect(t, mul_q16x4_sat(a, b) == expected)
	testing.expect(t, mul_q16x4_trap(a, b) == expected)
	#unroll for i in 0..<4 {
		product := Q32(i64(simd.extract(a, i)) * i64(simd.extract(b, i)))
		testing.expect_value(t, mul_q16_wide(simd.extract(a, i), simd.extract(b, i)), product)
		testing.expect_value(t, mul_q16_wrap(simd.extract(a, i), simd.extract(b, i)), simd.extract(expected, i))
		testing.expect_value(t, mul_q16_sat(simd.extract(a, i), simd.extract(b, i)), simd.extract(expected, i))
		testing.expect_value(t, mul_q16_trap(simd.extract(a, i), simd.extract(b, i)), simd.extract(expected, i))
	}
}

@(test)
q16_overflow :: proc(t: ^testing.T) {
	one :: 1 << 16
	a := Q16x4{min(Q16), min(Q16), min(Q16), -3}
	b := Q16x4{-one, 2*one, min(Q16), one/2}
	wrap := Q16x4{min(Q16), 0, 0, -2}
	sat := Q16x4{max(Q16), min(Q16), max(Q16), -2}
	testing.expect(t, mul_q16x4_wrap(a, b) == wrap)
	testing.expect(t, mul_q16x4_sat(a, b) == sat)
	#unroll for i in 0..<4 {
		testing.expect_value(t, mul_q16_wrap(simd.extract(a, i), simd.extract(b, i)), simd.extract(wrap, i))
		testing.expect_value(t, mul_q16_sat(simd.extract(a, i), simd.extract(b, i)), simd.extract(sat, i))
	}
}
