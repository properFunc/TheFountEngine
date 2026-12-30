# Square edge force benchmark

Run from the project root on Linux ARM64 with Odin dev-2026-12-nightly (0cb00f8).

```sh
odin test bench_square -o:speed
sh bench_square/run.sh > bench_square/passes.csv
awk -f bench_square/summary.awk bench_square/passes.csv > bench_square/summary.csv
```

Each pass advances one million independent unit-mass squares of side two from rest in zero gravity. A world-space force acts at a varying point on the local right edge. The world lever arm determines torque. With inertia 2/3, one symplectic Euler step from rest moves the center by force times dt squared and turns by 1.5 times torque times dt squared in radians. The step lasts 1/64 second. No persistent velocity, collision detection or rendering is included.

All cases use 64-byte aligned SoA input, output and hit columns. Positions and direction components use Q32.32. A shared 1 MiB table maps 16-bit turns to Q32.32 directions. Pose2 looks up the initial heading and adds the turn. Rigid2 and Affine2 look up the incremental rotation and rotate one or two axes. All three quantize turns alike and use adjacent-even rounding. Table construction, setup, warmup and output checksums are outside timing. These results apply to this table-based implementation.

Each policy gets one warmup and 40 timed passes in rotating policy order. Overflow inputs cross the X position limit once per body. Overflowing trap rows count detections and continue with wrapped X. Three separate fatal checks expect SIGTRAP from the real trap path. Maxima are observed wall times.
