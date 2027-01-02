#version 450
#extension GL_GOOGLE_include_directive : require
#include "pose2.glsl"

struct Pose { vec2 xy; uint turns; float depth; };
#ifdef SPRITE_TABLE
layout(set=0,binding=0,std430) readonly buffer Geometry { vec2 points[]; };
layout(set=0,binding=1,std430) readonly buffer Poses { Pose poses[]; };
#else
layout(set=0,binding=0,std430) readonly buffer Poses { Pose poses[]; };
#endif
layout(set=1,binding=0) uniform Camera { mat4 projection; };
#ifdef STABLE_UV
layout(location=0) flat out mat3 clipToLocal;
#else
layout(location=0) out vec2 uv;
#endif

#ifdef FITTED
layout(set=1,binding=1) uniform Outline { vec4 pairs[4]; };
#endif

void main() {
    Pose p = poses[gl_InstanceIndex];
#ifdef STABLE_UV
    vec2 uv;
#endif
#if defined(FITTED) || defined(SPRITE_TABLE)
    int lane = gl_VertexIndex % 3;
    int i = lane == 0 ? 0 : gl_VertexIndex / 3 + lane;
#ifdef SPRITE_TABLE
    uv = points[(p.turns >> 16) * 8u + uint(i)];
#else
    vec4 pair = pairs[i / 2];
    uv = (i & 1) == 0 ? pair.xy : pair.zw;
#endif
#else
    const vec2 corners[6] = vec2[](
        vec2(0,0), vec2(1,0), vec2(1,1),
        vec2(0,0), vec2(1,1), vec2(0,1)
    );
    uv = corners[gl_VertexIndex];
#endif
    float angle = pose2_angle(p.turns);
    vec2 xy = pose2_point(p.xy, angle, uv - 0.5);
#ifdef STABLE_UV
    vec2 axis = vec2(cos(angle), sin(angle));
    clipToLocal = inverse(mat3(
        (projection * vec4(axis, 0, 0)).xyw,
        (projection * vec4(-axis.y, axis.x, 0, 0)).xyw,
        (projection * vec4(p.xy, p.depth, 1)).xyw));
#endif
    gl_Position = projection * vec4(xy, p.depth, 1);
}
