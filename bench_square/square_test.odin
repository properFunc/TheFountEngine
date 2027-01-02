package main

import "core:testing"

edge_force :: proc(test: ^testing.T) {
	src := make(#soa[]Pose, 3)
	defer delete(src)
	dst := make(#soa[]Pose, 3)
	defer delete(dst)
	hits := make(#soa[]Hit, 3)
	defer delete(hits)
	for index in 0..<3 {
		hits[index] = {Fixed(index-1)*one, 64*one, 0}
	}
	step(dst, src, hits, .trap, false)
	testing.expect(test, dst[1] == Pose{one/64, 0, 0})
	// Opposite corners turn by plus or minus 3/128 radians
	testing.expect(test, dst[0].z == 244 && dst[2].z == 65536-244)
}

same_square :: proc(test: ^testing.T) {
	samples :: 4096
	hits := make(#soa[]Hit, samples)
	defer delete(hits)
	poses := make(#soa[]Pose, samples)
	defer delete(poses)
	rigid := make(#soa[]Rigid, samples)
	defer delete(rigid)
	affine := make(#soa[]Affine, samples)
	defer delete(affine)

	fill(poses, hits, false)
	fill(rigid, hits, false)
	fill(affine, hits, false)

	step(poses, poses, hits, .wrap, false)
	step(rigid, rigid, hits, .wrap, false)
	step(affine, affine, hits, .wrap, false)

	for pose, index in poses {
		body := rigid[index]
		basis := affine[index]
		testing.expect(test, pose.x == body.x && pose.y == body.y)
		testing.expect(test, basis == Affine{body.x, body.y, body.angle_x, -body.angle_y, body.angle_y, body.angle_x})
		axis := directions[pose.z]
		testing.expect(test, abs(body.angle_x-axis.x) <= 3 && abs(body.angle_y-axis.y) <= 3)
	}
}

@(test)
square_step :: proc(test: ^testing.T) {
	init_directions()
	edge_force(test)
	same_square(test)
}
