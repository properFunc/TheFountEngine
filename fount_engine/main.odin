package fount_engine

import "base:runtime"
import memory "fount:fount_sdl/memory"
import api "fount:fount_engine/api/data"
import platform "fount:fount_sdl"
// Include GPU exports in the engine archive
import pipeline "fount:fount_sdl/pipeline"
import buffers "fount:fount_sdl/buffers"
import targets "fount:fount_sdl/targets"
import sdl "vendor:sdl3"
import control "fount:fount_systems/control_loop"
import data "fount:fount_systems/control_loop/data"

App :: struct {
	hooks: api.Hooks,
	status: i32,
	window: ^platform.Window,
	device: ^platform.Device,
	input: Input,
	loop: data.Loop,
	graphics_time: f64,
	frame_index: u64,
	splash_ms: u64,
	scene: Scene,
}

Scene :: enum {None, Menu}

@(export, link_name = "fount_run")
run :: proc "c" () -> i32 {
	hooks: api.Hooks
	return run_app(&hooks)
}

@(export, link_name = "fount_run_app")
run_app :: proc "c" (hooks: ^api.Hooks) -> i32 {
	context = runtime.default_context()
	app := boot()
	app.hooks = hooks^

	app.window = platform.open("Fount", 960, 540)
	if app.window == nil { return 1 }
	defer platform.close(app.window)

	app.device = platform.create_swapchain(app.window)
	if app.device == nil { return 2 }
	defer platform.destroy_swapchain(app.device, app.window)

	defer {
		if hooks.shutdown != nil { hooks.shutdown(hooks.state) }
	}

	context.allocator = memory.allocator()
	defer control.destroy(&app.loop)
	if hooks.physics != nil { control.subscribe_physics(&app.loop, 0, physics) }
	if hooks.graphics != nil { control.subscribe(&app.loop, .Graphics_Update, 0, graphics) }

	if hooks.load != nil {
		format := sdl.GetGPUSwapchainTextureFormat(app.device, app.window)
		if !hooks.load(hooks.state, api.Graphics(app.device), format) {
			sdl.Log("App load failed: %s", sdl.GetError())
			return 3
		}
	}

	start := sdl.GetTicks()
	for {
		if !poll_events(&app.loop) { return 0 }
		if before_scene_load(&app, sdl.GetTicks() - start) { break }
		sdl.Delay(16)
	}

	app.scene = create_scene(&app)
	after_scene_load(&app)
	control.main_loop(&app.loop, poll = poll_events)
	return app.status
}

boot :: proc() -> App {
	return App{splash_ms = #config(FOUNT_SPLASH_MS, 0)}
}

// Return false to keep pumping events while startup work is pending
before_scene_load :: proc(app: ^App, elapsed_ms: u64) -> bool {
	return elapsed_ms >= app.splash_ms
}

create_scene :: proc(app: ^App) -> Scene {
	return .Menu
}

after_scene_load :: proc(app: ^App) {
	assert(app.scene != .None)
}
