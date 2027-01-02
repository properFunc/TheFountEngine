float pose2_angle(uint turns) {
    return float(turns & 65535u) * 0.0000958738;
}

vec2 pose2_point(vec2 center, float angle, vec2 local) {
    vec2 cs = vec2(cos(angle), sin(angle));
    return center + mat2(cs, vec2(-cs.y, cs.x)) * local;
}
