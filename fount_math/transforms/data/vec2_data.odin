package transforms_data

import common_data "../../common/data"

Vec2 :: struct(Scalar: typeid) {
	x, y: Scalar,
}

Vec2_16 :: #soa[]Vec2(common_data.Q16)
Vec2_32 :: #soa[]Vec2(common_data.Q32)
