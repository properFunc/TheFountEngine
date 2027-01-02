// Match STABLE_UV in the vertex shader and a full SDL viewport
layout(location=0) flat in mat3 clipToLocal;

vec2 pose2_uv(vec2 size) {
    vec2 ndc = (gl_FragCoord.xy / size - 0.5) * vec2(2, -2);
    vec3 local = clipToLocal * vec3(ndc, 1);
    return local.xy / local.z + 0.5;
}
