# Rendering review with Zack

Parts 1–4, 5.1 and 5.2 are complete. Part 5.3 covers pipeline binding and draw execution. Pause here for Zack. Walk through one part at a time, show the application code beside the engine code, explain the cost and ownership, then pause for questions. Wait for Zack to move on.

**Cleanup for the next agent** — As soon as you finish all nine parts with Zack, move any lasting decisions into the relevant guides, remove the recap link from [SAVEPOINT.md](SAVEPOINT.md) and delete this temporary file.

## Remaining review — Parts 5–9

Check off each part after reviewing it with Zack.

- [ ] **Part 5 — Render passes, pipeline binding and draw submission.** Trace a pass and identify redundant state changes.
- [ ] **Part 6 — Texture binding and materials.** Show how draws share a pipeline while changing textures and samplers. Discuss what a material should own.
- [ ] **Part 7 — Camera and projection.** Connect the perspective matrix to frame dimensions, camera space and the frustum used for culling.
- [ ] **Part 8 — Depth, sorting and batching.** Keep depth on the sprite renderer and preserve Pose2. Review which draws can be batched while preserving transparent order.
- [ ] **Part 9 — Frame submission and resource lifetime.** Trace submission, presentation, reuse and cleanup, including failed frames and resources still in use by the GPU.

## Camera work before Part 7

