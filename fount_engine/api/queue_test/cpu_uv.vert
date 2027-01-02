#version 450
#extension GL_GOOGLE_include_directive : require
#include "../../shaders/pose2.glsl"

struct Pose { vec2 xy; uint turns; float depth; vec2 center; vec2 dx; };
layout(set=0,binding=0,std430) readonly buffer Geometry { vec2 points[]; };
layout(set=0,binding=1,std430) readonly buffer Poses { Pose poses[]; };
layout(set=1,binding=0) uniform Camera { mat4 projection; };
layout(location=0) flat out vec4 transform;

void main() {
    Pose p = poses[gl_InstanceIndex];
    int lane = gl_VertexIndex % 3;
    int i = lane == 0 ? 0 : gl_VertexIndex / 3 + lane;
    vec2 uv = points[(p.turns >> 16) * 8u + uint(i)];
    vec2 xy = pose2_point(p.xy, pose2_angle(p.turns), uv - 0.5);
    gl_Position = projection * vec4(xy, p.depth, 1);
    transform = vec4(p.center, p.dx);
}
