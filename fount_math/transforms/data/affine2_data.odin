package transforms_data

import common_data "../../common/data"

Affine2 :: struct(Scalar: typeid) {
	x, y: Scalar,
	xx, xy, yx, yy: Scalar,
}

Affine2_16 :: #soa[]Affine2(common_data.Q16)
Affine2_32 :: #soa[]Affine2(common_data.Q32)
