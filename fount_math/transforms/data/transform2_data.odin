package transforms_data

import common_data "fount:fount_math/common/data"

Transform_Kind :: enum {point, vector}

Vec2 :: struct(Scalar: typeid) {
	x, y: Scalar,
}

Vec2_16 :: #soa[]Vec2(common_data.Q16)
Vec2_32 :: #soa[]Vec2(common_data.Q32)

Pose2 :: struct(Scalar: typeid) {
	x, y: Scalar,
	z: Angle16,
}

Pose2_16 :: #soa[]Pose2(common_data.Q16)
Pose2_32 :: #soa[]Pose2(common_data.Q32)

// Caller supplies a unit direction for the local X axis
Rigid2 :: struct(Scalar: typeid) {
	x, y: Scalar,
	angle_x, angle_y: Scalar,
}

Rigid2_16 :: #soa[]Rigid2(common_data.Q16)
Rigid2_32 :: #soa[]Rigid2(common_data.Q32)

// 24 bytes per pose with independent position and direction scales
Rigid2_Mixed :: struct {
	x, y: common_data.Q32,
	angle_x, angle_y: common_data.Q16,
}

Rigid2_Mixed_Batch :: #soa[]Rigid2_Mixed

Affine2 :: struct(Scalar: typeid) {
	x, y: Scalar,
	xx, xy, yx, yy: Scalar,
}

Affine2_16 :: #soa[]Affine2(common_data.Q16)
Affine2_32 :: #soa[]Affine2(common_data.Q32)
