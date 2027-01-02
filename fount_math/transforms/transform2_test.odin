package transforms

import common_data "fount:fount_math/common/data"
import transforms_data "data"
import "core:testing"

@(test)
transform_columns :: proc(t: ^testing.T) {
	poses := make_soa_aligned(transforms_data.Rigid2_16, 3, 64)
	defer delete(poses)
	columns := [4][]common_data.Q16{poses.x, poses.y, poses.angle_x, poses.angle_y}
	for ptr in columns {
		testing.expect(t, uintptr(raw_data(ptr)) % 64 == 0)
	}

	points := make(#soa[]transforms_data.Vec2(common_data.Q16), 3)
	defer delete(points)
	for i in 0..<3 {
		poses[i] = {common_data.Q16(i), 9, 0, 1<<16}
		points[i] = {2, 5}
	}

	transform2_batch(points, poses, points, .point, .trap, .default_rule)
	testing.expect(t, points[2] == transforms_data.Vec2(common_data.Q16){-3, 11})
}

@(test)
transform_carry :: proc(t: ^testing.T) {
	lo :: min(common_data.Q32)
	m := transforms_data.Affine2(common_data.Q32){1, 0, lo, lo, lo, max(common_data.Q32)}
	v := transforms_data.Vec2(common_data.Q32){lo, lo}
	result := transform2(m, v, .point, .sat, .default_rule)
	testing.expect(t, result == transforms_data.Vec2(common_data.Q32){max(common_data.Q32), 1<<31})
	testing.expect(t, transform2(m, v, .point, .wrap, .default_rule).x == 1)
	testing.expect(t, compose2(m, transforms_data.Affine2(common_data.Q32){xx=1<<32, yy=1<<32}, .trap, .default_rule) == m)
}

@(test)
hitbox_and_direction :: proc(t: ^testing.T) {
	one :: 1<<32
	poses := make(transforms_data.Rigid2_32, 1)
	defer delete(poses)
	parent := transforms_data.Rigid2(common_data.Q32){10, 20, 0, one}
	child := transforms_data.Rigid2(common_data.Q32){3, 4, 0, one}
	poses[0] = compose2(parent, child, .trap, .default_rule)

	points := make(#soa[]transforms_data.Vec2(common_data.Q32), 2)
	defer delete(points)
	points[1] = {1, 2}

	transform2_batch(points, poses, points, .point, .sat, .default_rule)
	testing.expect(t, points[0] == transforms_data.Vec2(common_data.Q32){6, 23})
	testing.expect(t, points[1] == transforms_data.Vec2(common_data.Q32){5, 21})

	transform2_batch(points, poses, points, .vector, .wrap, .default_rule)
	testing.expect(t, points[1] == transforms_data.Vec2(common_data.Q32){-5, -21})
}

@(test)
transform_round_once :: proc(t: ^testing.T) {
	m := transforms_data.Affine2(common_data.Q16){0, 0, 32768, 32768, -32768, 0}
	result16 := transform2(m, transforms_data.Vec2(common_data.Q16){1, 1}, .point, .trap, .default_rule)
	testing.expect(t, result16 == transforms_data.Vec2(common_data.Q16){1, -1})
	a := transforms_data.Affine2(common_data.Q32){1, 0, 1<<31, 0, 1<<31, 1<<31}
	result32 := transform2(a, transforms_data.Vec2(common_data.Q32){1, 1}, .point, .trap, .default_rule)
	testing.expect(t, result32 == transforms_data.Vec2(common_data.Q32){2, 1})
}

@(test)
q16_coordinate_carry :: proc(t: ^testing.T) {
	lowest :: min(common_data.Q16)
	transform := transforms_data.Affine2(common_data.Q16){7, 0, lowest, lowest, lowest, max(common_data.Q16)}
	point := transforms_data.Vec2(common_data.Q16){lowest, lowest}
	result := transform2(transform, point, .point, .sat, .floor)
	testing.expect(t, result == transforms_data.Vec2(common_data.Q16){max(common_data.Q16), 32768})
	testing.expect(t, transform2(transform, point, .point, .wrap, .floor).x == 7)
}
