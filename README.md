# The Fount Engine

A 2D game engine in Odin, growing one small library at a time alongside the game that uses it.

## Design principle

**The game describes what must happen. Fount builds and optimizes the work within those constraints.**

Design Fount’s APIs so programmers can state their requirements directly and leave the bookkeeping to the engine. Descriptions can change at runtime. An optimization is valid only if it preserves the observable behavior the game requires.

For example, a game can require a reflection to include the character and a water shader to sample that reflection. Fount can choose when to render the reflection as long as the shader sees the right image. The game owns the shader that gives the water its look.

Where the algorithm itself defines the game, keep it in the programmer’s hands. Give programmers direct access to the data and room to write and optimize their own shaders, physics and gameplay code. A movement system might ask Fount to run at a fixed rate while the game controls every step of a jump.

## Getting started

The Odin toolchain has been tested on Linux ARM64. fount_math provides signed [Q32.32](fount_math/common/q32.odin) and scalar and four-lane [Q16.16](fount_math/common/q16.odin) multiplication.

See [the save point](SAVEPOINT.md) for current work and [the project guide](AGENTS.md) for development conventions.

Licensed under [Apache 2.0](LICENSE).

Run commands from the repository root. Register it with `-collection:fount="$PWD"` so imports across libraries and sibling packages use paths like `"fount:fount_sdl"`. Keep imports inside a package tree relative, such as `"data"`.

## App and engine responsibilities

Keep game and demo decisions in the app, including input bindings, UI hit areas and gameplay rules. The engine provides the events and operations the app needs to make those decisions. If an operation is missing, expose it through the engine API and keep the choice of when to use it in the app.
Apply this rule to existing code too. Move every app-specific decision still hardcoded in the engine into the owning app, adding the necessary engine API as part of each migration.

For example, the app decides whether a tap requests quit. The engine reports the tap and handles orderly shutdown.

## File-local subscriptions

The [starter app](boot/main.odin) owns a typed [subscription table](fount_engine/api/subscriptions.odin). Add a file in the same package to register a system. For example, with a `lives: int` field in `Game` the file can set the initial count.

```odin
package main

import fount "fount:fount_engine/api"

@(init)
init_player :: proc "contextless" () {
    fount.subscribe(&systems.start, start_player, order = 10)
}

start_player :: proc() {
    fount.startup(Game).game.lives = 3
}
```

Call `subscribe` once per callback inside `@(init)`. The phase list determines the callback signature. Each registration has its own optional order, defaulting to zero. Each phase runs in ascending order with ties in registration order. Choose distinct orders for dependencies across files. Desktop Odin runs initializers automatically. The freestanding [Android entry](fount_engine/api/android.odin) starts and cleans up the app object's Odin runtime around launch.

Once the device exists, each session runs `start()` then `graphics_start()` before the first tick. Both startup callbacks borrow `fount.startup(Game)` for the call. Only graphics startup receives a device and format there. Set `failed = true` on that context to stop startup and enter shutdown.

