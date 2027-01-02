package transforms

import common_data "fount:fount_math/common/data"
import transforms_data "data"

// Expand once per changed angle for repeated point transforms
expand_pose :: proc{expand_pose16, expand_pose32}

expand_pose16 :: proc "contextless" (pose: transforms_data.Pose2(common_data.Q16)) -> transforms_data.Rigid2(common_data.Q16) {
	d := direction16(pose.z)
	return {pose.x, pose.y, d.x, d.y}
}

expand_pose32 :: proc "contextless" (pose: transforms_data.Pose2(common_data.Q32)) -> transforms_data.Rigid2_Mixed {
	d := direction16(pose.z)
	return {pose.x, pose.y, d.x, d.y}
}

// Rotate the local offset by the parent, keeping the combined angle compact
compose_pose :: proc "contextless" (
	parent, local: transforms_data.Pose2($Scalar),
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> transforms_data.Pose2(Scalar) {
	offset := transforms_data.Vec2(Scalar){local.x, local.y}
	p := transform2(expand_pose(parent), offset, .point, policy, rounding)
	return {p.x, p.y, parent.z + local.z}
}
