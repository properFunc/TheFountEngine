#version 450
layout(set=2,binding=0) uniform sampler2D surface;
layout(set=2,binding=1) uniform sampler2D glow;
layout(location=0) in vec2 uv;
layout(location=0) out vec4 pixel;
void main() {
    float base = texture(surface, uv).r;
    float light = texture(glow, uv).r;
    float gloss = pow(max(0., 1.-abs(uv.x+uv.y-1.)), 6.);
    pixel = vec4(base*.5, light*.6, base*.25+gloss*.7, 1.);
}
