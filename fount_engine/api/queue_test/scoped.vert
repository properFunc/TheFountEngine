#version 450
layout(set=1,binding=0) uniform Panel { uint first; };
layout(set=0,binding=0,std430) readonly buffer Frame { vec4 view; };
layout(set=0,binding=1,std430) readonly buffer Panels { uint panels[]; };
layout(location=0) out vec2 uv;
void main() {
    const vec2 corners[6] = vec2[](vec2(0,0),vec2(1,0),vec2(0,1),vec2(0,1),vec2(1,0),vec2(1,1));
    uv = corners[gl_VertexIndex];
    uint index = panels[first + gl_InstanceIndex];
    vec2 cell = vec2(index%16, index/16);
    gl_Position = vec4((cell+uv)*view.xy-1., 0., 1.);
}
