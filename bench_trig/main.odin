package main

import "core:fmt"
import "core:time"
import "fount:fount_math/common"
import common_data "fount:fount_math/common/data"
import "fount:fount_math/transforms"
import transforms_data "fount:fount_math/transforms/data"

Count :: 16387
Repeats :: 64

batch :: #force_no_inline proc(src: ^[Count]$Input, s, c: ^[Count]$Output) {
	for a, i in src^ {
		when Input == transforms_data.Angle16 {
			s[i], c[i] = transforms.sincos16(a)
		} else when Input == common_data.Q16 {
			s[i], c[i] = common.sincos_q16(a)
		} else {
			s[i], c[i] = common.sincos_q32(a)
		}
	}
}

measure :: proc($Input, $Output: typeid, bits: uint) {
	src := new([Count]Input)
	s := new([Count]Output)
	c := new([Count]Output)
	defer free(src)
	defer free(s)
	defer free(c)

	state := u64(1)
	for &a in src^ {
		state = state*6364136223846793005 + 1
		a = Input(i64(state) >> (64-bits))
	}

	batch(src, s, c)
	best := time.Duration(1<<62)
	for _ in 0..<5 {
		start := time.tick_now()
		for _ in 0..<Repeats {
			batch(src, s, c)
		}
		best = min(best, time.tick_since(start))
	}

	hash := u64(0)
	for a, i in s^ {
		hash = (hash*31 + u64(a))*31 + u64(c[i])
	}
	fmt.printf("%v %d bits  %.2f ns/pair  %x\n", typeid_of(Input), bits, f64(best)/(Count*Repeats), hash)
}

main :: proc() {
	measure(transforms_data.Angle16, common_data.Q16, 16)
	measure(common_data.Q16, common_data.Q16, 19)
	measure(common_data.Q16, common_data.Q16, 32)
	measure(common_data.Q32, common_data.Q32, 35)
	measure(common_data.Q32, common_data.Q32, 64)
}
