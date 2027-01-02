#version 450
#extension GL_GOOGLE_include_directive : require
#ifdef NO_SAMPLE
#include "../../shaders/pose2_uv.glsl"
layout(set=3,binding=0) uniform Viewport { vec2 size; };
#else
layout(set=2,binding=0) uniform sampler2D sprite;
layout(location=0) flat in vec4 transform;
#endif
layout(location=0) out vec4 pixel;
void main() {
#ifdef NO_SAMPLE
    pixel = vec4(pose2_uv(size), 0.5, 0.25);
#else
    vec2 delta = gl_FragCoord.xy - transform.xy;
    vec2 uv = 0.5 + transform.zw * delta.x + vec2(transform.w, -transform.z) * delta.y;
    vec4 color = texture(sprite, uv);
    pixel = vec4(color.rgb, 0.25 * color.a);
#endif
}
