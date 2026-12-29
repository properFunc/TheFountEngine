# Save point — fixed-point multiplication

Zack wants a 2D game we can sell. He leads design and architecture. Grow the engine one playable need at a time.

**Verified** — Scalar, SIMD and matrix multiplication tests on Linux ARM64 with Odin dev-2026-12-nightly (0cb00f8).

**Library map** — [fount_math](fount_math/q32.odin) multiplies signed Q32.32 values. Exact products retain their raw value. Inexact products round to the adjacent even raw value before wrap, saturation or trap. `rounded_q32_product` exposes that result as an `i128` with 32 fractional bits. [Q16.16](fount_math/q16.odin) supports scalar and four-lane products with exact widening or rounding down before wrap, saturation or trap.

[Matrix multiplication](fount_math/matrix.odin) applies the scalar policy to every product and addition. Four-row Q16 wrap and saturation use SIMD. Run `odin test fount_math -o:speed`.

**Bench notes**
- [Request board](REQUESTS.md) for ideas to revisit with Zack.
- Start with [AGENTS.md](AGENTS.md). Zack likes a concrete tradeoff and the smallest check that settles it.
- From a library folder, use `odin test .` for tests. Use `odin run .` for a runnable demo.
- For hot loops, try `odin build . -build-mode:asm -o:speed` on the demo. Look for the package and procedure name across the emitted files.
