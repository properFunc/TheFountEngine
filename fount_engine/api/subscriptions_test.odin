#+build !freestanding
package fount_api

import "core:testing"

@(test)
session_start_order :: proc(t: ^testing.T) {
	systems: Subscriptions(int)
	defer release_subscriptions(&systems)
	subscribe(&systems.start, proc() {
		s := startup(int)
		if s.gfx == nil { s.game^ = 10 * s.game^ + 2 }
	}, order = 20)
	subscribe(&systems.start, proc() { startup(int).game^ = 1 })
	subscribe(&systems.graphics_start, proc() {
		s := startup(int)
		s.game^ = 10 * s.game^ + 5
	}, order = 20)
	subscribe(&systems.graphics_start, proc() {
		s := startup(int)
		if s.gfx != nil { s.game^ = 10 * s.game^ + 4 }
		s.failed = s.format == .INVALID
	}, order = 10)

	subscribe(&systems.graphics_start, proc() {
		s := startup(int)
		s.game^ = 10 * s.game^ + 3
	})
	trace: int
	hooks := App_Hooks(int){state=&trace, subscriptions=&systems}
	defer release_render_plans(&hooks)
	gfx := Graphics(uintptr(1))
	testing.expect(t, !start_session(&hooks, gfx, .INVALID))
	testing.expect_value(t, trace, 1234)
	testing.expect(t, start_session(&hooks, gfx, .R8G8B8A8_UNORM))
	testing.expect_value(t, trace, 12345)
}

@(test)
subscription_growth :: proc(t: ^testing.T) {
	systems: Subscriptions(int)
	defer release_subscriptions(&systems)
	tick :: proc "contextless" (game: ^int, dt: f32) { game^ += 1 }
	draw_frame :: proc() {
		start()
		defer end()
		state(int)^ += 1
	}
	for i in 0..<512 {
		subscribe(&systems.physics, tick, u16(512-i))
		subscribe(&systems.graphics, draw_frame, u16(512-i))
	}
	calls: int
	hooks := App_Hooks(int){state = &calls, subscriptions = &systems}
	defer release_render_plans(&hooks)
	frame: Frame
	queue: Frame_Queue
	defer release_queue(&queue)
	step_physics(&hooks, 1.0/90)
	testing.expect_value(t, calls, 512)
	testing.expect(t, record_graphics(&hooks, &frame, &queue))
	testing.expect_value(t, calls, 1024)
}

@(test)
failed_build_retries :: proc(t: ^testing.T) {
	systems: Subscriptions(int)
	defer release_subscriptions(&systems)
	subscribe(&systems.graphics, proc() {
		start()
		defer end()
		if !build() { return }
		attempt := state(int)
		attempt^ += 1
		if attempt^ == 1 { compute({}) }
	})
	attempts: int
	hooks := App_Hooks(int){state=&attempts, subscriptions=&systems}
	defer release_render_plans(&hooks)
	q: Frame_Queue
	defer release_queue(&q)
	frame: Frame
	testing.expect(t, !record_graphics(&hooks, &frame, &q))
	testing.expect(t, hooks.plans[1] == nil && q.head == nil)
	frame.cmd = cast(type_of(frame.cmd))uintptr(1)
	testing.expect(t, record_graphics(&hooks, &frame, &q))
	testing.expect(t, record_graphics(&hooks, &frame, &q))
	testing.expect_value(t, attempts, 2)
}

@(test)
cancel_scope :: proc(t: ^testing.T) {
	systems: Subscriptions(int)
	defer release_subscriptions(&systems)
	subscribe(&systems.graphics, proc() {
		start()
		target()
		draw_program(Draw{})
		cancel()
		end()

		start()
		defer end()
		if build() {
			state(int)^ += 1
			if state(int)^ == 1 {
				compute({})
				cancel()
			}
		} else {
			cancel()
		}
	})
	attempts: int
	hooks := App_Hooks(int){state=&attempts, subscriptions=&systems}
	defer release_render_plans(&hooks)
	q: Frame_Queue
	defer release_queue(&q)
	f: Frame
	f.cmd = cast(type_of(f.cmd))uintptr(1)
	for i in 0..<4 {
		testing.expect(t, record_graphics(&hooks, &f, &q))
		testing.expect(t, (hooks.plans[1] == nil) == (i == 0))
	}
	testing.expect_value(t, attempts, 2)
}

@(test)
frame_information :: proc(t: ^testing.T) {
	f := Frame{width=640, height=360, time=2, delta=0.01, index=7, interpolation=0.25}
	f.camera = perspective(f.width, f.height)
	q: Frame_Queue
	defer release_queue(&q)
	r := Render_Context{frame=&f, queue=&q}
	context.user_ptr, context.user_index = &r, Render_Tag
	start()
	defer end()
	testing.expect(t, resolution() == [2]u32{640, 360})
	testing.expect(t, frame_viewport() == Region{0, 0, 640, 360})
	testing.expect(t, frame_index() == 7 && time() == 2 && delta() == 0.01)
	testing.expect(t, interpolate(f32(2), f32(6)) == 3)
	testing.expect(t, projection() == f.camera.projection)
	testing.expect(t, !visible({0, 0, -1}))
	culling(false)
	testing.expect(t, visible({0, 0, -1}))
}

@(test)
scope_descriptions :: proc(t: ^testing.T) {
	f := Frame{width=640, height=360}
	f.camera = perspective(f.width, f.height)
	q: Frame_Queue
	defer release_queue(&q)
	r := Render_Context{frame=&f, queue=&q}
	context.user_ptr, context.user_index = &r, Render_Tag
	start()
	defer end()
	images := [?]Texture{Texture(uintptr(1)), Texture(uintptr(2))}
	buffers := [?]Buffer{Buffer(uintptr(3))}
	provide(images[:])
	provide(buffers[:])
	target(texture(0), {extent={64,64}})
	depth(texture(1), {preserve=true, discard_after=true})
	viewport({4, 8, 32, 16})
	pixel, ok := project({0, 0, 2})
	testing.expect(t, ok && pixel.x == 20 && pixel.y == 16)
	point, valid := unproject(pixel)
	testing.expect(t, valid && abs(point.z-2) < 0.0001)
	boxes := [?]Bounds{{center={0,0,1}}, {center={0,0,-1}}, {center={0,0,3}}}
	kept := cull(boxes[:])
	testing.expect(t, len(kept) == 2 && kept[1] == boxes[2] && boxes[1].center.z == -1)
	clip({0,0,12,12})
	clip({5,6,16,16})
	bind(0, Texture_Binding{texture(1), Sampler(uintptr(4))})
	bind(.Scene, Storage_Binding{buffer(0), {.Vertex}})
	draw_program(Program{vertices=3})
	end_clip()
	end_clip()
	draw_program(Program{vertices=3})
	s := q.head
	testing.expect(t, s.spec.depth_load == .LOAD && s.spec.depth_store == .DONT_CARE)
	first := s.first.draws[0]
	testing.expect(t, first.clip.area == Pixel_Region{5,6,7,6})
	testing.expect(t, first.resources.buffers[.Scene] == buffers[0] && first.textures[0].texture == images[1])
	last := s.last.draws[0]
	testing.expect(t, last.clip == nil && last.resources == nil && last.textures == nil)
}
