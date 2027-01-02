#+build !freestanding
package fount_api

import "core:testing"

@(test)
shared_stage_growth :: proc(t: ^testing.T) {
	q: Frame_Queue
	defer release_queue(&q)
	frame := Frame{target=Texture(uintptr(1))}
	first := Handle(uintptr(2))
	second := Handle(uintptr(3))
	variable := u32(42)
	stage, ok := queue_stage(&q, render(nil, nil))
	if !testing.expect(t, ok) { return }
	draws, allocated := reserve_draws(stage, 2)
	if !testing.expect(t, allocated) { return }
	value, stored := reserve_frame_value(&q, u32)
	if !testing.expect(t, stored) { return }
	value^ = variable
	textures, bound := reserve_frame_array(&q, Texture_Binding, 1)
	if !testing.expect(t, bound) { return }
	textures[0].texture = Texture(uintptr(4))
	draws[0] = draw(first, 3, textures=textures, fragment=uniform(value), group=2)
	draws[1] = draw(first, 3, instances=0)

	// Neither page growth nor later submissions can relocate the first block
	large, grew := reserve_frame_array(&q, u8, 65536)
	if !testing.expect(t, grew && q.current != q.first) { return }
	large[0] = 1
	extra, appended := reserve_draws(stage, 2)
	if !testing.expect(t, appended) { return }
	extra[0] = draw(second, 3, textures=textures, group=1)
	extra[1] = draw(second, 3, textures=textures, group=1)
	p: Prepared
	if !testing.expect(t, pack_queue(&q, &frame, &p)) { return }
	testing.expect(t, len(p.passes) == 1 && p.passes[0].target == frame.target && p.passes[0].end == 3)
	testing.expect(t, len(p.commands) == 3 && p.commands[0].pipeline == first)
	testing.expect(t, p.commands[1].pipeline == second && p.commands[2].pipeline == second)
	testing.expect(t, len(p.textures) == 1 && p.textures[0] == textures[0])
	testing.expect(t, len(p.uniforms) == 1 && raw_data(p.uniforms[0]) == cast(^u8)value && value^ == variable)
	testing.expect(t, large[0] == 1)
	first_page, last_page := q.first, q.current
	reset_queue(&q)
	testing.expect(t, q.head == nil && q.used == 0 && q.current == first_page)
	again, reused := reserve_frame_array(&q, u8, 65536)
	testing.expect(t, reused && q.current == first_page.next && again[0] == 0 && last_page.next == nil)
}

@(test)
failed_contributor_resets_frame :: proc(t: ^testing.T) {
	q: Frame_Queue
	defer release_queue(&q)
	frame: Frame
	calls := 0
	systems: Subscriptions(int)
	defer release_subscriptions(&systems)
	subscribe(&systems.graphics, proc() {
		start()
		defer end()
		state(int)^ += 1
		target()
	})
	subscribe(&systems.graphics, proc() {
		start()
		defer end()
		state(int)^ += 1
		fail()
	})
	hooks := App_Hooks(int){state=&calls, subscriptions=&systems}
	defer release_render_plans(&hooks)
	testing.expect(t, !record_graphics(&hooks, &frame, &q))
	testing.expect(t, calls == 2 && q.head == nil && q.used == 0 && q.stage_count == 0)
	clear(&systems.graphics)
	testing.expect(t, record_graphics(&hooks, &frame, &q))
	_, ok := reserve_frame_array(&q, Draw, max(int))
	testing.expect(t, !ok && q.used == 0)
}

@(test)
shared_stage_order :: proc(t: ^testing.T) {
	q: Frame_Queue
	defer release_queue(&q)
	frame := Frame{target=Texture(uintptr(1))}
	source := Texture(uintptr(2))
	a, ok := queue_stage(&q, render(source, group=2))
	if !testing.expect(t, ok) { return }
	b, added := queue_stage(&q, render(nil, group=1))
	if !testing.expect(t, added) { return }
	first, reserved := reserve_draws(b, 1)
	if !testing.expect(t, reserved) { return }
	first[0] = draw(Handle(uintptr(3)), 3, group=2)
	last, appended := reserve_draws(b, 1)
	if !testing.expect(t, appended) { return }
	input := [1]Texture_Binding{{texture=source}}
	last[0] = draw(Handle(uintptr(4)), 3, group=1, textures=input[:])

	p: Prepared
	if !testing.expect(t, pack_queue(&q, &frame, &p)) { return }
	// The later block reads the first pass and sorts ahead of the earlier block
	testing.expect(t, p.passes[0].target == a.spec.target && p.passes[0].end == 0)
	testing.expect(t, p.commands[0].pipeline == last[0].pipeline && p.commands[1].pipeline == first[0].pipeline)
}

@(test)
binding_pool_reuse :: proc(t: ^testing.T) {
	q: Frame_Queue
	defer release_queue(&q)
	frame := Frame{target=Texture(uintptr(1))}
	input: [33]Texture_Binding
	for &binding, i in input { binding.texture = Texture(uintptr(i+2)) }
	value := u32(42)
	first: ^Texture_Binding
	for n, i in ([3]int{33, 1, 33}) {
		stage, ok := queue_stage(&q, render(nil))
		if !testing.expect(t, ok) { return }
		draws, allocated := reserve_draws(stage, 2)
		if !testing.expect(t, allocated) { return }
		draws[0] = draw(Handle(uintptr(1)), 3, textures=input[2:3], fragment=uniform(&value))
		draws[1] = draw(Handle(uintptr(2)), 3, textures=input[:n])
		p: Prepared
		if !testing.expect(t, pack_queue(&q, &frame, &p)) { return }
		if !testing.expect(t, len(p.textures) == n+1 && len(p.uniforms) == 1) { return }
		testing.expect(t, p.textures[0] == input[2] && p.textures[n] == input[n-1])
		if i == 0 { first = &p.textures[0] }
		testing.expect(t, first == &p.textures[0])
		reset_queue(&q)
	}
}

@(test)
reject_draws_on_compute :: proc(t: ^testing.T) {
	q: Frame_Queue
	defer release_queue(&q)
	dispatch: Compute
	stage, ok := queue_stage(&q, {compute=&dispatch})
	if !testing.expect(t, ok) { return }
	_, accepted := reserve_draws(stage, 1)
	testing.expect(t, !accepted && q.draw_count == 0 && stage.count == 0)
}
