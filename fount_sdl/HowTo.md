# How to render with Fount and SDL

Draw a triangle into a half-resolution texture, then scale it to the window. The triangle is static, so only the first frame and a resize need a draw pass. Every presented frame still needs a copy to its current swapchain image.

| Decision | Owner |
|---|---|
| Number of image slots | Odin derives fixed storage from `Target_ID` |
| Format, scale and pipeline choice | The app declares them together |
| Physical dimensions, allocation and replacement | Fount checks the acquired frame when you call `resize_targets` |
| Draw order and whether cached pixels are still useful | The app uses ordinary conditions |
| Command submission and presentation | Fount after the graphics callback |

## Run a small app

From the repository root, create `demos/half_size/` and put the following three files there. Git ignores local demos. Use Odin with SDL3, Vulkan and the GLSL and SPIR-V tools.

### triangle.vert

```glsl
#version 450
void main() {
    vec2 p[3] = vec2[](vec2(-0.7,-0.6), vec2(0.7,-0.6), vec2(0,0.7));
    gl_Position = vec4(p[gl_VertexIndex], 0, 1);
}
```

### triangle.frag

```glsl
#version 450
layout(location=0) out vec4 color;
void main() {
    color = vec4(0.12, 0.85, 0.62, 1);
}
```

### main.odin

```odin
package main

import fount "fount:fount_engine/api"


Pipeline_ID :: enum u16 {Triangle = 0}

Target_ID :: enum u16 {Scene = 0}
Layout :: [Target_ID]fount.Target{
    .Scene = {.R8G8B8A8_UNORM, .Half},
}

Game :: struct {
    targets: fount.Targets(Target_ID),
    pipelines: [Pipeline_ID]fount.Program,
}

systems: fount.Subscriptions(Game)

@(init)
register :: proc "contextless" () {
    fount.subscribe(&systems.graphics_start, load)
    fount.subscribe(&systems.graphics, graphics)
}

load :: proc() {
    start := fount.startup(Game)
    g := start.game
    g.targets = {gfx = start.gfx, layout = Layout}
    shaders := [?]fount.Shader{
        {code = #load("triangle.vert.spv")},
        {code = #load("triangle.frag.spv")},
    }
    specs := [Pipeline_ID]fount.Pipeline{
        .Triangle = {vertex = 0, fragment = 1, color = Layout[.Scene].format},
    }
    start.failed = !fount.create_pipelines(&g.pipelines, {start.gfx, shaders[:], &specs})
}

graphics :: proc() {
    fount.start()
    defer fount.end()
    g := fount.state(Game)
    frame := fount.frame()
    resized, ok := fount.resize_targets(&g.targets, frame)
    if !ok { fount.fail(); return }
    scene := g.targets.images[.Scene]
    if resized {
        fount.target(scene)
        fount.draw_program(g.pipelines[.Triangle])
    }
    w, h := fount.target_dimensions(frame.width, frame.height, Layout[.Scene].scale)
    fount.blit({texture=scene, w=w, h=h}, {texture=frame.target, w=frame.width, h=frame.height})
}

shutdown :: proc "c" (g: ^Game) {
    fount.release(g.targets.gfx, &g.pipelines)
    fount.release_targets(&g.targets)
}

start :: proc "contextless" () -> i32 {
    defer fount.release_subscriptions(&systems)
    game: Game
    hooks := fount.App_Hooks(Game){state = &game, subscriptions = &systems, shutdown = shutdown}
    return fount.run_app(&hooks)
}

when ODIN_OS == .Freestanding {
    @(export)
    SDL_main :: proc "c" (argc: i32, argv: [^]cstring) -> i32 {
        return fount.android_main(start)
    }
} else {
    main :: proc() {
        if start() != 0 { panic("Triangle demo failed") }
    }
}
```

### Compile and run

```sh
for file in demos/half_size/triangle.vert demos/half_size/triangle.frag; do
    glslangValidator -V "$file" -o "$file.spv" && spirv-val "$file.spv" || exit 1
done
odin run demos/half_size -collection:fount="$PWD"
```

