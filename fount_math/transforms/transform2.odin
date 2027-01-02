package transforms

import "fount:fount_math/common"
import common_data "fount:fount_math/common/data"
import transforms_data "data"

// Points include translation, vectors use only the linear part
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

// Apply local first, then parent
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

// One shared transform or one per input, source and destination identical or disjoint
transform2_batch :: proc(
	dst: #soa[]transforms_data.Vec2($Scalar),
	transforms: #soa[]$Transform,
	src: #soa[]transforms_data.Vec2(Scalar),
	$kind: transforms_data.Transform_Kind,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) {
	assert(len(dst) == len(src))
	assert(len(transforms) == 1 || len(transforms) == len(src))

	if len(transforms) == 1 {
		m := transforms[0]
		for i in 0..<len(src) {
			dst[i] = transform2(m, src[i], kind, policy, rounding)
		}
		return
	}

	for i in 0..<len(src) {
		dst[i] = transform2(transforms[i], src[i], kind, policy, rounding)
	}
}

@(private)
rigid_transform :: proc "contextless" (
	m: $Transform, v: transforms_data.Vec2($Scalar),
	$kind: transforms_data.Transform_Kind,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> transforms_data.Vec2(Scalar) {
	tx, ty: Scalar
	when kind == .point {
		tx, ty = m.x, m.y
	}

	// The perpendicular axis is implicit, subtract its X contribution
	return {
		common.dot2_add(m.angle_x, v.x, m.angle_y, v.y, tx, true, policy, rounding),
		common.dot2_add(m.angle_y, v.x, m.angle_x, v.y, ty, false, policy, rounding),
	}
}

@(private)
compose_rigid :: proc "contextless" (
	parent, local: $Transform,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> Transform {
	Scalar :: type_of(local.x)
	Direction :: type_of(local.angle_x)

	// Mixed poses keep the direction at Q16 even when positions use Q32
	p := rigid_transform(parent, transforms_data.Vec2(Scalar){local.x, local.y}, .point, policy, rounding)
	dir := rigid_transform(parent, transforms_data.Vec2(Direction){local.angle_x, local.angle_y}, .vector, policy, rounding)
	return {p.x, p.y, dir.x, dir.y}
}

@(private)
affine_transform :: proc "contextless" (
	m: transforms_data.Affine2($Scalar), v: transforms_data.Vec2(Scalar),
	$kind: transforms_data.Transform_Kind,
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> transforms_data.Vec2(Scalar) {
	tx, ty: Scalar
	when kind == .point {
		tx, ty = m.x, m.y
	}
	return {
		common.dot2_add(m.xx, v.x, m.xy, v.y, tx, false, policy, rounding),
		common.dot2_add(m.yx, v.x, m.yy, v.y, ty, false, policy, rounding),
	}
}

@(private)
compose_affine :: proc "contextless" (
	parent, local: transforms_data.Affine2($Scalar),
	$policy: common_data.Overflow,
	$rounding: common_data.Rounding,
) -> transforms_data.Affine2(Scalar) {
	// Translation moves the origin while both basis columns remain vectors
	p := affine_transform(parent, transforms_data.Vec2(Scalar){local.x, local.y}, .point, policy, rounding)
	x := affine_transform(parent, transforms_data.Vec2(Scalar){local.xx, local.yx}, .vector, policy, rounding)
	y := affine_transform(parent, transforms_data.Vec2(Scalar){local.xy, local.yy}, .vector, policy, rounding)
	return {p.x, p.y, x.x, y.x, x.y, y.y}
}
