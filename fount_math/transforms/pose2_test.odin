package transforms

import common_data "fount:fount_math/common/data"
import transforms_data "data"
import "core:testing"

@(test)
angle_lanes_and_tail :: proc(t: ^testing.T) {
	poses := make_soa_aligned(transforms_data.Pose2_32, 12, 64)
	defer delete(poses)
	delta: [10]transforms_data.Angle16
	for &d, i in delta {
		d = transforms_data.Angle16(i + 1)
		poses.z[i+1] = 65535
	}
	advance_angles(poses.z[1:11], delta[:])
	for i in 0..<10 {
		testing.expect(t, poses.z[i+1] == transforms_data.Angle16(i))
	}
	testing.expect(t, poses.z[0] == 0 && poses.z[11] == 0)
}

@(test)
mixed_rotation :: proc(t: ^testing.T) {
	one :: 1<<32
	a := expand_pose(transforms_data.Pose2(common_data.Q32){2*one, 0, transforms_data.Quarter_Turn})
	b := expand_pose(transforms_data.Pose2(common_data.Q32){one, 0, transforms_data.Quarter_Turn})
	m := compose2(a, b, .trap, .nearest_even)
	testing.expect(t, m == transforms_data.Rigid2_Mixed{2*one, one, -65536, 0})
	result := expand_pose(transforms_data.Pose2(common_data.Q16){})
	testing.expect(t, result == transforms_data.Rigid2(common_data.Q16){0, 0, 65536, 0})
}

@(test)
rounding_after_translation :: proc(t: ^testing.T) {
	m := transforms_data.Affine2(common_data.Q16){1, 0, 32768, 0, -16384, 0}
	v := transforms_data.Vec2(common_data.Q16){1, 0}
	testing.expect(t, transform2(m, v, .point, .trap, .nearest_even) == transforms_data.Vec2(common_data.Q16){2, 0})
	testing.expect(t, transform2(m, v, .point, .trap, .floor) == transforms_data.Vec2(common_data.Q16){1, -1})
	m.xx = 1
	testing.expect(t, transform2(m, v, .point, .trap, .nearest_even).x == 1)
	testing.expect(t, transform2(m, v, .point, .trap, .adjacent_even).x == 2)
}

@(test)
compact_pose_batch :: proc(t: ^testing.T) {
	poses := make_soa_aligned(transforms_data.Pose2_32, 5, 64)
	defer delete(poses)
	testing.expect(t, uintptr(raw_data(poses.z)) % 64 == 0)
	testing.expect(t, uintptr(raw_data(poses.y)) % 64 == 0)

	poses[0] = {3, 4, transforms_data.Quarter_Turn}
	poses[1] = {2, 0, 3 * transforms_data.Quarter_Turn}
	child := compose_pose(poses[0], poses[1], .sat, .nearest_even)
	testing.expect(t, child == transforms_data.Pose2(common_data.Q32){3, 6, 0})

	// Reuse one expanded pose for both points in place
	cache := make_soa_aligned(transforms_data.Rigid2_Mixed_Batch, 1, 64)
	defer delete(cache)
	cache[0] = expand_pose(child)
	points := make_soa_aligned(transforms_data.Vec2_32, 2, 64)
	defer delete(points)
	points[1] = {7, -1}
	transform2_batch(points, cache, points, .point, .trap, .floor)
	testing.expect(t, points[1] == transforms_data.Vec2(common_data.Q32){10, 5})
}

@(test)
mixed_wide_product :: proc(t: ^testing.T) {
	d := direction16(transforms_data.Quarter_Turn / 2)
	testing.expect(t, d == transforms_data.Vec2(common_data.Q16){46341, 46341})
	m := transforms_data.Rigid2_Mixed{0, 0, d.x, d.y}
	v := transforms_data.Vec2(common_data.Q32){max(common_data.Q32), max(common_data.Q32)}
	result := transform2(m, v, .vector, .sat, .nearest_even)
	testing.expect(t, result == transforms_data.Vec2(common_data.Q32){0, max(common_data.Q32)})
}
