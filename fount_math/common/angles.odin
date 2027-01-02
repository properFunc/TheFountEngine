package common

import common_data "data"

@(private)
mul_trig :: #force_inline proc "contextless" (a, b: $Wide) -> Wide {
	// First octant Q62 factors fit in i64 before widening the product
	when Wide == i128 {
		return (i128(i64(a))*i128(i64(b)) + (1 << 61)) >> 62
	} else {
		return (a*b + (1 << 30)) >> 31
	}
}

@(private)
cos_poly :: #force_inline proc "contextless" (t: $Wide) -> Wide {
	bits :: 31 when Wide == i64 else 62
	shift :: 15 when Wide == i64 else 30
	one :: Wide(1 << bits)

	// Evaluate the alternating factorial series in squared radians
	p := (one + 20922789888000/2) / 20922789888000
	p = (one + 87178291200/2) / 87178291200 - mul_trig(t, p)
	p = (one + 479001600/2) / 479001600 - mul_trig(t, p)
	p = (one + 3628800/2) / 3628800 - mul_trig(t, p)
	p = (one + 40320/2) / 40320 - mul_trig(t, p)
	p = (one + 720/2) / 720 - mul_trig(t, p)
	p = (one + 24/2) / 24 - mul_trig(t, p)
	p = (one + 2/2) / 2 - mul_trig(t, p)
	value := one - mul_trig(t, p)
	return (value + (1 << (shift-1))) >> shift
}

@(private)
sin_poly :: #force_inline proc "contextless" (x, t: $Wide) -> Wide {
	bits :: 31 when Wide == i64 else 62
	shift :: 15 when Wide == i64 else 30
	one :: Wide(1 << bits)

	// Evaluate the alternating factorial series in squared radians
	p := (one + 1307674368000/2) / 1307674368000
	p = (one + 6227020800/2) / 6227020800 - mul_trig(t, p)
	p = (one + 39916800/2) / 39916800 - mul_trig(t, p)
	p = (one + 362880/2) / 362880 - mul_trig(t, p)
	p = (one + 5040/2) / 5040 - mul_trig(t, p)
	p = (one + 120/2) / 120 - mul_trig(t, p)
	p = (one + 6/2) / 6 - mul_trig(t, p)
	value := mul_trig(x, one - mul_trig(t, p))
	return (value + (1 << (shift-1))) >> shift
}

// First octant radians in Q31 or Q62, returning raw Q16 or Q32
trig_octant :: proc "contextless" (x: $Wide, cosine: bool) -> Wide {
	#assert(Wide == i64 || Wide == i128)

	t := mul_trig(x, x)
	if cosine {
		return cos_poly(t)
	}
	return sin_poly(x, t)
}

// Both outputs share the same squared angle and fixed-point scale
sincos_octant :: proc "contextless" (x: $Wide) -> (s, c: Wide) {
	#assert(Wide == i64 || Wide == i128)

	t := mul_trig(x, x)
	return sin_poly(x, t), cos_poly(t)
}

// Return the signed distance from the nearest quarter turn in Q31 or Q62
@(private)
reduce_radians :: #force_inline proc "contextless" (radians: $Scalar, $Wide: typeid) -> (x: Wide, quadrant: int) {
	small :: Scalar == common_data.Q16
	quarter :: Wide(common_data.Half_Pi_Q46 when small else common_data.Half_Pi_Q78)
	// Nearest reciprocal of half pi scaled by 2^32 or 2^64
	reciprocal :: Wide(2_734_261_102 when small else 11_743_562_013_128_004_906)
	shift :: 48 when small else 96
	scale :: 30 when small else 46
	guard :: 15 when small else 16

	// The rounded reciprocal can miss the nearest quarter by at most one
	q := (Wide(radians)*reciprocal + (1 << (shift-1))) >> shift
	r := (Wide(radians) << scale) - q*quarter
	if r > quarter/2 {
		q += 1
		r -= quarter
	} else if r < -(quarter/2) {
		q -= 1
		r += quarter
	}

	// Round the magnitude before restoring the sign
	x = (abs(r) + (1 << (guard-1))) >> guard
	if r < 0 {
		x = -x
	}
	return x, int(q)
}

@(private)
sincos_radians :: proc "contextless" (radians: $Scalar) -> (s, c: Scalar) {
	Wide :: i64 when Scalar == common_data.Q16 else i128
	x, q := reduce_radians(radians, Wide)
	a, b := sincos_octant(abs(x))
	s, c = Scalar(a), Scalar(b)
	if x < 0 {
		s = -s
	}

	// Each low bit selects a quarter or half turn
	if q & 1 != 0 {
		s, c = c, -s
	}
	if q & 2 != 0 {
		s, c = -s, -c
	}
	return
}

@(private)
trig_radians :: proc "contextless" (radians: $Scalar, $cosine: bool) -> Scalar {
	Wide :: i64 when Scalar == common_data.Q16 else i128
	x, q := reduce_radians(radians, Wide)
	when cosine {
		q += 1
	}

	// Odd quadrants use cosine, so the residual sign only affects sine
	use_cos := q & 1 != 0
	value := Scalar(trig_octant(abs(x), use_cos))
	negative := (q & 2 != 0) != (!use_cos && x < 0)
	return -value if negative else value
}