On Android, compile the shaders as above and run `sh fount_android/build.sh demos/half_size`. The [Android build notes](../README.md#android) cover local tools, signing and the Downloads copy.

## Add a pipeline

Keep one explicitly numbered `Pipeline_ID` enum beside the app’s pipeline descriptions. Keep entries in ascending order from zero. Append new entries with the next consecutive ID. Both arrays use that enum, so existing names keep their slots. Supply a description for every slot. The loader creates pipelines in numeric order. Draw order follows the calls in `graphics`.

The borrowed graphics handle remains valid through shutdown. Build descriptions once in load using the window format. Submission reads them without mutation and keeps one temporary slot per shader for the duration of the call. A shared shader stays live from its first through its last pipeline. Unused shaders are skipped. Failure clears every handle created by the batch.

For smooth scaling at image boundaries use `fount.sampler(gfx, .Smooth, .Clamp)`. For repeated tiles with crisp texels use `fount.sampler(gfx, .Pixel_Art, .Repeat)`. Check for nil and call `fount.release_sampler(gfx, handle)` at shutdown. Share a sampler across textures with the same settings.

## Add another pass

Append an explicit ID to `Target_ID` and give it a matching entry in `Layout`. Keep target IDs consecutive from zero in ascending order. The enum indexes both descriptions and image handles. The allocator visits slots in numeric order. Pass order follows the graphics callback. Color targets support both rendering and sampling. Depth formats select depth attachment usage. Use matching dimensions for color and depth in the same pass, and set the pipeline's `depth` and `depth_write` fields explicitly. Pass the depth image to `depth` before drawing. A pipeline drawing directly to the window uses the format passed to `load`.

| Scale | 961 × 543 window | Approximate pixel count |
|---|---:|---:|
| `.Full` | 961 × 543 | 100% |
| `.Half` | 480 × 271 | 25% |
| `.Quarter` | 240 × 135 | 6.25% |

Each axis rounds down with a minimum of one pixel. The [target allocator](targets/targets.odin) builds a complete replacement before releasing the previous set. Budget for both sets during resize. A failure releases the partial replacement and leaves the old set intact. The example propagates failure through `fount.fail()`, which ends the app's frame loop.

Keep one owner for each [target set](../fount_engine/api/targets.odin). Keep its graphics handle and layout fixed until release. Fetch handles **after** resizing. A successful replacement invalidates old bindings and cached contents. If inputs can change independently, use `if resized || dirty` and clear the flag after recording the pass. End the pass before sampling or copying its output.

For moving sprites, [cull and pack](../README.md#visibility-and-draw-order) before beginning the draw pass. [Upload only the visible count](../README.md#streaming-gpu-buffers), preserve transparent order and bind the current stream buffer. The [pass helpers](../fount_engine/api/pass.odin) record in call order.

Run `SDL_VIDEODRIVER=offscreen odin test fount_engine/api -collection:fount="$PWD"` with a Vulkan driver to check target replacement, visibility and buffer updates.

## Group buffer uploads

Use one block for independent writes before the draw that consumes them. The [typed writers](../fount_engine/api/uploads.odin) map each stream, call the supplied procedure directly on transfer memory and unmap before returning. Only the first nonempty write opens an SDL copy pass.

```odin
count: int
{
    uploads := fount.begin_uploads(frame)
    defer fount.end_uploads(&uploads)

    if !fount.write_stream(&uploads, &g.indices, fill_indices, mesh) { return false }
    count = fount.write_count(
        &uploads, &g.instances, pack_instances,
        &g.sprites, view, frame.interpolation,
    ) or_return
}
```

Writers are compile-time `proc "contextless"` procedures with the destination pointer last. All accept one source, including a pointer to shared state. `write_count` accepts one through four separately typed inputs before the destination. Odin selects the overload at compile time. For larger signatures, group related inputs into a struct or pass a pointer to shared state. Write only within the payload and never retain the mapped pointer.

| Writer | Callback result | Contract |
|---|---|---|
| `write_stream` | None | Fill the entire payload |
| `write_count` | `int` | Fill the leading elements and return their count |
| `write_delta` | `[]fount.Change` | Start from a complete stream and return sorted disjoint ranges backed by caller memory |

Keep one owner for the group. Close it before drawing, starting another pass or reading an earlier result. Start a fresh group for dependent writes. An early return closes the pass via `defer`. Earlier copies remain recorded if a later writer fails.

## Automatic resize goal

Keep the explicit `resize_targets` call until the engine can associate each target set with its owner and lifetime. The goal is to update window-relative sets before the graphics callback. Preserve the unchanged-size fast path. Compare dimensions once per set and skip layout traversal, allocation and GPU calls when they match.

Report replacement per set. Window dimensions alone cannot tell the app whether a set was created, replaced or retained after failure. Only invalidate cached contents when replacement succeeds.