A typed app requires a subscription table. Physics receives the game and tick duration. Subscribed graphics callbacks are zero-argument procedures using [render scopes](#render-scopes). Keep the table alive and unchanged while running, then call `release_subscriptions` after the last session.

## Local demos

Git ignores `demos/` entirely. For a new app, copy the [launcher](boot/main.odin) to a fresh folder under `demos/`. Desktop builds from source. Android links the launcher against the engine archive.

Set `App_Hooks.primary_down` to a game-owned boolean to receive first-finger or left-button state through shutdown. This replaces the Android corner quit gesture for that app.

## App rendering

Follow [How to render with Fount and SDL](fount_sdl/HowTo.md) for a complete desktop and Android example. Declare full, half or quarter resolution per target, then call `resize_targets` before recording passes. A changed set needs fresh contents and bindings.

Use [App_Hooks(Game)](fount_engine/api/hooks.odin) to associate callbacks with a game instance. Pass the initialized table to `fount.run_app(&hooks)`. Keep the game alive and the hooks at a stable address for the entire call. The engine owns the plan slots in the hooks during execution. The raw Hooks entry remains available for ABI callers. Graphics startup receives an opaque graphics handle and swapchain format. The engine calls shutdown even on partial load failure, before destroying the device. Fixed physics receives seconds per tick. Each [graphics update](fount_engine/frame.odin) borrows the acquired target and command buffer until return. End all passes in the callback. The engine submits and presents.

Create [graphics pipelines](fount_sdl/pipeline/pipeline.odin) in the `graphics_start` callback. This example assumes an empty handle array stored in the app and a vertex shader that generates its own triangle.

```odin
shaders := [?]fount.Shader{
    {code = #load("triangle.vert.spv")},
    {code = #load("triangle.frag.spv")},
}
Pipeline_ID :: enum u16 {Triangle = 0}
specs := [Pipeline_ID]fount.Pipeline{
    .Triangle = {vertex = 0, fragment = 1, color = format},
}
if !fount.create_pipelines(&app.handles, {gfx, shaders[:], &specs}) { return false }
```

The pipeline vertex and fragment slots determine shader stages. Pipeline creation checks the matching SPIR-V entry point once per referenced shader. Use validated SPIR-V with entry point `main` and matching [SDL resource counts and descriptor sets](https://wiki.libsdl.org/SDL3/SDL_CreateGPUShader). The engine reads descriptions in ID order, creates each referenced shader on first use and releases it after its last pipeline. A failed batch rolls back its handles. On success the app owns the handles in description order. Call `fount.release(gfx, &app.handles)` at scope end. Bind texture and sampler pairs at draw time. Multiple draws can use the same pipeline with different textures.

The Android launcher and hooks use the C ABI. Pipeline creation and release use Odin's `contextless` convention and shared slice layouts. Build both sides with the same compiler and target. The [pose instance](fount_sdl/buffers/data/pose.odin) has a 16-byte stride.

Leave graphics resource counts zero for [load-time reflection](fount_sdl/pipeline/reflect.odin). Use validated, single-entry SPIR-V with combined samplers and dense SDL descriptor bindings from zero. The scanner handles individual blocks and images, including arrays inside a storage block. For layouts outside this subset, specifying any count selects manual counts for the whole shader. Include every resource except the engine camera uniform. Compute keeps its separate read/write declarations.

Typed draws default to one triangle. For fixed geometry, set `vertices=6` once on a six-vertex shader. Override with an explicit vertex count on any draw, including zero to skip. Shader code alone cannot tell the engine how many invocations you intend.

For typed submission, store `[Pipeline_ID]fount.Program` in place of raw handles. Declare `camera=true` on a vertex shader that takes the projection. The program supplies the camera and places an extra `vertex` argument in the remaining slot. `reorderable=true` lets the engine group a draw by its program key. Keep it off for overlapping alpha or UI. An explicit group takes precedence. The 255 nonzero sort keys can be shared across tables or wrap in large tables. A key never substitutes for a pipeline handle. Rebuild the app, engine and SDL backend together after the Shader and Frame layout changes.

### Render scopes

[Graphics startup and updates](fount_engine/api/render_context.odin) use the same zero-argument callback form. A scope borrows the current game and queue through Odin’s calling context. For example, register this callback on `graphics_start` for an overlay program that draws to the current frame. Startup passes run first, so use an update subscription instead when the overlay must follow other draws.

```odin
draw_panel :: proc() {
    fount.start()
    defer fount.end()
    g := fount.state(Game)
    fount.draw_program(g.panel, {fragment = fount.uniform(&g.tint)})
}
```

- **Startup** packs all `graphics_start` descriptions once before the first tick. The example reads the current tint and resolves the frame target every presentation. No frame exists during startup.
- **Update** queues dynamic work by default. Use `frame()`, `camera()` or `state(Game)` inside a scope. Select a pass with `target(image, options)`, then queue a draw with `draw_program(program, inputs)` or `draw_program(description)`. Inputs are optional. The default target clears the frame. Use `target(nil, {load=.LOAD})` to preserve earlier color. `compute` closes the current draw group.
- **Cached update** uses `if !fount.build(changed) { return }` before describing work. The first call builds a retained plan. Later calls replay it at this callback’s position unless `changed` requests a rebuild. Schedule the deferred end and update live values before the guard. Rebuild when handles, counts or structure change, including after resize. Each cached callback owns one plan and creates an ordering boundary. Skipping the callback’s `build` call skips its replay.

Use `defer fount.end()` immediately after `start()`. Ordinary scopes may run consecutively. Nesting, missing starts and returning from a callback with an open scope are errors. The engine can check the callback boundary, not arbitrary inner block exits. Call `fail()` to abandon a frame after a recoverable error.

**Data lifetime** — `create(T)` and `reserve(T, n)` return zeroed queue storage or nil on failure. Dynamic storage lives through recording. Plan storage lives until rebuild or session release. Draws borrow uniform bytes, so keep them alive and stable through execution. Use game-owned values for live uniforms and never retain pointers into a returning callback’s stack.

**Custom data** — `provide(items[:])` borrows a typed slice within the scope. `get(T)` returns the most recently provided slice of T or nil. Supply multiple values of one type as one slice. A custom packer uses `get(input, T)`. For a direct upload, call `upload(&stream, records[:])` and finish with `end()`. For custom packing, declare `upload(&stream)` before the build guard and use `defer fount.end(pack)`. Both paths borrow one destination per update scope, map at exit and return success from `end`. Keep records live through that call. Clear dirty flags only on success. Cached replay still runs the upload.

Call `cancel()` and return with the deferred end in place. End returns false, skips the upload and drops this scope’s commands. Cancelled rebuilds retry next time. Cancelled replays retain the plan. Queue scratch lasts until reset. Changes to game state and earlier uploads remain.

**Frame information** — During updates, `frame()`, `camera()`, `projection()`, `resolution()` and `frame_viewport()` expose the current frame and selected camera. `time()` accumulates graphics loop seconds, `delta()` gives the last graphics interval and `frame_index()` counts acquired frames from zero. `interpolation()` gives the physics blend factor used by `interpolate(previous, current)`. Rebuild engine and app together after the Frame layout change.

**Pass settings** — Before the first draw, `viewport({x, y, width, height})` maps the pass to a pixel region. `clear_color(rgba)` clears the entire attachment. `resolve(destination)` resolves the current multisample target into a matching single sample texture at pass end and allows discarding the source. `visible(center, half_size)` takes camera space XYZ vectors. `use_camera(index)` supplies the default camera to program draws and packers. `culling(false)` gives packers an `unculled` flag to pass to `Pose2_Batch`. Custom packers control their own selection.

**Clipping and depth** — `clip({x,y,w,h})` intersects the current clip in target pixels. Pair each call with `end_clip()` in the same pass. Empty intersections skip draws. For offscreen targets, supply `target(image, {extent={width,height}})` so restoring the outer clip uses the image dimensions. Otherwise the engine assumes frame dimensions. `drawing_region()` returns the viewport, target extent or full frame in that order. `preserve(image)` loads existing color. `depth(image)` clears depth to one and stores the result. Use `depth(image, {preserve=true, discard_after=true})` to reuse depth for this pass only.

**Bindings** — Supply handle slices with `provide(images[:])` and `provide(buffers[:])`. Use `texture(index)` and `buffer(index)` to retrieve them. The next draw consumes explicit bindings. Fill texture slots from zero without gaps. Buffer scopes use Frame, Scene, Material, Instance order per shader stage. Use `indirect(buffer, index)` to take the next draw’s counts from a tightly packed array of GPU draw commands. The default index is zero. Alternatively supply the complete texture slice or resource set in the draw inputs.

```odin
fount.bind(0, fount.Texture_Binding{fount.texture(0), g.sampler})
fount.bind(.Scene, fount.Storage_Binding{fount.buffer(0), {.Vertex}})
fount.draw_program(g.pipelines[.Scene])
```

**Transfers** — `copy_texture(source, destination)` copies equal-sized 2D regions between distinct compatible textures. `blit(source, destination)` scales with linear filtering and preserves surrounding pixels. Both take `Texture_Region` values with texture, x, y, w and h, and keep their position between passes. For a partial buffer upload, follow `upload(&stream, records[:])` with `update(changes)` before the build guard. Keep the full records and sorted disjoint half-open ranges live through end. The first upload initializes the whole buffer. Later updates keep its handle stable for cached draws.

**Visibility** — `project(position)` converts camera space to upper-left pixel coordinates and normalized depth. `unproject(pixel)` reverses it. Both return a value and a success flag and optionally accept a region. Check containment separately. `cull(boxes)` accepts bounds directly. Use `cull(items, bounds_for_item)` for custom types or `filter(items, keep)` for arbitrary selection. These preserve input order and can return a borrowed slice. Keep the source alive while using the result. Use them during description building. Dynamic selection on cached replay belongs in the packer.

[Plan replay](fount_engine/api/render_plans.odin) retains the existing queue, planner, binding pools and prepared execution. A retained plan starts with a 2 KiB page. `run_app` releases plans automatically. Manual callers of `start_session` or subscribed `record_graphics` must call `release_render_plans(&hooks)` before discarding the hooks. Never copy live hooks. The [offscreen test](fount_engine/api/queue_test/render_context_test.odin) checks startup replay, dynamic ordering, live uniforms, custom packing and invalidation.

### Shared frame queue

[Graphics subscriptions](#file-local-subscriptions) describe work in order. All callbacks finish before draw execution. The engine packs retained plans at startup or rebuild time.

```odin
draw_overlay :: proc() {
    fount.start()
    defer fount.end()
    g := fount.state(Game)
    fount.preserve()
    fount.draw_program(g.overlay, {fragment=fount.uniform(&g.tint)})
}
```

Call `target` to start a pass. Consecutive draws share the pass until a new target, compute operation, transfer or scope boundary. Use `preserve()` to draw over existing frame contents.

[Frame storage](fount_engine/api/frame_queue.odin) starts with a lazy 16 KiB page and grows by adding pages. `create` and `reserve` return zeroed, aligned space. Reserve callback-local uniforms, texture binding arrays, resource sets and camera lists here or use persistent app memory. Draw fields borrow these references through recording. A pointer into a returning callback's stack is unsafe. The queue leaves GPU resource ownership with the app.

The queue builds one ordered list of draw pointers across subscriber blocks. The planner sorts pointers within reorderable spans and only reserves scratch for out-of-order groups. [Packing](fount_engine/api/prepared.odin) reads each ordered draw once, writing commands and binding changes together. Uniform references, texture bindings and buffer handles have separate contiguous pools. Each starts at eight entries on first use and doubles until the request fits. Growth can move a pool, so only publish slices after packing. The queue reuses capacity until shutdown. Standalone prepared lists own their pools until release. Uniform payloads stay in place. A failed contributor stops collection and discards queued descriptions. The queue rewinds on return from recording, before the engine submits the command buffer. It retains pages until shutdown. Uploads already recorded on the command buffer follow the engine's normal submission rule.

Run `odin test fount_engine/api -collection:fount="$PWD" -o:speed -define:BENCH_QUEUE=true -define:ODIN_TEST_NAMES=fount_api.frame_pack_cost` to time collection, planning, packing and reset without GPU recording.

For mixed records in a mapped `u32` stream, use `stream_records(words, T)` to borrow a typed slice until upload. Only whole records fit. Each type must match the shader layout, occupy whole words and require at most four-byte alignment. Pass the filled prefix to `words_used(records[:count])` to advance the word offset without copying.

### Deferred rendering

Describe draws in logical order with [draw and render](fount_engine/api/describe.odin). [Execute](fount_engine/api/execute.odin) records the passes. The engine submits after the graphics callback returns.

```odin
count := fount.write_count(frame, &instances, pack_visible, game) or_return
return fount.execute(frame, {
    fount.render(frame.target, {
        fount.draw(pipeline, 6, u32(count), storage=instances.buffer,
                   textures={{atlas, sampler}}, world=true),
    }),
})
```

- `draw(pipeline, vertices)` describes one instance. An explicit zero skips the draw. Supply every shader input. Use `vertex` and `vertex1` for vertex slots zero and one.
- `render` clears color and optional depth and stores both. Choose `.LOAD` to preserve previous contents or `.DONT_CARE` for a full overwrite. Raw `Stage` literals use SDL's zero value `.LOAD`. Raw `Draw` literals require an instance count.
- Keep arrays, bindings and uniform data alive through execution. The planner reorders the stage list in place. Rebuild it each frame. Default stack scratch covers 256 draws per execution. For more, pass one scratch integer per draw including skipped draws.
- Zero group pins a draw or stage. Leave transparent draws and UI pinned. Assign nonzero keys only to interchangeable draws, using the same key for the same pipeline and material. Each uninterrupted run sorts stably by key. Equal keys retain submission order.
- For a short stage list, nonzero keys request ascending order. A stage can pass an adjacent stage only if neither writes an attachment or buffer the other uses.
- For a GPU-generated draw count, set `Resources.indirect` to an SDL buffer with `.INDIRECT` usage and `indirect_offset` to the four-byte-aligned byte offset of one complete `SDL_GPUIndirectDrawCommand`. Keep the draw description at one instance with positive vertices and batching disabled. The GPU record supplies the actual counts. The planner tracks the indirect buffer even when no shader reads it.
- Compute stages use one dispatch each, with optional read-only input, a distinct writable output and optional uniform slot zero. Create the output with compute write and graphics storage read usage to feed a vertex shader. Give the consumer that buffer as `storage`. The planner sees the dependency from the shared handle.

For many interchangeable sources, [write_batches](fount_engine/api/group.odin) maps the stream, groups each stage's blocks, replaces its templates with active draws and uploads the combined prefix once.

```odin
stages := [?]fount.Stage{
    fount.render(frame.target, {
        fount.draw(matte, 6, textures=layers),
        fount.draw(gloss, 6, textures=layers),
    }),
}
fount.write_batches(frame, &panels, stages[:], {blocks[:]}) or_return
return fount.execute(frame, stages[:])
```

Provide one block slice per stage. A block's group indexes its draw template, including zero. Each stage needs its own writable templates. Rebuild them after success or failure. The engine supplies the stream unless the template specifies vertex storage. The [vertex shader](fount_engine/api/queue_test/instanced.vert) adds the batch offset in vertex slot zero to the instance index. Draws own their offsets. Default scratch covers 256 blocks per stage. For more, pass one integer per block in the largest stage.

Use separate spans around ordering barriers. Leave overlapping transparent draws ordered. Use `batch_blocks` for manual placement into a mapped slice, or `upload_blocks` for packing without generating draws. Both `write_count` and `write_batches` accept a frame for a single upload or an [upload group](fount_sdl/HowTo.md#group-buffer-uploads) for several.

The [Vulkan test](fount_engine/api/queue_test/gpu_test.odin) packs two blocks, swaps color channels in compute and draws two tiles. The shared glow test also exercises [shared resources and uniforms](#shared-resources-and-uniforms). Run `sh fount_engine/api/queue_test/run.sh` with glslangValidator and spirv-val installed. Run `odin test fount_engine/api -collection:fount="$PWD" -o:speed -define:BENCH_QUEUE=true` to time grouping and planning.

The [shared glow test](fount_engine/api/queue_test/panels_test.odin) compares every pixel against immediate recording. Run `sh fount_engine/api/queue_test/run.sh -o:speed -define:PANEL_SAMPLES=201` for median percentages of a 90 FPS frame. Recording includes preparation and upload commands. Submission, idle wait and total are timed separately. Readback runs outside timing. Idle wait includes driver work and is not a hardware timestamp.

- `Streamed` and `Batched` use the same storage and shaders. Batching reduces 256 draws to four across two passes. `Batched_Joined` explicitly puts both producers in one pass.
- `Vulkan_Base` and `Vulkan_Repush` both draw 256 times with identical first-instance offsets. Only the latter repeats the same uniform for every panel. Nonzero first-instance behavior is specific to this Vulkan probe. Engine draws keep it zero.

### Prepare stable passes

Keep changing draw lists on the ordinary frame path. For a stable background, tile layer or compute and render sequence, call [prepare](fount_engine/api/prepared.odin) at load time. Run it again when adding resources or replacing handles. Give the app one zero-initialized `fount.Prepared` field per independently rebuilt list.

```odin
// Load or rebuild
fount.prepare(&game.background, {
    fount.render(nil, {
        fount.draw(game.sky, 3, fragment=fount.uniform(&game.tint)),
    }),
}) or_return

// Graphics
fount.execute(frame, &game.background) or_return

// Shutdown
fount.release(&game.background)
```

A pinned render stage with a nil target in a prepared list uses the current frame target. A later pass writing over that background should use `.LOAD`. Within each list the planner respects pinned draws and declared hazards. Separate executions stay in call order.

Preparation sorts copies, packs commands, unifies direct and scoped buffer bindings, and records texture and buffer changes. It allocates CPU storage through SDL. Replay uses no new plan allocations or sorting. Failed preparation keeps the last valid plan. Rebuild outside execution and release the plan before retiring its resources.

- The app can discard input descriptions after preparation. Keep GPU resources and the addresses of uniform payloads alive. Update their contents between executions. The camera is taken from the current frame.
- Rebuild when counts, order, uniform addresses or sizes, resource bindings or offscreen targets change. Use ordinary draws for dynamic visibility. Keep stable instance data on its own stream so unrelated uploads cannot overwrite it.
- [The Vulkan test](fount_engine/api/queue_test/gpu_test.odin) changes uniform values between executions. [The panel test](fount_engine/api/queue_test/panels_test.odin) compares dynamic packing, resident instances with frame updates, and fully static replay. Run `sh fount_engine/api/queue_test/run.sh -o:speed -define:PANEL_SAMPLES=301 -define:SCOPE_ONLY=true` for the focused comparison.

### Shared resources and uniforms

[Resources](fount_engine/api/scopes.odin) borrows up to four graphics storage buffers. The app owns the streams. Frame holds view data, scene holds lighting, material holds surface properties and instance holds individual records. Choose the scopes independently for each shader.

```odin
resources := fount.Resources{
    buffers={.Frame=view.buffer, .Scene=light.buffer,
             .Material=finish.buffer, .Instance=panels.buffer},
    vertex={.Frame,.Instance},
    fragment={.Frame,.Scene,.Material},
}
```

Set `resources=&resources` on each draw. Selected buffers occupy consecutive storage slots in scope order. The [vertex shader](fount_engine/api/queue_test/scoped.vert) reads frame and instance at bindings 0 and 1. The [fragment shader](fount_engine/api/queue_test/scoped.frag) reads frame, scene and material at bindings 2 through 4 after two samplers. Match shader buffer counts and std430 layouts. Leave `storage` empty when selecting vertex scopes. The planner tracks compute writes against either stage's reads.

Use `write_scope(&uploads, &light, &value, changed)` in an upload group. The first write uploads even with `changed=false`. Mark subsequent edits explicitly. Submit recorded updates before relying on reuse. Keep filling variable instance counts directly in mapped memory.

For small values that change together, pass one std140-compatible struct to `uniform` and declare one matching shader block, as in [Placement](fount_engine/api/queue_test/tile.vert). Keep all borrowed values immutable through `execute`. The recorder skips identical bytes per shader stage and slot across that call. A new execution starts fresh. Separate shader slots require separate pushes.

### Immediate rendering

[Pass helpers](fount_engine/api/pass.odin) record directly into the current frame in call order. Use ordinary Odin conditions to skip work. This example assumes the vertex shader reads an instance buffer and a camera uniform.

```odin
pass := fount.begin_pass(frame, frame.target)
defer fount.end_pass(&pass)

fount.vertex_uniform(&pass, &camera)
fount.draw(&pass, pipeline, 6, visible_count,
           storage = instances.buffer, textures = {{atlas, sampler}})
```

End each pass before starting another. Use an explicit `end_pass` mid-procedure or `defer` at the last pass in a scope. Draws with zero instances or vertices do nothing. Pipeline changes bind on demand. Supplied fragment texture pairs and vertex storage start at slot zero. Bind the resources each shader needs. If mixing raw SDL with these helpers, leave pipeline binding to `draw` so its cached handle stays valid.

Color defaults to clear and store. Use `.DONT_CARE` for a full overwrite and `.LOAD` to preserve previous contents of an offscreen target. Depth is optional. Offscreen attachments can cycle on overwrite. A loaded attachment always keeps its backing store.

Cache static lighting, depth and blur targets until a resize or projection change. Apply animated tint in the final pass to reuse those pixels.

### Camera and Pose2

The engine builds a [perspective camera](fount_engine/camera/camera.odin) from the acquired frame dimensions before calling graphics. Positive Z points forward. The near and far planes are 0.1 and 20. At unit depth the default view is one unit high, expanding vertically on narrow displays to keep at least 0.8 units of width.

For centered unit quads, load [pose2.vert](fount_engine/shaders/pose2.vert) with one storage buffer and one vertex uniform. The fragment shader receives UV at location zero. Use a graphics storage stream of `[N]fount.Pose_Instance` and a `#soa[]fount.Pose_Instance` slice.

```odin
quads := fount.draw_pose2(frame, pipeline, &stream, poses[:]) or_return
return fount.execute(frame, {fount.render(frame.target, {quads})})
```

[draw_pose2](fount_engine/api/pose2.odin) maps and uploads the stream once. Keep it unchanged through execution. Capacity must cover the source slice. Optional `previous_x` and `previous_y` columns interpolate independently at frame time. Depth and Angle16 use current values. Rotation and translation happen in the vertex shader. The CPU keeps source order and uses the half diagonal for conservative culling. Custom geometry can use `pack_pose2` with its own bounds and record writer.

### Fitted sprites and camera lists

For a centered sprite with transparent edges, compile the same vertex shader with `-DFITTED` and declare `camera=true`. At asset load, use the single-channel alpha plane of the sprite, one byte per texel in row order.

```odin
game.shape = fount.fit_sprite(alpha, width, height) or_return
```

[fit_sprite](fount_engine/api/outline.odin) bounds every nonzero texel along X, Y and both diagonals. It pads for base-level linear filtering with clamped edges. The convex fan uses up to eight points and six triangles. Empty sprites skip the draw. Keep the quad for repeating UVs, expanded outlines, wider filter footprints or fragment effects outside that mask. The fitted variant takes the UV pairs in vertex uniform slot one. Keep the shape alive through replay and rebuild if the vertex count changes.

```odin
frame.cameras = game.views[:]
sprites := fount.draw_pose2(frame, game.sprite, &game.stream, poses[:],
    camera=1, outline=&game.shape, textures={{game.image, game.sampler}}) or_return
```

For large assets, run `sprite_bounds(pixels, width, height, max_mip)` once during import. It reads either R8 or the alpha channel of RGBA8 and returns 40 bytes of bounds per image. Keep those bounds with the asset and call `sprite_outline(bounds)` to build the fan without reading pixels again. Bounds are trusted engine data. No on-disk format is defined. Rebuild them if alpha or the maximum mip changes.

For the [1080p test](fount_engine/api/queue_test/mix_test.odin), `max_mip=3` reduces 1080 to 135 in three halvings. Pass the same value to `sprite_bounds`, `texture_r8` and `sampler` with smooth clamped sampling. Both dimensions must be divisible by 2 raised to that level. The bounds include the coarsest reduction block and linear filter radius. The default level is zero. Mip generation adds startup work and texture memory.

Hardware UV interpolation is standard for quads, fitted fans and GPU geometry tables. The vertex shader writes a `vec2` at location zero. The fragment shader samples it directly without a viewport uniform. The [sprite test](fount_engine/api/queue_test/sprite_test.odin) allows a maximum difference of two 8-bit channel steps across triangulations in the tested fixtures.

For exact comparisons, run the fixture with `-define:SPRITE_STABLE_UV=true`. This sets zero tolerance. Compile both example shader stages with `-DSTABLE_UV` to select that path. Include [pose2_uv.glsl](fount_engine/shaders/pose2_uv.glsl) in the fragment shader and call `pose2_uv(size)` with the full SDL viewport size in pixels. See [sprite.frag](fount_engine/api/queue_test/sprite.frag). This path uses a flat inverse transform and requires a nonsingular projected sprite plane.

The fitter scans eight alpha bytes at a time on wide rows and stores the smallest fan triangle's UV area. For fitted draws, `draw_pose2` estimates its projected area for the smallest visible instance during packing. Below `min_triangle_pixels=4` square pixels, the whole batch uses the full quad through the same fitted shader. Zero disables the limit. The threshold is a tuning choice. Even a quad can have smaller triangles when the sprite itself is tiny. No sprite is discarded by this rule.

Use the actual viewport dimensions in `frame.width` and `frame.height`, including for offscreen targets. The estimate is before clipping. Projections with W varying across a sprite use a quad. A prepared draw keeps its chosen geometry until repacked and prepared again. Reevaluate after a zoom or depth change if it can cross the threshold.

An empty list uses `frame.camera`. A bound list replaces it with up to 256 zero-based choices. The default index is zero. Ordinary world draws and `Pose2_Batch` accept the same index. Prepared lists retain indices, so swap projections or replace the borrowed list before execution. The recorder pushes a matrix when the uniform changes. This is CPU selection, with no shader array. Refresh any camera-dependent visibility data when changing views. Separate culled lists need separate live storage.

To change the camera, assign `frame.camera = fount.perspective(frame.width, frame.height, vertical_span=2)` or replace it with `fount.Camera{projection=my_matrix}` at the start of graphics. An empty frustum disables CPU rejection for custom projections. Keep the camera fixed from packing through execution. Hand-built frames must supply their own camera for world draws.

For raw handles, `world=true` supplies the matrix at vertex uniform slot zero, or slot one when `write_batches` reserves zero for a record offset. Screen passes leave it off. The [Vulkan camera test](fount_engine/api/queue_test/camera_test.odin) checks a quarter turn and a projection swap. Rebuild both sides of the Android ABI when updating the shared Frame layout.

### GPU sprite geometry

Use the [sprite table](fount_engine/api/sprite_table.odin) when instances in one draw need different outlines with the same texture bindings. Compile [pose2.vert](fount_engine/shaders/pose2.vert) with `-DSPRITE_TABLE` and declare `camera=true`. Add `-DSTABLE_UV` for the stable fragment path above. For a single shared outline, `draw_pose2` remains simpler and measured slightly faster on Adreno 660.

```odin
// Upload the 100 shapes at load
if !fount.create_sprite_table(&game.table, gfx, &shapes) { return false }

// One geometry index per source pose, before visibility compaction
bindings: fount.Resources
d := fount.draw_sprites(frame, game.pipeline, &game.instances, &game.table, &bindings,
    {poses=poses[:], half_size={0.707107,0.707107}}, ids[:], textures=textures[:]) or_return
return fount.execute(frame, {fount.render(nil, {d})})
```

The table copies eight UV points per entry at load. IDs are zero-based `u16` values. The last slot is reserved for automatic quad fallback, allowing 65,535 source outlines. The CPU retains the vertex count and minimum triangle area for each. Each visible instance selects its own geometry during packing. Empty outlines are skipped and shorter fans use degenerate triangles up to the longest fan in the draw.

Use a graphics storage stream of `[capacity]fount.Sprite_Instance`. Each record is 16 bytes with XY, a low 16-bit angle and high 16-bit ID in one word, then depth. Vertex storage slots zero and one hold the material table and instance stream. Keep separate bindings for each draw through execution or preparation. A prepared draw captures the buffers and counts. Keep both buffers alive through replay, then call `release_stream` and `release_sprite_table`. See [mixed geometry and camera readback](fount_engine/api/queue_test/camera_test.odin).

### Compressed sprites

[ASTC_6x6](fount_engine/api/astc.odin) borrows raw LDR block slices in descending mip size, without file headers. Each 6×6 block takes 16 bytes. Use dimensions divisible by the last mip's reduction factor and supply each complete level including partial edge blocks. Use linear or sRGB according to the RGB encoding.

```odin
image := fount.ASTC_6x6{width, height, levels, true}
bounds := fount.astc_bounds(image) or_return
game.shape = fount.sprite_outline(bounds)
game.image = fount.texture_astc(gfx, image, &scratch)
game.sampler = fount.sampler(gfx, .Smooth, .Clamp, u32(len(levels)-1))
```

Cache the bounds with the compressed asset. The builder skips canonical zero-alpha constant UNORM blocks, treats all others as occupied and includes the linear filtering footprint of every mip. Varied RGB in transparent areas can loosen the fit. Repeat addressing and wider filters require a quad. The caller owns the slices until analysis and upload return. Upload needs idle scratch space for the complete chain. Check both handles for nil and release successful allocations with the normal texture and sampler helpers. Unsupported devices return nil from texture creation and need a different asset variant. See the [100-texture fixture](fount_engine/api/queue_test/tools/README.md).

### Visibility and draw order

[Frustum](fount_engine/api/visibility.odin) uses camera-space XY and positive forward depth. For a symmetric perspective projection, the half span at unit depth is the reciprocal of each projection scale. Pass conservative axis-aligned half extents including rotation, interpolation and any shader expansion. A volume crossing the view boundary stays visible.

Walk a preordered list from front to end, appending survivors to preserve its order. For transparent sprites keep far-to-near order, including the existing order of equal-depth sprites. If ordering changes each frame, cull into source indices first, sort those with a stable tie-breaker and then gather the instances. Keep shader identity independent of the packed slot.

```odin
dst := fount.map_stream(&sprites)
if dst == nil { return false }
count := 0
for i in draw_order {
    if !fount.visible(view, centers[i], half_sizes[i], depths[i]) { continue }
    dst[count] = instances[i]
    count += 1
}
if !fount.upload_count(&sprites, frame.cmd, count) { return false }
```

Size the stream for the maximum survivors. Draw only `u32(count)` instances. Depth testing still handles overlapping fragments.

### Streaming GPU buffers

For multiple streams, [group independent writes](fount_sdl/HowTo.md#group-buffer-uploads) to share one copy pass. The manual mapping API below remains available.

Declare the whole payload and its usage once. The [typed API](fount_engine/api/stream.odin) derives the byte count and mapped pointer type at compile time. The [buffer code](fount_sdl/buffers/buffers.odin) owns the SDL allocation pair, cycling and copy pass.

```odin
indices: fount.Stream([6]u32, {.INDEX})
if !fount.create_stream(&indices, gfx) { return false }
defer fount.release_stream(&indices)

dst := fount.map_stream(&indices)
if dst == nil { return false }
dst^ = {0, 1, 2, 2, 3, 0}
if !fount.upload_stream(&indices, cmd) { return false }
```

Keep one owner through the last draw. For a persistent stream, create in load and release in shutdown. Map once per replacement, write the full payload and upload outside a render pass. Upload invalidates the pointer and records a copy on the supplied command buffer. Bind `indices.buffer` in subsequent draws. Release discards any unfinished mapping. GPU-visible field layout remains the shader author's responsibility.

Use `upload_count` to replace only the leading elements of an array stream. Zero unmaps without copying. An invalid count leaves the mapping open. A short upload discards the tail, so initialize the full array again before using deltas.

After one full upload, array streams can submit sorted, disjoint half-open element ranges. The mapped memory is write-only. Write each changed element at its original index.

```odin
dst := fount.map_stream(&indices)
if dst == nil { return false }
dst[1], dst[4] = 2, 3
if !fount.upload_delta(&indices, cmd, {{1, 2}, {4, 5}}) { return false }
```

Only changed ranges cross from CPU to GPU. The first partial upload allocates a second GPU buffer. The GPU copies the gaps from the previous buffer and the handles swap. Bind the current `indices.buffer` after uploading. Submit commands in recording order. Empty lists unmap without copying. Invalid ranges leave the mapping open for correction. Prefer full uploads when most elements change.

Run `SDL_VIDEODRIVER=offscreen odin test fount_engine/api -collection:fount="$PWD"` with a Vulkan driver for the readback test.

## Boot

Run `odin run boot -collection:fount="$PWD"` on desktop. Both the desktop entry point and Android’s `SDL_main` enter [run_app](fount_engine/main.odin). It prepares the app, opens the window and creates a Vulkan GPU device for SPIR-V shaders. Startup returns 1 for window failure or 2 if device creation or claiming the window fails. App loading failure returns 3 and a failed frame returns 4. On shutdown the engine releases the window from the device, destroys the device and closes the window. Boot then polls events and calls `before_scene_load` until ready. Keep each pass short so close requests can get through. The app records the menu scene and calls `after_scene_load` before starting the control loop clock.

Try `odin run boot -collection:fount="$PWD" -define:FOUNT_SPLASH_MS=2000` for a two-second blank loading phase. The default proceeds immediately. Save lookup, menu content and splash drawing are still open.

## SDL window

[Window](fount_sdl/window/window.odin) owns SDL video startup and teardown. [Events](fount_sdl/events/events.odin) polls or waits on the queue and posts quit requests. Each package has a `data/` package. The reserved packages are `resources` for RIDs and SoA storage and `sorting` for draw order.

[fount_sdl](fount_sdl/sdl.odin) uses Odin's `vendor:sdl3` bindings and a native SDL3 library. Run `odin run fount_sdl/test -collection:fount="$PWD"` on a desktop with Vulkan support. The [window test](fount_sdl/test/test.odin) waits without drawing. Click, tap or close the window to exit.

The main thread owns one window. Pair a successful `open` with `defer close(window)`. Calling `quit()` queues a quit event and returns whether SDL accepted it. Leave the loop on `.QUIT` so deferred cleanup runs.

## Control loop

Run `odin test fount_systems/control_loop -collection:fount="$PWD"`. Register callbacks before starting the [loop](fount_systems/control_loop/control_loop.odin). The caller owns the loop and calls `destroy` after it stops.

Physics targets 90 Hz. Each callback advances one tick using the same [Q16.16 step](fount_systems/control_loop/data/timing.odin). The loop wakes for whichever deadline comes first. If presentation blocks across several physics deadlines, all due ticks run individually before update. Only the fractional interval remains for interpolation.

Pass a presentation target from 1 through 65536 Hz to `main_loop` or use the default of 200 Hz. Sustained overload can delay presentation. The loop has no multiplayer disconnect policy or global rate negotiation.

[Callbacks](fount_systems/control_loop/subscriptions.odin) run in ascending order with ties in registration order. Update can skip two frames and receives the accumulated seconds on its next call. Graphics gets its own elapsed seconds and a physics interpolation fraction capped at one. Toggle requests take effect after graphics. The last request wins for every matching registration.

Use `loop.frame_index` for presentation and the full [Tick](fount_systems/control_loop/data/tick.odin) for rollback and subtraction. During the loop, `loop.tick` starts at −1. Compact tick numbers wrap at 1000. Use `tick_near` only within 499 ticks of a known reference.

## Android

The [Android entry point](boot/main.odin) opens a blank window. Tap the top-right fifth of both axes to quit. The app releases the window on the main thread.

[Application](fount_android/application/window.odin) owns window and event handling. [Controls](fount_android/controls/touch.odin) recognizes gestures and tests tap areas. UI is reserved for Android system interfaces. Each package keeps its types in its own `data/` package.

The boot path passes polled events to `android.translate`. For blocking input, keep one [Touch](fount_android/controls/data/touch.odin) per window and pass it to `application.wait_event`. Positions run from (0, 0) at the top left to (1, 1) at the bottom right. The first finger owns the gesture. Movement of at least 1% on either axis starts a drag. Read `start` and `position` on `.Drag` and `.Drag_End`. A smaller movement emits `.Tap` on release regardless of duration. Focus loss or touch cancellation emits `.Cancel`.

The [build](fount_android/build.sh) registers the repository root as the `fount` collection. It packs engine boot and its dependencies, Android input and SDL wrappers into `libfount.a`. The launcher provides `SDL_main` in `app.o` and calls `fount_run` or `fount_run_app`, which returns zero on success. The linker combines both into `libmain.so`. SDL3 stays shared.

The [Android bindings](fount_android/api/bindings.odin) and SDL wrappers use Odin’s `contextless` convention. Build all objects with the same Odin version, target and shared type definitions. The caller owns the touch state. The library borrows its pointer during `wait_event`, which returns the event and success flag by value. SDL3 calls and `SDL_main` use the C ABI. Close the opaque window handle once on the opening thread.

Run `odin test fount_android -collection:fount="$PWD"` for gesture checks. On the phone, run `sh fount_android/build.sh` to build and verify `fount_android/out/FountWindow.apk` for ARM64. Each successful build overwrites `/sdcard/Download/FountWindow.apk` and verifies the copy. The script uses the local SDL3 files, Android tools and debug key in `/public/.local/share/gpu-probes/apk`. Set `FOUNT_ANDROID_TOOLS` to override that directory with an absolute path.

## Fixed-point arithmetic

Q16 narrowing rounds down. Q32 preserves exact products and rounds inexact products to the adjacent even raw value. Use `rounded_q32_product` for the result before narrowing to 64 bits. Both formats support wrapping, saturation and trapping.

## Fixed-point matrices

Use [fount_math](fount_math/common/matrix.odin) with Odin matrices. The built-in `*` multiplies raw integers without restoring the fixed-point scale.

```odin
import m "fount_math/common"
import fixed "fount_math/common/data"

transform :: proc(a: matrix[2,3]fixed.Q16, b: matrix[3,2]fixed.Q16) -> matrix[2,2]fixed.Q16 {
	return m.matrix_mul_sat(a, b)
}
```

Both inputs must use the same format, Q16 or Q32. Each output keeps that format. Each dot product rounds each multiplication using the scalar rule and adds terms in order. Choose `matrix_mul_sat`, `matrix_mul_wrap` or `matrix_mul_trap` for overflow on both products and running sums. Saturation or a trap can occur before later terms cancel.

Run `odin test fount_math/common -o:speed` from the project root.

## 2D transforms

Import `fount_math/common` for fixed-point arithmetic and `fount_math/transforms` for poses and geometry. Import the corresponding data packages for [scalar types](fount_math/common/data/fixed.odin) and [geometry](fount_math/transforms/data/transform2_data.odin).

```odin
import t "fount_math/transforms"
import fixed "fount_math/common/data"
import geometry "fount_math/transforms/data"

hitbox :: proc() -> geometry.Vec2(fixed.Q32) {
	one :: 1 << 32
	player := geometry.Pose2(fixed.Q32){10 * one, 20 * one, geometry.Quarter_Turn}
	pose := t.expand_pose(player)
	tip := geometry.Vec2(fixed.Q32){2 * one, 0}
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
poses := make_soa_aligned(geometry.Pose2_32, 1024, 64)
defer delete(poses)
poses[0] = {0, 0, geometry.Quarter_Turn}
poses.z[0] += geometry.Quarter_Turn
```

The caller owns the original allocation. Each column shares the row count. Use `advance_angles(poses.z, deltas)` for unsigned wrapping turns. A full turn is 65536 steps. Expansion uses a 2 KiB table of 256 first-octant directions baked into read-only memory and a quadratic integer rotation of at most 16 ticks. Cross-platform bit identity has not been verified.

Use `compose_pose` for compact poses and `compose2` for direction or affine transforms. Pass one transform or one per input to `transform2_batch`. Source and destination can be identical or disjoint.

Each coordinate uses `common.dot2_add` for [Q16](fount_math/common/q16.odin) or [Q32](fount_math/common/q32.odin) and rounds once after translation, then applies `.sat`, `.trap` or `.wrap`. Choose `.floor`, `.nearest_even` for nearest with ties to even, or `.adjacent_even` for the even neighbor of any inexact result. The default rule uses floor for Q16 outputs and adjacent even for Q32 outputs.

Run `odin test fount_math/transforms -collection:fount="$PWD" -o:speed` and `odin run bench_angles -collection:fount="$PWD" -o:speed` from the project root.

## Benchmarks

- [Orbit GPU preparation](bench_orbit/GPU.md) compares CPU packing for four instance layouts. GPU transfer and shader execution remain unmeasured.
- [Orbit benchmark](bench_orbit/orbit.odin) — `odin run bench_orbit -collection:fount="$PWD" -o:speed` advances 200,000 inward-facing bodies around (1, 2) for ten frames after ten warmup frames. [Initial timings](bench_orbit/initial.csv) used `-define:WARMUP_FRAMES=1`. [Warmed timings](bench_orbit/frames.csv) use the default. Both CSVs report nanoseconds.
- [Square edge forces](bench_square/README.md) compares aligned SoA Rigid2, Affine2 and Pose2 over 40 passes of one million squares. Overflowing trap timings count detections.
- [Angle updates](bench_angles/main.odin) — `odin run bench_angles -collection:fount="$PWD" -o:speed` compares automatic and explicit SIMD. The plain loop won on Linux ARM64 with two eight-lane adds per iteration.
- [Q32 saturation](bench_saturation/main.odin) — `odin run bench_saturation -collection:fount="$PWD" -o:speed` compares per-term saturation with signed carry tracking and final saturation. The latter preserves cancellation and changes results.
- Sustained run with 40 batches of one million multiplies per case — `odin run bench_saturation -collection:fount="$PWD" -o:speed -define:SAT_COUNT=1000000 -define:SAT_PASSES=40`
- [Q32 scalar benchmarks](bench_winograd/main.odin) — run `odin run bench_winograd -collection:fount="$PWD" -o:speed` for sizes 4, 6 and 8. Classical wide won on ARM64. Wide variants check i128 sums and round once per dot product, changing trap behavior. Winograd also checks Q32 input sums.
- [Trigonometry](bench_trig/README.md) compares batches of paired sine and cosine outputs.
