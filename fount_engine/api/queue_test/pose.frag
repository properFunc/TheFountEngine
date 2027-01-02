#version 450
layout(location=0) in vec2 uv;
layout(location=0) out vec4 pixel;
void main() { pixel = vec4(uv, 0, 1); }
