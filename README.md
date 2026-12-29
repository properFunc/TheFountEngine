# The Fount Engine

A 2D game engine in Odin, growing one small library at a time alongside the game that uses it.

The Odin toolchain has been tested on Linux ARM64. fount_math provides signed [Q32.32](fount_math/q32.odin) and scalar and four-lane [Q16.16](fount_math/q16.odin) multiplication.

See [the save point](SAVEPOINT.md) for current work and [the project guide](AGENTS.md) for development conventions.

Licensed under [Apache 2.0](LICENSE).

## Fixed-point matrices

Use [fount_math](fount_math/matrix.odin) with Odin matrices. The built-in `*` multiplies raw integers without restoring the fixed-point scale.

```odin
import m "fount_math"

transform :: proc(a: matrix[2,3]m.Q16, b: matrix[3,2]m.Q16) -> matrix[2,2]m.Q16 {
	return m.matrix_mul_sat(a, b)
}
```

Both inputs must use the same format, Q16 or Q32. Each output keeps that format. Each dot product rounds each multiplication using the scalar rule and adds terms in order. Choose `matrix_mul_sat`, `matrix_mul_wrap` or `matrix_mul_trap` for overflow on both products and running sums. Saturation or a trap can occur before later terms cancel.

Run `odin test fount_math -o:speed` from the project root.
