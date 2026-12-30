# SoA sine and cosine

Run `odin run bench_trig -o:speed` from the project root.
Each batch reads 16,387 angles and writes separate sine and cosine arrays.
The benchmark warms the arrays, then reports the fastest of five runs of 64 batches in nanoseconds per pair.
The bit count is the signed input width for radians. The narrower samples cover −4 to just under 4 radians.
Angle16 samples use the full unsigned turn. The last column hashes both output arrays.

For assembly, run `odin build bench_trig -o:speed -out:/tmp/trig` and inspect the three `main::batch` loops with `objdump -d /tmp/trig`.
