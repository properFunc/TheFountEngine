#version 450
#extension GL_GOOGLE_include_directive : require
layout(set=2,binding=0) uniform sampler2D mask;
#ifdef STABLE_UV
#include "../../shaders/pose2_uv.glsl"
layout(set=3,binding=0) uniform Viewport { vec2 size; };
#else
layout(location=0) in vec2 uv;
#endif
layout(location=0) out vec4 pixel;
void main() {
#ifdef STABLE_UV
    vec2 uv = pose2_uv(size);
#endif
    vec4 sampleColor = texture(mask, uv);
#ifdef RGBA
    pixel = vec4(sampleColor.rgb, 0.25 * sampleColor.a);
#else
    pixel = vec4(1, 0.5, 0.25, 0.25 * sampleColor.r);
#endif
}
