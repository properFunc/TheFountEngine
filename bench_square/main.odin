package main

import "core:fmt"
import "core:time"

count :: #config(SQUARE_COUNT, 1_000_000)
passes :: #config(SQUARE_PASSES, 40)
verify :: #config(VERIFY_TRAP, 0)

fill :: proc(src: #soa[]$State, hits: #soa[]Hit, overflow: bool) {
	assert(len(src) == len(hits))

	for index in 0..<len(src) {
		seed := u32(index)*2654435761 + 12345
		z := Angle(seed >> 16)
		x := max(Fixed) - one/1024 if overflow else Fixed(seed)
		y := Fixed(index)*16
		axis := directions[z]
		when State == Pose {
			src[index] = {x,y,z}
		} else when State == Rigid {
			src[index] = {x,y,axis.x,axis.y}
		} else {
			src[index] = {x,y,axis.x,-axis.y,axis.y,axis.x}
		}
		hits[index] = {
			Fixed(seed)*2 - one,
			(32*one) + Fixed(seed & 65535)*(one/1024),
			(Fixed((seed >> 8) & 65535)-32768)*(one/512),
		}
	}
}

checksum :: #force_no_inline proc(dst: #soa[]$State) -> u64 {
	total: u64
	for body in dst {
		total += u64(body.x) + 3*u64(body.y)
		when State == Pose {
			total += u64(body.z)
		} else when State == Rigid {
			total += u64(body.angle_x) + 5*u64(body.angle_y)
		} else {
			total += u64(body.xx) + 5*u64(body.yx) + 7*u64(body.xy) + 11*u64(body.yy)
		}
	}
	return total
}

measure :: proc(
	dst, src: #soa[]$State, hits: #soa[]Hit, name: string,
	$policy: Policy, $overflow: bool, pass: int,
) {
	start := time.tick_now()
	detected := step(dst, src, hits, policy, overflow && policy == .trap)
	elapsed := time.tick_since(start)
	when overflow && policy == .trap {
		assert(detected == count)
	}
	check := checksum(dst)
	if pass > 0 {
		fmt.printf("%s,%v,%v,%d,%d,%d\n", name, policy, overflow, pass, i64(elapsed), check)
	}
}

run :: proc($Batch: typeid, name: string, $overflow: bool) {
	src := make_soa_aligned(Batch, count, 64)
	defer delete(src)
	dst := make_soa_aligned(Batch, count, 64)
	defer delete(dst)
	hits := make_soa_aligned(#soa[]Hit, count, 64)
	defer delete(hits)
	fill(src, hits, overflow)

	when verify != 0 {
		fmt.println(step(dst, src, hits, .trap, false))
	} else {
		// Pass zero warms each policy before rotating the measurement order
		for pass in 0..=passes {
			for slot in 0..<3 {
				switch (pass + slot) % 3 {
				case 0: measure(dst, src, hits, name, .wrap, overflow, pass)
				case 1: measure(dst, src, hits, name, .sat, overflow, pass)
				case 2: measure(dst, src, hits, name, .trap, overflow, pass)
				}
			}
		}
	}
}

main :: proc() {
	init_directions()
	when verify == 1 {
		run(#soa[]Rigid, "Rigid2", true)
	} else when verify == 2 {
		run(#soa[]Affine, "Affine2", true)
	} else when verify == 3 {
		run(#soa[]Pose, "Pose2", true)
	} else {
		fmt.println("type,policy,overflow,pass,ns,checksum")
		run(#soa[]Rigid, "Rigid2", false)
		run(#soa[]Affine, "Affine2", false)
		run(#soa[]Pose, "Pose2", false)
		run(#soa[]Pose, "Pose2", true)
		run(#soa[]Affine, "Affine2", true)
		run(#soa[]Rigid, "Rigid2", true)
	}
}
