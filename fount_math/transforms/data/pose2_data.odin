package transforms_data

import common_data "../../common/data"

Pose2 :: struct(Scalar: typeid) {
	x, y: Scalar,
	z: Angle16,
}

Pose2_16 :: #soa[]Pose2(common_data.Q16)
Pose2_32 :: #soa[]Pose2(common_data.Q32)
