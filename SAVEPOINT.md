# Save point — fixed-point multiplication

Zack wants a 2D game we can sell. He leads design and architecture. Grow the engine one playable need at a time.

**Verified** — Scalar, SIMD and matrix multiplication tests on Linux ARM64 with Odin dev-2026-12-nightly (0cb00f8).

**Library map** — [fount_math](fount_math/common/q32.odin) multiplies signed Q32.32 values. Exact products retain their raw value. Inexact products round to the adjacent even raw value before wrap, saturation or trap. `rounded_q32_product` exposes that result as an `i128` with 32 fractional bits. [Q16.16](fount_math/common/q16.odin) supports scalar and four-lane products with exact widening or rounding down before wrap, saturation or trap.

[Matrix multiplication](fount_math/common/matrix.odin) applies the scalar policy to every product and addition. [Q16](fount_math/common/matrix_16.odin) and [Q32](fount_math/common/matrix_32.odin) have separate implementations. Four-row Q16 wrap and saturation use SIMD. Run `odin test fount_math/common -o:speed`.

[2D transforms](fount_math/transforms/transform2.odin) use SoA batches and round once per output before applying overflow policy. See [hitbox_and_direction](fount_math/transforms/transform2_test.odin) for a parent and child pose applied to two points. Run `odin test fount_math/transforms -o:speed`. See [examples](README.md#2d-transforms) for compact turns, mixed precision and rounding.

[Angle16](fount_math/transforms/angles.odin) uses a 2 KiB read-only midpoint table and quadratic rotation for paired sine and cosine. The full-turn test checks every tick against the scalar functions and a reference checksum.

**Bench notes**
- [Orbit GPU preparation](bench_orbit/GPU.md) compares CPU packing for four instance layouts. GPU transfer and shader execution remain unmeasured.
- [Orbit benchmark](bench_orbit/orbit.odin) — `odin run bench_orbit -o:speed` advances 200,000 inward-facing bodies around (1, 2) for ten frames after ten warmup frames. [Initial timings](bench_orbit/initial.csv) used `-define:WARMUP_FRAMES=1`. [Warmed timings](bench_orbit/frames.csv) use the default. Both CSVs report nanoseconds.
- [Square edge forces](bench_square/README.md) compares aligned SoA Rigid2, Affine2 and Pose2 over 40 passes of one million squares. Overflowing trap timings count detections.
- [Angle updates](bench_angles/main.odin) — `odin run bench_angles -o:speed` compares automatic and explicit SIMD. The plain loop won on Linux ARM64 with two eight-lane adds per iteration.
- [Q32 saturation](bench_saturation/main.odin) — `odin run bench_saturation -o:speed` compares per-term saturation with signed carry tracking and final saturation. The latter preserves cancellation and changes results.
- Sustained run with 40 batches of one million multiplies per case — `odin run bench_saturation -o:speed -define:SAT_COUNT=1000000 -define:SAT_PASSES=40`
- [Q32 scalar benchmarks](bench_winograd/main.odin) — run `odin run bench_winograd -o:speed` for sizes 4, 6 and 8. Classical wide won on ARM64. Wide variants check i128 sums and round once per dot product, changing trap behavior. Winograd also checks Q32 input sums.
- [Request board](REQUESTS.md) for ideas to revisit with Zack.
- Start with [AGENTS.md](AGENTS.md). Zack likes a concrete tradeoff and the smallest check that settles it.
- From a library folder, use `odin test .` for tests. Use `odin run .` for a runnable demo.
- For hot loops, try `odin build . -build-mode:asm -o:speed` on the demo. Look for the package and procedure name across the emitted files.
