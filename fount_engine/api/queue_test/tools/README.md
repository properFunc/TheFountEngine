# ASTC sprite fixture

[pack_astc.cpp](pack_astc.cpp) colors the 100 synthetic masks, averages alpha for each smaller mip and encodes linear RGBA with Arm's fastest LDR preset. Each sprite has one solid RGB color even in transparent areas. Detailed artwork can leave fewer constant blocks. The raw block stream is a benchmark fixture with no header.

Build [Arm astcenc 5.2.0](https://github.com/ARM-software/astc-encoder/tree/5.2.0) separately. The commands below assume its NEON static library is in an ARM64 build directory named `arm` and `ASTCENC` points to its source root. Run from the engine repository on a device with ASTC 6×6 sampling. On the local Adreno host use `adreno-run sh` for both shell invocations.

```sh
dir=fount_engine/api/queue_test
sh "$dir/run.sh" -o:speed -define:SPRITE_MIX=true -define:SPRITE_SAMPLES=3 -define:SPRITE_EXPORT=/tmp/sprites.r8
g++ -O2 -I"$ASTCENC/Source" "$dir/tools/pack_astc.cpp" "$ASTCENC/arm/Source/libastcenc-neon-static.a" -o /tmp/pack_astc
/tmp/pack_astc </tmp/sprites.r8 >/tmp/mix.astcblocks
sh "$dir/run.sh" -o:speed -define:SPRITE_MIX=true -define:SPRITE_SAMPLES=102 -define:SPRITE_ASTC=/tmp/mix.astcblocks
```

The optional host tool links astcenc under [Apache 2.0](https://github.com/ARM-software/astc-encoder/blob/5.2.0/LICENSE.txt). Commercial use is permitted. If redistributing that tool with the library, include the license and applicable notices, retain required attribution and mark modified third-party files. The engine ships no encoder code.
