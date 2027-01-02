package fount_api

import "base:runtime"
import sdl "vendor:sdl3"
import control "fount:fount_systems/control_loop"
import data "fount:fount_systems/control_loop/data"
import memory "fount:fount_sdl/memory"

Subscriptions :: struct($Game: typeid) {
	start, graphics_start, graphics: #soa[dynamic]data.Subscription(proc()),
	physics: #soa[dynamic]data.Subscription(proc "contextless" (game: ^Game, seconds: f32)),
}

// Register during Odin initialization before any session borrows the lists
subscribe :: proc "contextless" (phase: ^#soa[dynamic]data.Subscription($T), run: T, order: u16 = 0) {
	context = runtime.default_context()
	context.allocator = memory.allocator()
	assert(run != nil)
	control.register(phase, order, run)
}

release_subscriptions :: proc "contextless" (s: ^Subscriptions($Game)) {
	context = runtime.default_context()
	delete(s.start)
	delete(s.graphics_start)
	delete(s.physics)
	delete(s.graphics)
	s^ = {}
}

@(private)
Startup_Tag :: 0x46535441

Startup :: struct($Game: typeid) {
	// First field lets graphics_start borrow the same scope as graphics
	render: Render_Context,
	game: ^Game,
	gfx: Graphics,
	format: Texture_Format,
	failed: bool,
}

// Borrow only during start or graphics_start
startup :: proc($Game: typeid) -> ^Startup(Game) {
	if context.user_ptr == nil || (context.user_index != Render_Tag && context.user_index != Startup_Tag) {
		panic("Startup data requires start or graphics_start")
	}
	r := cast(^Render_Context)context.user_ptr
	if r.frame != nil || r.game_type != typeid_of(Game) { panic("Invalid startup context") }
	return cast(^Startup(Game))context.user_ptr
}

start_session :: proc "contextless" (hooks: ^App_Hooks($Game), gfx: Graphics, format: Texture_Format) -> bool {
	context = runtime.default_context()
	context.allocator = memory.allocator()
	release_render_plans(hooks)
	if hooks.subscriptions == nil { return false }
	session := Startup(Game){game = hooks.state}
	session.render = {game = hooks.state, game_type = typeid_of(Game)}
	context.user_ptr = &session
	context.user_index = Startup_Tag
	s := hooks.subscriptions
	for run in s.start.run {
		run()
		if session.failed { return false }
	}
	if len(s.graphics_start) == 0 { return true }
	allocate_slots(hooks) or_return
	scratch := Frame_Queue{first_page_bytes = 2048}
	defer release_queue(&scratch)
	session.gfx, session.format = gfx, format
	session.render.queue = &scratch
	context.user_index = Render_Tag
	for run in s.graphics_start.run {
		run()
		if .Active in session.render.flags { panic("Call render.end before leaving graphics_start") }
		if session.failed || .Failed in session.render.flags { return false }
	}
	if scratch.head != nil {
		packed: Prepared
		pack_queue(&scratch, nil, &packed) or_return
		p := cast(^Render_Plan)sdl.calloc(1, size_of(Render_Plan))
		if p == nil { return false }
		p.storage, p.packed = scratch, packed
		scratch = {}
		hooks.plans[0] = p
	}
	return true
}

step_physics :: proc "contextless" (hooks: ^App_Hooks($Game), seconds: f32) {
	for step in hooks.subscriptions.physics.run { step(hooks.state, seconds) }
}
