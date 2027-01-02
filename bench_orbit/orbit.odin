package main

import transforms_data "fount:fount_math/transforms/data"
import common_data "fount:fount_math/common/data"
import "core:math"
import fixed "fount:fount_math/common"
import transforms "fount:fount_math/transforms"

Scalar :: common_data.Q32
Vector :: transforms_data.Vec2(Scalar)
Angle :: transforms_data.Angle16
Pose :: transforms_data.Pose2(Scalar)
Rigid :: transforms_data.Rigid2(Scalar)
Affine :: transforms_data.Affine2(Scalar)
one :: 1 << 32
center :: Vector{one, 2*one}
turns :: 65536

Orbit :: struct {
	radius: Scalar,
	velocity: i16,
	initial: Angle,
}

directions: [turns]Vector

random_word :: proc(seed: ^u32) -> u32 {
	value := seed^
	value ~= value << 13
	value ~= value >> 17
	value ~= value << 5
	seed^ = value
	return value
}

initialize :: proc(orbits: #soa[]Orbit) {
	for &direction, index in directions {
		sine, cosine := math.sincos(f64(index) * (2*math.PI/turns))
		direction = {Scalar(math.round(cosine*one)), Scalar(math.round(sine*one))}
	}

	seed := u32(123456789)
	for index in 0..<len(orbits) {
		radius := one + Scalar(random_word(&seed))*99
		velocity := i16(1 + random_word(&seed)%1024)
		if random_word(&seed) & 1 != 0 {
			velocity = -velocity
		}
		orbits[index] = {radius, velocity, Angle(random_word(&seed))}
	}
}

// Local X points inward, so the radial direction is its negative
place :: #force_inline proc(bodies: #soa[]$State, index: int, radius: Scalar, facing: Vector) {
	bodies.x[index] = center.x - fixed.mul_q32_wrap(radius, facing.x)
	bodies.y[index] = center.y - fixed.mul_q32_wrap(radius, facing.y)
	when State == Rigid {
		bodies.angle_x[index] = facing.x
		bodies.angle_y[index] = facing.y
	} else when State == Affine {
		bodies.xx[index], bodies.xy[index] = facing.x, -facing.y
		bodies.yx[index], bodies.yy[index] = facing.y, facing.x
	}
}

reset :: proc(bodies: #soa[]$State, orbits: #soa[]Orbit) {
	assert(len(bodies) == len(orbits))

	for index in 0..<len(bodies) {
		initial := orbits.initial[index]
		when State == Pose {
			bodies.z[index] = initial
		}
		place(bodies, index, orbits.radius[index], directions[initial])
	}
}

advance :: #force_no_inline proc(bodies: #soa[]$State, orbits: #soa[]Orbit) {
	assert(len(bodies) == len(orbits))

	// Poses store absolute angles, expanded bases rotate by the increment
	for index in 0..<len(bodies) {
		step := Angle(orbits.velocity[index])
		facing: Vector
		when State == Pose {
			bodies.z[index] += step
			facing = directions[bodies.z[index]]
		} else {
			axis := directions[step]
			rotation := Rigid{0, 0, axis.x, axis.y}
			previous: Vector
			when State == Rigid {
				previous = {bodies.angle_x[index], bodies.angle_y[index]}
			} else {
				previous = {bodies.xx[index], bodies.yx[index]}
			}
			facing = transforms.transform2(rotation, previous, .vector, .wrap, .adjacent_even)
		}
		place(bodies, index, orbits.radius[index], facing)
	}
}
