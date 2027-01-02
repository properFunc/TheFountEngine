package camera

// Symmetric perspective in camera space, positive depth points forward
Frustum :: struct {
	half_span_at_unit_depth: [2]f32,
	near, far: f32,
}

// Leave the frustum empty for projections without symmetric culling bounds
Camera :: struct {
	projection: matrix[4, 4]f32,
	frustum: Frustum,
}

perspective :: proc "contextless" (
	width, height: u32, vertical_span: f32 = 1, min_aspect: f32 = 0.8,
	near: f32 = 0.1, far: f32 = 20,
) -> Camera {
	assert_contextless(width > 0 && height > 0)
	assert_contextless(vertical_span > 0 && min_aspect > 0 && near > 0 && far > near)

	aspect := f32(width) / f32(height)
	span := [2]f32{aspect, 1} * vertical_span / min(1, aspect * (1 / min_aspect))
	q := far / (far - near)
	return {
		projection = {
			2 / span.x, 0,          0, 0,
			0,          2 / span.y, 0, 0,
			0,          0,          q, -near * q,
			0,          0,          1, 0,
		},
		frustum = {span * 0.5, near, far},
	}
}
