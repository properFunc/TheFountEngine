package buffers_data

import transforms "fount:fount_math/transforms/data"

// std430 layout for vec2 position, low 16 bits of uint angle, float depth
Pose_Instance :: struct {
	pose: transforms.Pose2(f32),
	depth: f32,
}

#assert(size_of(Pose_Instance) == 16)
#assert(offset_of(Pose_Instance, depth) == 12)
#assert(offset_of(transforms.Pose2(f32), z) == 8)
