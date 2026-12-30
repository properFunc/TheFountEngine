# Orbit instance packing

Run from the project root on Linux ARM64 with Odin dev-2026-12-nightly (0cb00f8).

```sh
odin run bench_orbit -o:speed -define:GPU_PREP=true > bench_orbit/gpu_prep.csv
awk -f bench_orbit/gpu_summary.awk bench_orbit/gpu_prep.csv
```

The columns after the name give mean and maximum packing time, then mean and maximum combined orbit and packing time in milliseconds. Four trials rotate the order of the four layouts. Each trial resets the same 200,000 orbits after ten warmup frames, measures ten frames, then checks all final instance fields. Timing ends in CPU memory before SDL transfer or drawing.

Use a shared local mesh in slot 0 with FLOAT2 at location 0, pitch 8 and vertex input rate. Slot 1 uses instance input rate and instance_step_rate zero. Location 1 always holds FLOAT2 position at byte 0. Use the following additional attributes with [the vertex shader example](orbit.vert.hlsl).

| Source | Pitch | Location 2 at byte 8 | Location 3 at byte 16 | Shader define |
|---|---:|---|---|---|
| Pose2 | 12 | USHORT2 | — | COMPACT_POSE |
| Pose2Expanded or Rigid2 | 16 | FLOAT2 | — | none |
| Affine2 | 24 | FLOAT2 | FLOAT2 | AFFINE |

Use unnormalized angle units. Upload camera center and reciprocal half-width and half-height as four floats in vertex uniform slot 0. Set the instance count to the number of packed records. The example assumes local X faces forward. Large worlds may need camera subtraction before conversion to float.

See SDL's [vertex formats](https://wiki.libsdl.org/SDL3/SDL_GPUVertexElementFormat), [buffer descriptions](https://wiki.libsdl.org/SDL3/SDL_GPUVertexBufferDescription) and [shader conventions](https://wiki.libsdl.org/SDL3/SDL_CreateGPUShader).
