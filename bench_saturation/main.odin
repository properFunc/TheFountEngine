package main

import common_data "fount:fount_math/common/data"
import "base:intrinsics"
import "core:fmt"
import "core:time"
import m "fount:fount_math/common"

Fixed :: common_data.Q32

per_term :: #force_no_inline proc "contextless" (
	a: matrix[$Size,$Inner_Count]Fixed,
	b: matrix[Inner_Count,Size]Fixed,
) -> matrix[Size,Size]Fixed {
	return m.matrix_mul_sat(a,b)
}

// Any nonzero carry puts the exact sum outside the Q32 output range
finish :: #force_inline proc "contextless" (sum: i128, carry: i32) -> Fixed {
	if carry > 0 {
		return max(Fixed)
	}
	if carry < 0 {
		return min(Fixed)
	}
	raw := sum >> 32
	if u32(sum) != 0 {
		raw += raw & 1
	}
	return Fixed(clamp(raw, i128(min(Fixed)), i128(max(Fixed))))
}

per_dot :: #force_no_inline proc "contextless" (
	a: matrix[$Size,$Inner_Count]Fixed,
	b: matrix[Inner_Count,Size]Fixed,
) -> (out: matrix[Size,Size]Fixed) {
	for col in 0..<Size {
		for row in 0..<Size {
			// Exact sum = carry * 2^128 + signed low part
			sum: i128
			carry: i32
			for k in 0..<Inner_Count {
				product := i128(a[row,k]) * i128(b[k,col])
				next, overflow := intrinsics.overflow_add(sum, product)
				if overflow {
					carry += product < 0 ? -1 : 1
				}
				sum = next
			}
			out[row,col] = finish(sum, carry)
		}
	}
	return
}

check :: proc() {
	one :: 1 << 32
	x := matrix[2,3]Fixed{max(Fixed),1,-1,0,0,0}
	y := matrix[3,2]Fixed{one,0,one,0,one,0}
	assert(per_term(x,y)[0,0] == max(Fixed)-1)
	assert(per_dot(x,y)[0,0] == max(Fixed))

	lo :: min(Fixed)
	hi :: max(Fixed)
	a, b: matrix[8,8]Fixed
	for k in 0..<8 {
		a[0,k] = lo
		b[k,0] = lo
		b[k,1] = hi
	}

	// Both orders cross a signed boundary before cancelling
	for k in 0..<3 {
		b[k,2], b[k+3,2] = lo, hi
		b[k,3], b[k+3,3] = hi, lo
	}
	b[6,2], b[6,3] = 3, 3
	b[7,2], b[7,3] = 1, -1
	out := per_dot(a,b)
	assert(out[0,0] == hi && out[0,1] == lo)
	assert(out[0,2] == -(1<<31) && out[0,3] == 1<<31)
	assert(finish(max(i128),0) == hi && finish(min(i128),0) == lo)
	assert(finish((i128(hi)<<32)+1,0) == hi)
	assert(finish(3<<32,0) == 3 && finish(-(3<<32)+1,0) == -2)
}

measure :: proc(a,b: matrix[$Size,$Inner_Count]Fixed, $wide: bool) -> f64 {
	count :: #config(SAT_COUNT, 8_000_000 / (Size*Size*Size))
	x := a
	checksum: u64
	start := time.tick_now()
	for i in 0..<count {
		x[0,0] = a[0,0] + Fixed(i)
		out: matrix[Size,Size]Fixed
		when wide {
			out = per_dot(x,b)
		} else {
			out = per_term(x,b)
		}
		checksum += u64(out[i%Size,(i/Size)%Size])
	}
	elapsed := time.tick_since(start)
	fmt.printf("%x ", checksum)
	return f64(elapsed)/count
}

compare :: proc($Size: int, stress: bool) {
	a,b: matrix[Size,Size]Fixed
	for i in 0..<Size {
		for j in 0..<Size {
			if stress {
				a[i,j] = min(Fixed)
				b[i,j] = min(Fixed) if j%2 == 0 else max(Fixed)
			} else {
				a[i,j] = (Fixed((i*7+j*5)%11-5)<<32)/7
				b[i,j] = (Fixed((i*3+j*7)%13-6)<<32)/9
			}
		}
	}
	if stress {
		assert(per_dot(a,b) == per_term(a,b))
	}
	fmt.println("N", Size, "stress", stress, "checksums in run order then per-term and per-dot ns")
	for pass in 0..<#config(SAT_PASSES, 8) {
		term_ns, dot_ns: f64
		if pass%2 == 0 {
			term_ns = measure(a,b,false)
			dot_ns = measure(a,b,true)
		} else {
			dot_ns = measure(a,b,true)
			term_ns = measure(a,b,false)
		}
		fmt.printf("%.1f %.1f\n", term_ns, dot_ns)
	}
}

main :: proc() {
	check()
	for stress in ([2]bool{false,true}) {
		compare(4,stress)
		compare(6,stress)
		compare(8,stress)
	}
}
