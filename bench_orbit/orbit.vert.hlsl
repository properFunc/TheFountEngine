cbuffer Camera : register(b0, space1) {
    float2 cameraCenter;
    float2 inverseHalfExtent;
};

struct Vertex {
    float2 localPosition : TEXCOORD0;
    float2 position : TEXCOORD1;
#if defined(COMPACT_POSE)
    uint2 angleFlags : TEXCOORD2;
#else
    float2 axisX : TEXCOORD2;
#if defined(AFFINE)
    float2 axisY : TEXCOORD3;
#endif
#endif
};

float4 main(Vertex vertex) : SV_Position {
#if defined(COMPACT_POSE)
    float2 axisX;
    // The compact stream stores one turn in 65536 unsigned steps
    sincos(float(vertex.angleFlags.x) * (6.28318530718 / 65536.0), axisX.y, axisX.x);
#else
    float2 axisX = vertex.axisX;
#endif
#if defined(AFFINE)
    float2 axisY = vertex.axisY;
#else
    float2 axisY = float2(-axisX.y, axisX.x);
#endif
    float2 offset = vertex.localPosition.x * axisX + vertex.localPosition.y * axisY;
    float2 clip = (vertex.position - cameraCenter + offset) * inverseHalfExtent;
    return float4(clip, 0.0, 1.0);
}
