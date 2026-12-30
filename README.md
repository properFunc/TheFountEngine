# The Fount Engine

A 2D game engine in Odin, growing one small library at a time alongside the game that uses it.

The Odin toolchain has been tested on Linux ARM64. fount_math provides signed [Q32.32](fount_math/common/q32.odin) and scalar and four-lane [Q16.16](fount_math/common/q16.odin) multiplication.

See [the save point](SAVEPOINT.md) for current work and [the project guide](AGENTS.md) for development conventions.

Licensed under [Apache 2.0](LICENSE).

## Fixed-point matrices

Use [fount_math](fount_math/common/matrix.odin) with Odin matrices. The built-in `*` multiplies raw integers without restoring the fixed-point scale.

```odin
import m "fount_math/common"

transform :: proc(a: matrix[2,3]m.Q16, b: matrix[3,2]m.Q16) -> matrix[2,2]m.Q16 {
	return m.matrix_mul_sat(a, b)
}
```

Both inputs must use the same format, Q16 or Q32. Each output keeps that format. Each dot product rounds each multiplication using the scalar rule and adds terms in order. Choose `matrix_mul_sat`, `matrix_mul_wrap` or `matrix_mul_trap` for overflow on both products and running sums. Saturation or a trap can occur before later terms cancel.

Run `odin test fount_math/common -o:speed` from the project root.

## 2D transforms

Import `fount_math/common` for fixed-point arithmetic and `fount_math/transforms` for poses and geometry. Transform calls now take a final rounding argument. Use `.default_rule` for the earlier behavior.

```odin
import t "fount_math/transforms"

hitbox :: proc() -> t.Vec2(t.Q32) {
	one :: 1 << 32
	player := t.Pose2(t.Q32){10 * one, 20 * one, t.Quarter_Turn}
	pose := t.expand_pose(player)
	tip := t.Vec2(t.Q32){2 * one, 0}
	return t.transform2(pose, tip, .point, .sat, .nearest_even)
}
```

The tip lands at (10, 22). Use `.vector` for forces to skip translation. Expand a compact pose once and reuse its direction across points. Zero angles face right. For raw rigid and affine values, set the direction or diagonal to fixed-point one for identity.

| Single value | SoA slice | Bytes per row before column padding |
|---|---|---:|
| Vec2(Q16) or Vec2(Q32) | Vec2_16 or Vec2_32 | 8 or 16 |
| Pose2(Q16) or Pose2(Q32) | Pose2_16 or Pose2_32 | 10 or 18 |
| Rigid2(Q16) or Rigid2(Q32) | Rigid2_16 or Rigid2_32 | 16 or 32 |
| Rigid2_Mixed | Rigid2_Mixed_Batch | 24 |
| Affine2(Q16) or Affine2(Q32) | Affine2_16 or Affine2_32 | 24 or 48 |

```odin
poses := make_soa_aligned(t.Pose2_32, 1024, 64)
defer delete(poses)
poses[0] = {0, 0, t.Quarter_Turn}
poses.z[0] += t.Quarter_Turn
```

The caller owns the original allocation. Each column shares the row count. Use `advance_angles(poses.z, deltas)` for unsigned wrapping turns. A full turn is 65536 steps. Expansion uses a 2 KiB table of 256 first-octant directions baked into read-only memory and a quadratic integer rotation of at most 16 ticks. Cross-platform bit identity has not been verified.

Use `compose_pose` for compact poses and `compose2` for direction or affine transforms. Pass one transform or one per input to `transform2_batch`. Source and destination can be identical or disjoint.

Each coordinate uses [common.dot2_add](fount_math/common/dot2_add.odin) and rounds once after translation, then applies `.sat`, `.trap` or `.wrap`. Choose `.floor`, `.nearest_even` for nearest with ties to even, or `.adjacent_even` for the even neighbor of any inexact result. The default rule uses floor for Q16 outputs and adjacent even for Q32 outputs.

Run `odin test fount_math/transforms -o:speed` and `odin run bench_angles -o:speed` from the project root.
