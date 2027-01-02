#version 450
layout(set=2,binding=0) uniform sampler2D surface;
layout(set=2,binding=1) uniform sampler2D glow;
layout(set=2,binding=2,std430) readonly buffer Frame { vec4 view; };
layout(set=2,binding=3,std430) readonly buffer Scene { vec4 light; };
layout(set=2,binding=4,std430) readonly buffer Material { vec4 finish; };
layout(location=0) in vec2 uv;
layout(location=0) out vec4 pixel;
void main() {
    float base = texture(surface, uv).r;
    float blue = base*finish.y;
#ifdef GLOSS
    blue += pow(max(0., 1.-abs(uv.x+uv.y-1.)), finish.w)*finish.z;
#endif
    pixel = vec4(vec3(base*finish.x, texture(glow, uv).r*light.x, blue)*view.z, 1.);
}
