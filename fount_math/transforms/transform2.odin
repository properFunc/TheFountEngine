package transforms

import common_data "../common/data"
import transforms_data "data"

transform2 :: proc "contextless" (
	m: $Transform, v: transforms_data.Vec2($Scalar),
	$kind: transforms_data.Transform_Kind,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> transforms_data.Vec2(Scalar) {
	when Transform == transforms_data.Affine2(Scalar) {
		return affine_transform(m, v, kind, policy, rounding)
	} else {
		#assert(Transform == transforms_data.Rigid2(Scalar) || (Transform == transforms_data.Rigid2_Mixed && Scalar == common_data.Q32))
		return rigid_transform(m, v, kind, policy, rounding)
	}
}

compose2 :: proc "contextless" (
	parent, local: $Transform,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> Transform {
	Scalar :: type_of(local.x)
	when Transform == transforms_data.Affine2(Scalar) {
		return compose_affine(parent, local, policy, rounding)
	} else {
		#assert(Transform == transforms_data.Rigid2(Scalar) || Transform == transforms_data.Rigid2_Mixed)
		return compose_rigid(parent, local, policy, rounding)
	}
}

// One shared transform or one per input, exact in-place use allowed
transform2_batch :: proc(dst: #soa[]transforms_data.Vec2($Scalar), transforms: #soa[]$Transform, src: #soa[]transforms_data.Vec2(Scalar), $kind: transforms_data.Transform_Kind, $policy: common_data.Overflow, $rounding: common_data.Rounding) {
	assert(len(dst) == len(src))
	if len(transforms) == 1 {
		m := transforms[0]
		for i in 0..<len(src) {
			dst[i] = transform2(m, src[i], kind, policy, rounding)
		}
		return
	}
	assert(len(src) == len(transforms))
	for i in 0..<len(src) {
		dst[i] = transform2(transforms[i], src[i], kind, policy, rounding)
	}
}
