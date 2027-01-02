#version 450
layout(set=1,binding=0) uniform Panel { uint index; };
layout(location=0) out vec2 uv;
void main() {
    const vec2 corners[6] = vec2[](vec2(0,0),vec2(1,0),vec2(0,1),vec2(0,1),vec2(1,0),vec2(1,1));
    uv = corners[gl_VertexIndex];
    vec2 cell = vec2(index%16, index/16);
    gl_Position = vec4((cell+uv)/8.-1., 0., 1.);
}
