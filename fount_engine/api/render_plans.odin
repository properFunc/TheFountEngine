package fount_api

import "base:runtime"
import memory "fount:fount_sdl/memory"
import sdl "vendor:sdl3"

// Slot zero owns startup work, updates allocate a plan only on demand
@(private)
allocate_slots :: proc "contextless" (hooks: ^App_Hooks($Game)) -> bool {
	if len(hooks.plans) != 0 { return true }
	return allocate(&hooks.plans, 1 + len(hooks.subscriptions.graphics))
}

release_render_plans :: proc "contextless" (hooks: ^App_Hooks($Game)) {
	for &p in hooks.plans {
		if p != nil { discard_plan(&p) }
	}
	sdl.free(raw_data(hooks.plans))
	hooks.plans = nil
}

// One retained description per update callback, rebuilt only on request
build :: proc(changed: bool = false) -> bool {
	r := render_scope()
	if r.slot == nil || .Building in r.flags || .Replaying in r.flags || .Described in r.flags {
		panic("Call build once at the start of a graphics update scope")
	}
	p := r.slot^
	if p != nil && !changed {
		r.flags += {.Replaying}
		return false
	}
	if p == nil {
		p = cast(^Render_Plan)sdl.calloc(1, size_of(Render_Plan))
		if p == nil { r.flags += {.Failed}; return false }
		p.storage.first_page_bytes = 2048
		r.slot^ = p
	} else {
		reset_queue(&p.storage)
		p.packed = {}
	}
	r.flags += {.Building}
	r.prior_queue = r.queue
	r.queue = &p.storage
	return true
}

// A prepared list is an ordering boundary between ordinary queue ranges
record_graphics :: proc "contextless" (hooks: ^App_Hooks($Game), frame: ^Frame, q: ^Frame_Queue) -> bool {
	defer reset_queue(q)
	if hooks.subscriptions == nil { return false }
	context = runtime.default_context()
	context.allocator = memory.allocator()
	allocate_slots(hooks) or_return
	r := Render_Context{game=hooks.state, game_type=typeid_of(Game), frame=frame}
	context.user_ptr, context.user_index = &r, Render_Tag
	first: ^Render_Plan
	link := &first
	for run, i in hooks.subscriptions.graphics.run {
		r.queue, r.slot, r.flags = q, &hooks.plans[i+1], {}
		run()
		if .Active in r.flags { panic("Call render.end before leaving graphics") }
		if .Failed in r.flags {
			if .Building in r.flags { discard_plan(r.slot) }
			return false
		}
		if .Building not_in r.flags && .Replaying not_in r.flags { continue }
		p := r.slot^
		if .Building in r.flags && !pack_queue(&p.storage, nil, &p.packed) {
			discard_plan(r.slot)
			return false
		}
		p.stages, p.draws, p.next = q.stage_count, q.draw_count, nil
		link^ = p
		link = &p.next
	}

	if startup_plan := hooks.plans[0]; startup_plan != nil {
		execute_prepared(frame, &startup_plan.packed) or_return
	}
	total_stages, total_draws := q.stage_count, q.draw_count
	stages, draws := 0, 0
	for item := first; item != nil; item = item.next {
		q.stage_count, q.draw_count = item.stages-stages, item.draws-draws
		if q.stage_count != 0 {
			record_queue(q, frame) or_return
			for _ in 0..<q.stage_count { q.head = q.head.next }
		}
		execute_prepared(frame, &item.packed) or_return
		stages, draws = item.stages, item.draws
	}
	q.stage_count, q.draw_count = total_stages-stages, total_draws-draws
	return record_queue(q, frame)
}

@(private)
discard_plan :: proc "contextless" (slot: ^^Render_Plan) {
	release_queue(&slot^.storage)
	sdl.free(slot^)
	slot^ = nil
}

@(private)
record_queue :: proc "contextless" (queue: ^Frame_Queue, frame: ^Frame) -> bool {
	if queue.stage_count == 0 { return true }
	packed: Prepared
	if !pack_queue(queue, frame, &packed) { return false }
	return execute_prepared(frame, &packed)
}