Review the [engine camera and Pose2 path](README.md#camera-and-pose2) with Zack. World draws take the frame projection. A custom matrix with no frustum passes all poses through CPU visibility.

## Part 5 implementation

**5.3 render scopes** — [Context API](README.md#render-scopes). The [Vulkan test](fount_engine/api/queue_test/render_context_test.odin) changes the frame target and live uniforms while replaying startup and cached work between dynamic submissions. Typed apps register ordered subscriptions. Use `end()` or `end(pack)` for scoped uploads.

**5.1 follow-up** — [Shader comparisons](fount_engine/api/queue_test/probe_test.odin) on the ASTC fixture. Run the final [fixture command](fount_engine/api/queue_test/tools/README.md) with `-define:SPRITE_PROBE=true` and change the sample count to 100. To time the GPU use the temporary timestamp library described below with `/tmp/measure51.py` instead of the three-mode parser. Ten warmup rounds, five rotating modes, three runs. Median render pass cost in percent of 90 Hz on Adreno 660.

| Scene | Stable | No sampling | Interpolated | Blend off | CPU UV |
| --- | ---: | ---: | ---: | ---: | ---: |
| 100 at 135 px | 5.64 | 5.49 | 5.30 | 5.65 | 5.39 |
| 400 at 135 px | 13.31 | 13.31 | 9.39 | 13.31 | 13.31 |
| 100 at 320 px rotated | 15.81 | 15.81 | 10.54 | 15.82 | 15.80 |

Interpolation changed up to two channel steps compared with stable fitted draws. Removing sampling or blending changes the image intentionally. CPU UV assumes a symmetric projection with square pixels. CPU 6 packing medians for 400 instances rose from 3.39 to 7.34 µs and payload doubled to 32 bytes. Extra math and uploads bought little GPU time. Keep stable UVs available where exact comparisons matter. Hardware interpolation is standard. Use `-define:SPRITE_STABLE_UV=true` for exact readback in the normal sprite tests. The probe keeps its stable reference.

**5.1 complete** — [GPU geometry table](README.md#gpu-sprite-geometry) uploads once and packs a geometry ID beside Angle16. Mixed-length fans, prepared execution, bad IDs and quad fallback passed on Adreno. The 100-texture benchmark now compares quad, uniform fit and indexed table in that order. Table timings were 5.64–5.74%, 13.34–13.35% and 15.83% in the three ASTC scenes below. This saves outline pushes and enables mixed shapes per draw. Uniform fits remain slightly faster for a single shape per draw. Expired rings and splashes exit early. All seven Adreno readbacks matched before and after.

**5.1 ASTC** — [Rebuild the compressed fixture](fount_engine/api/queue_test/tools/README.md). Arm astcenc 5.2.0, 100 synthetic constant-color RGBA sprites, 1080×1080 down to 135×135, 65.7 MiB of 6×6 LDR blocks. All fitted and automatic readbacks matched compressed quads exactly. Two Turnip Adreno 660 runs with 102 rounds each gave these median render costs as a percentage of 90 Hz.

| Scene | ASTC quad | ASTC fitted |
| --- | ---: | ---: |
| 100 at 135 px | 7.20 | 5.37 |
| 400 at 135 px | 20.72 | 13.31–13.32 |
| 100 at 320 px rotated 23° | 25.21–25.22 | 15.80 |

Block scanning took about 7 ms at import. Rebuilding 100 outlines from cached bounds took 2.66 µs. Check detailed color artwork before choosing a shipping block size.

**5.1 GPU checkpoint** — [Mixed test](fount_engine/api/queue_test/mix_test.odin) uses 100 unique 1080×1080 R8 masks at 1920×1080 on Turnip Adreno 660. Each of 100 draws has one or four instances. [Stable UVs and mip-aware bounds](README.md#fitted-sprites-and-camera-lists) passed exact readback for the rotated overlap, stacked layers and original circles. No tolerance or cutoff change needed.

Run `adreno-run sh fount_engine/api/queue_test/run.sh -o:speed -define:SPRITE_SAMPLES=102 -define:SPRITE_MIX=true -define:SPRITE_RGBA=true`. RGBA checks CPU bounds only. Add `-define:SPRITE_MIP=0` for the base-level control. Omit both MIX and RGBA flags for circles and diamonds. Tests report CPU recording for mixed sprites and submit through idle for circles. For local Vulkan render timestamps, add `-define:ODIN_TEST_NAMES=queue_test.sprite_cost -keep-executable -out:/tmp/mixed` to the mixed command and run `adreno-run env SDL_VULKAN_LIBRARY=/tmp/sprite-clock.so /tmp/mixed > /tmp/mixed.log 2>&1` then `python3 /tmp/mixreport.py /tmp/mixed.log`. Those temporary tools assume one pass per submit, nine warmups and 102 rotating rounds.

| GPU median as % of 90 Hz | Base quad | Base fitted | Mips quad | Mips fitted |
| --- | ---: | ---: | ---: | ---: |
| 100 at 135 px | 49.81 | 26.49 | 7.22 | 5.36 |
| 400 at 135 px | 103.48 | 47.20 | 20.74 | 12.36 |
| 100 at 320 px rotated 23° | 52.32 | 28.97 | 25.24 | 14.62 |

100 outlines from precomputed bounds took about 3 µs. Raw image scanning still takes milliseconds. No asset file format chosen. The four-deep case already instances per texture. The base and mip table above predates the indexed path.

**5.3 pipeline binding and draw execution** — [Packed buffer prefixes](fount_engine/api/prepared.odin) now retain higher slots. The alternating two-slot and one-slot CPU benchmark fell from 14.42 to 13.03 µs for 400 draws. Keep [pipeline comparison at execution](fount_engine/api/pass.odin). Moving it to packing saved about 7 µs of CPU recording in a repeated blur test but showed no consistent through-idle gain.

**5.2 stage descriptions** — The [shared frame queue](README.md#shared-frame-queue) collects ordered graphics callbacks. It borrows stable payloads until recording completes.

**5.1 reference** — [Prepared lists](README.md#prepare-stable-passes) snapshot structure, sort and pack at load or rebuild time. Uniform payloads and GPU buffers stay live. The typed Program derives camera binding and optional grouping from shader and pipeline declarations. Shader counts reflect at load. Camera lists and up to eight fitted sprite points are covered by the Vulkan camera test. The gloss test compares static and changing data.

Review [deferred rendering](README.md#deferred-rendering). Block layout and draw order are independent.

Use [draw, render and execute](README.md#deferred-rendering) for the application walkthrough. Gloss uses write_batches to turn per-stage templates into instanced draws with owned offsets.

The [gloss benchmark](fount_engine/api/queue_test/panels_test.odin) isolates per-draw uniform push cost on software Vulkan. [batch_blocks](fount_engine/api/group.odin) emits one instanced draw per template in a reorderable span. Separate spans preserve pass and ordering boundaries.

[Four resource scopes](README.md#shared-resources-and-uniforms) allow vertex and fragment shaders to share streams. Scene and material changes are explicit. The tile test packs placement into a single block and skips repeated uniform values. Material ownership is still open for Part 6.

The Vulkan tile test exercised one grouped upload, compute and four draws. Alternating pipelines dropped from four binds to two. Window presentation remains unverified.

## Decisions through Part 4

1. **Declarations.** The app owns explicitly numbered, consecutive pipeline and target enums in ascending order. Keep handles together and creation descriptions separate. Creation order and draw order serve different purposes.
2. **Loading.** Typed submission uses an opaque graphics handle. Shared shaders are created on first use and released after their last pipeline. Failed batches roll back. Samplers use intent-based options such as `.Smooth` and `.Clamp`.
3. **Frame setup.** Typed hooks receive the game pointer directly. Resize remains explicit. Preserve the [unchanged-size fast path](fount_sdl/HowTo.md#automatic-resize-goal) when automating resize, and track successful replacement per target set.
4. **Visibility and uploads.** Stable compaction writes directly into mapped transfer memory. An [explicit upload group](fount_sdl/HowTo.md#group-buffer-uploads) shares one lazily opened copy pass. [write_count](fount_engine/api/uploads.odin) accepts one through four typed inputs. Use a shared struct for larger signatures. The extra phantom adapter increased compiler work and was dropped.
