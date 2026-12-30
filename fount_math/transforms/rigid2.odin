package transforms

import common_data "../common/data"
import transforms_data "data"
import "../common"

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
	p := rigid_transform(parent, transforms_data.Vec2(Scalar){local.x, local.y}, .point, policy, rounding)
	dir := rigid_transform(parent, transforms_data.Vec2(Direction){local.angle_x, local.angle_y}, .vector, policy, rounding)
	return {p.x, p.y, dir.x, dir.y}
}
