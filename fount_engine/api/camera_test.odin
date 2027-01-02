#+build !freestanding
package fount_api

import "core:testing"

@(test)
perspective_bounds :: proc(t: ^testing.T) {
	for size in ([3][2]u32{{1920,1080}, {400,1000}, {800,800}}) {
		cam := perspective(size.x, size.y)
		half := cam.frustum.half_span_at_unit_depth
		testing.expect(t, half.x >= 0.4 && half.y >= 0.5)
		testing.expect(t, abs(half.x/half.y - f32(size.x)/f32(size.y)) < 0.00001)
		for depth, i in ([2]f32{0.1,20}) {
			clip := cam.projection * [4]f32{half.x*depth, -half.y*depth, depth, 1}
			testing.expect(t, abs(clip.x/clip.w - 1) < 0.00001)
			testing.expect(t, abs(clip.y/clip.w + 1) < 0.00001)
			testing.expect(t, abs(clip.z/clip.w - f32(i)) < 0.00001)
		}
	}
}

@(test)
pose2_columns :: proc(t: ^testing.T) {
	frame := Frame{camera=perspective(800, 800), interpolation=0.5}
	poses: #soa[3]Pose_Instance
	poses[0] = {pose={2, 4, 42}, depth=2}
	poses[1] = {pose={0, 0, 99}, depth=25}
	poses[2] = {pose={1, 1, 7}, depth=4}
	x := [3]f32{0, 0, -1}
	y := [3]f32{-4, 0, 1}
	batch := Pose2_Batch{poses=poses[:], previous_x=x[:], previous_y=y[:]}
	dst: [3]Pose_Instance
	testing.expect_value(t, pack_pose2(&frame, batch, dst[:], keep_pose2, rawptr(nil)), 2)
	testing.expect(t, dst[0] == Pose_Instance{pose={1, 0, 42}, depth=2})
	testing.expect(t, dst[1] == Pose_Instance{pose={0, 1, 7}, depth=4})
	batch.unculled = true
	testing.expect_value(t, pack_pose2(&frame, batch, dst[:], keep_pose2, rawptr(nil)), 3)
	batch.unculled = false
	frame.camera = Camera{projection=1}
	testing.expect_value(t, pack_pose2(&frame, batch, dst[:], keep_pose2, rawptr(nil)), 3)
	batch.previous_x = x[:2]
	testing.expect_value(t, pack_pose2(&frame, batch, dst[:], keep_pose2, rawptr(nil)), -1)
}
