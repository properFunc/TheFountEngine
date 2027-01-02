#version 450
layout(set=0,binding=0,std430) readonly buffer Result { vec4 colors[]; };
layout(set=1,binding=0) uniform Placement { uint first; float x; };
layout(location=0) out vec4 color;
void main() {
    vec4 tile = colors[first+gl_InstanceIndex];
    vec2 p = vec2(gl_VertexIndex == 1 ? 1 : 0, gl_VertexIndex == 2 ? 2 : 0);
    gl_Position = vec4(p.x + x - 1, 1 - p.y, 0, 1);
    color = vec4(tile.rgb, 1);
}
