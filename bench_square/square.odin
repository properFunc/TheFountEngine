package main

import transforms_data "fount:fount_math/transforms/data"
import common_data "fount:fount_math/common/data"
import "base:intrinsics"
import "core:math"
import transforms "fount:fount_math/transforms"

Fixed :: common_data.Q32
Vector :: transforms_data.Vec2(Fixed)
Rigid :: transforms_data.Rigid2(Fixed)
Affine :: transforms_data.Affine2(Fixed)
Pose :: transforms_data.Pose2(Fixed)
Angle :: transforms_data.Angle16
Policy :: common_data.Overflow
one :: 1 << 32

Hit :: struct {
	edge_y: Fixed,
	force_x, force_y: Fixed,
}

directions: [65536]Vector

init_directions :: proc() {
	for &direction, index in directions {
		sine, cosine := math.sincos(f64(index) * (2 * math.PI / 65536))
		direction = {Fixed(math.round(cosine * one)), Fixed(math.round(sine * one))}
	}
}

// Unit mass, side two, inverse inertia 3/2
// Displacement is force times dt squared for one symplectic Euler step from rest
turn_from_hit :: proc(arm, displacement: Vector) -> Angle {
	moment := i128(arm.x)*i128(displacement.y) - i128(arm.y)*i128(displacement.x)
	turn_scale :: i128(1025347913)
	// Scale by 3/(4*pi) in Q32 and convert the result to 16-bit turns
	product := moment * turn_scale
	turn := product >> 80
	if product & ((i128(1)<<80)-1) != 0 {
		turn += turn & 1
	}
	return Angle(turn)
}

translate :: proc(position, delta: Fixed, $policy: Policy, $count_traps: bool, detections: ^int) -> Fixed {
	when policy == .sat {
		return intrinsics.saturating_add(position, delta)
	} else when policy == .wrap {
		return position + delta
	} else {
		result, overflow := intrinsics.overflow_add(position, delta)
		if overflow {
			when count_traps {
				detections^ += 1
			} else {
				intrinsics.trap()
			}
		}
		return result
	}
}

// Exact in-place steps are safe because each square reads only its own row
step :: #force_no_inline proc(
	dst, src: #soa[]$State, hits: #soa[]Hit,
	$policy: Policy, $count_traps: bool,
) -> int {
	assert(len(dst) == len(src))
	assert(len(src) == len(hits))

	detections := 0
	for index in 0..<len(src) {
		body := src[index]
		hit := hits[index]

		// Rotate the lever arm into the same space as the force
		contact := Vector{one, hit.edge_y}
		arm: Vector
		when State == Pose {
			axis := directions[body.z]
			basis := Rigid{0, 0, axis.x, axis.y}
			arm = transforms.transform2(basis, contact, .vector, policy, .adjacent_even)
		} else {
			arm = transforms.transform2(body, contact, .vector, policy, .adjacent_even)
		}

		// dt = 1/64 and all generated forces divide exactly by 4096
		delta := Vector{hit.force_x >> 12, hit.force_y >> 12}
		turn := turn_from_hit(arm, delta)
		x := translate(body.x, delta.x, policy, count_traps, &detections)
		y := translate(body.y, delta.y, policy, count_traps, &detections)

		// Compact poses add the turn directly, expanded bases rotate their axes
		when State == Pose {
			dst[index] = {x, y, body.z + turn}
		} else {
			axis := directions[turn]
			when State == Rigid {
				rotation := Rigid{0, 0, axis.x, axis.y}
				heading := Vector{body.angle_x, body.angle_y}
				next := transforms.transform2(rotation, heading, .vector, policy, .adjacent_even)
				dst[index] = {x, y, next.x, next.y}
			} else {
				rotation := Affine{0, 0, axis.x, -axis.y, axis.y, axis.x}
				first := transforms.transform2(rotation, Vector{body.xx, body.yx}, .vector, policy, .adjacent_even)
				second := transforms.transform2(rotation, Vector{body.xy, body.yy}, .vector, policy, .adjacent_even)
				dst[index] = {x, y, first.x, second.x, first.y, second.y}
			}
		}
	}
	return detections
}
