package main

import common_data "fount:fount_math/common/data"
import "base:intrinsics"
import "core:fmt"
import "core:time"
import m "fount:fount_math/common"

mul :: proc{m.mul_q16_trap, m.mul_q32_trap}

add :: #force_inline proc "contextless" (a, b: $Element) -> Element {
	x, overflow := intrinsics.overflow_add(a, b)
	if overflow {
		intrinsics.trap()
	}
	return x
}

sub :: #force_inline proc "contextless" (a, b: $Element) -> Element {
	x, overflow := intrinsics.overflow_sub(a, b)
	if overflow {
		intrinsics.trap()
	}
	return x
}

classic :: #force_no_inline proc "contextless" (
	a, b: matrix[$Row_Count, $Column_Count]$Element,
) -> matrix[Row_Count, Row_Count]Element {
	return m.matrix_mul_trap(a, b)
}

// Even square matrices only
// (a + d)(b + c) - ab - cd = ac + bd before rounding
winograd :: #force_no_inline proc "contextless" (
	a, b: matrix[$Row_Count, $Column_Count]$Element,
) -> (out: matrix[Row_Count, Row_Count]Element) {
	#assert(Column_Count == Row_Count && Row_Count % 2 == 0)

	// Reuse the correction terms across every output in a row or column
	rows, cols: [Row_Count]Element
	for i in 0..<Row_Count {
		for k := 0; k < Row_Count; k += 2 {
			rows[i] = add(rows[i], mul(a[i,k], a[i,k+1]))
			cols[i] = add(cols[i], mul(b[k,i], b[k+1,i]))
		}
	}

	for col in 0..<Row_Count {
		for row in 0..<Row_Count {
			sum: Element
			for k := 0; k < Row_Count; k += 2 {
				x := add(a[row,k], b[k+1,col])
				y := add(a[row,k+1], b[k,col])
				sum = add(sum, mul(x, y))
			}
			out[row,col] = sub(sub(sum, rows[row]), cols[col])
		}
	}
	return
}

// Preserve exact raw integers and round inexact results to the adjacent even integer
finish :: #force_inline proc "contextless" (sum: i128) -> common_data.Q32 {
	raw := sum >> 32
	if u32(sum) != 0 {
		raw += raw & 1
	}
	if i128(common_data.Q32(raw)) != raw {
		intrinsics.trap()
	}
	return common_data.Q32(raw)
}

classic_wide :: #force_no_inline proc "contextless" (
	a, b: matrix[$Row_Count, $Column_Count]common_data.Q32,
) -> (out: matrix[Row_Count, Row_Count]common_data.Q32) {
	#assert(Row_Count == Column_Count)
	for col in 0..<Row_Count {
		for row in 0..<Row_Count {
			sum: i128
			for k in 0..<Row_Count {
				sum = add(sum, i128(a[row,k]) * i128(b[k,col]))
			}
			out[row,col] = finish(sum)
		}
	}
	return
}

winograd_wide :: #force_no_inline proc "contextless" (
	a, b: matrix[$Row_Count, $Column_Count]common_data.Q32,
) -> (out: matrix[Row_Count, Row_Count]common_data.Q32) {
	#assert(Column_Count == Row_Count && Row_Count % 2 == 0)

	// Reuse the correction terms across every output in a row or column
	rows, cols: [Row_Count]i128
	for i in 0..<Row_Count {
		for k := 0; k < Row_Count; k += 2 {
			rows[i] = add(rows[i], i128(a[i,k]) * i128(a[i,k+1]))
			cols[i] = add(cols[i], i128(b[k,i]) * i128(b[k+1,i]))
		}
	}

	for col in 0..<Row_Count {
		for row in 0..<Row_Count {
			sum: i128
			for k := 0; k < Row_Count; k += 2 {
				x := add(a[row,k], b[k+1,col])
				y := add(a[row,k+1], b[k,col])
				sum = add(sum, i128(x) * i128(y))
			}
			out[row,col] = finish(sub(sub(sum, rows[row]), cols[col]))
		}
	}
	return
}

Kernel :: enum {Classic, Winograd, Classic_Wide, Winograd_Wide}

measure :: proc(a, b: matrix[$Row_Count, $Column_Count]common_data.Q32, $kernel: Kernel) -> f64 {
	count :: 8_000_000 / (Row_Count*Row_Count*Row_Count)
	x := a
	checksum: i64
	start := time.tick_now()
	for i in 0..<count {
		x[0,0] = common_data.Q32(i)
		out: matrix[Row_Count,Row_Count]common_data.Q32
		when kernel == .Classic {
			out = classic(x,b)
		} else when kernel == .Winograd {
			out = winograd(x,b)
		} else when kernel == .Classic_Wide {
			out = classic_wide(x,b)
		} else {
			out = winograd_wide(x,b)
		}
		checksum += i64(out[i%Row_Count, (i/Row_Count)%Row_Count])
	}
	elapsed := time.tick_since(start)
	ns := f64(elapsed) / count
	fmt.printf("%d %v %.1f ns checksum %d\n", Row_Count, kernel, ns, checksum)
	return ns
}

compare :: proc($Row_Count: int) {
	a, b: matrix[Row_Count,Row_Count]common_data.Q32
	for i in 0..<Row_Count {
		for j in 0..<Row_Count {
			a[i,j] = common_data.Q32((i*7+j*5)%11-5) << 32
			b[i,j] = common_data.Q32((i*3+j*7)%13-6) << 32
		}
	}

	// Integer inputs avoid intermediate rounding
	assert(classic(a,b) == winograd(a,b))
	assert(classic(a,b) == winograd_wide(a,b))

	// Fractional inputs expose the difference between per-product and final rounding
	for i in 0..<Row_Count {
		for j in 0..<Row_Count {
			a[i,j] /= 7
			b[i,j] /= 9
		}
	}
	x := a
	classic_delta, winograd_delta: common_data.Q32
	for sample in 0..<256 {
		x[sample%Row_Count,(sample/Row_Count)%Row_Count] = common_data.Q32(sample*123456789-15000000000)
		expected := classic_wide(x,b)
		assert(winograd_wide(x,b) == expected)
		c := classic(x,b)
		w := winograd(x,b)
		for i in 0..<Row_Count {
			for j in 0..<Row_Count {
				classic_delta = max(classic_delta, abs(c[i,j]-expected[i,j]))
				winograd_delta = max(winograd_delta, abs(w[i,j]-expected[i,j]))
			}
		}
	}
	fmt.println(Row_Count, "max raw delta from wide", classic_delta, winograd_delta)

	for pass in 0..<8 {
		if pass%2 == 0 {
			measure(a,b,.Classic)
			measure(a,b,.Winograd)
			measure(a,b,.Classic_Wide)
			measure(a,b,.Winograd_Wide)
		} else {
			measure(a,b,.Winograd_Wide)
			measure(a,b,.Classic_Wide)
			measure(a,b,.Winograd)
			measure(a,b,.Classic)
		}
	}
}

main :: proc() {
	assert(finish(3 << 32) == 3)
	assert(finish(-(3 << 32)) == -3)
	assert(finish((3 << 32)+1) == 4)
	assert(finish(-(3 << 32)+1) == -2)
	compare(4)
	compare(6)
	compare(8)
}
