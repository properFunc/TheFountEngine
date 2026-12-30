package transforms

import common_data "../common/data"
import transforms_data "data"
import "../common"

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
	p := affine_transform(parent, transforms_data.Vec2(Scalar){local.x, local.y}, .point, policy, rounding)
	x := affine_transform(parent, transforms_data.Vec2(Scalar){local.xx, local.yx}, .vector, policy, rounding)
	y := affine_transform(parent, transforms_data.Vec2(Scalar){local.xy, local.yy}, .vector, policy, rounding)
	return {p.x, p.y, x.x, y.x, x.y, y.y}
}
