package fount_api

import "core:mem"
import sdl "vendor:sdl3"

@(private)
Frame_Page :: struct {
	next: ^Frame_Page,
	size: int,
}

// One owner per renderer, reset after recording and released on shutdown
Frame_Queue :: struct {
	first, current: ^Frame_Page,
	used: int,
	head, tail: ^Frame_Stage,
	stage_count, draw_count: int,
	bindings: Binding_Pools,
	first_page_bytes: int,
}

@(private)
reset_queue :: proc "contextless" (q: ^Frame_Queue) {
	q^ = {first=q.first, current=q.first, bindings=q.bindings, first_page_bytes=q.first_page_bytes}
}

release_queue :: proc "contextless" (q: ^Frame_Queue) {
	release_bindings(&q.bindings)
	for page := q.first; page != nil; {
		next := page.next
		sdl.free(page)
		page = next
	}
	q^ = {}
}

// Pages never move while callbacks hold pointers
@(private)
reserve_storage :: proc "contextless" (q: ^Frame_Queue, $T: typeid, n: int) -> (items: []T, ok: bool) {
	#assert(size_of(T) > 0)
	if n == 0 { return nil, true }
	Header :: size_of(Frame_Page)
	Mask :: align_of(T)-1
	if n < 0 || n > (max(int)-Header-Mask)/size_of(T) { return nil, false }
	size := n*size_of(T)
	for {
		p := q.current
		if p != nil {
			base := uintptr(p)+Header+uintptr(q.used)
			padding := int((-base) & Mask)
			if size+padding <= p.size-q.used {
				q.used += padding+size
				return (cast([^]T)(base+uintptr(padding)))[:n], true
			}
			if p.next != nil {
				q.current, q.used = p.next, 0
				continue
			}
		}
		capacity := q.first_page_bytes
		if capacity == 0 { capacity = 16384 }
		if p != nil && p.size <= (max(int)-Header)/2 { capacity = 2*p.size }
		capacity = max(capacity, size+Mask)
		page := cast(^Frame_Page)sdl.malloc(uint(Header+capacity))
		if page == nil { return nil, false }
		page^ = {size=capacity}
		if p == nil { q.first = page } else { p.next = page }
		q.current, q.used = page, 0
	}
}

// Zeroed storage valid through the end of command recording
@(private)
reserve_frame_array :: proc "contextless" (q: ^Frame_Queue, $T: typeid, n: int) -> (items: []T, ok: bool) {
	values := reserve_storage(q, T, n) or_return
	if n > 0 { mem.zero_slice(values) }
	return values, true
}

@(private)
reserve_frame_value :: proc "contextless" (q: ^Frame_Queue, $T: typeid) -> (value: ^T, ok: bool) {
	values := reserve_frame_array(q, T, 1) or_return
	return &values[0], true
}

@(private)
Draw_Block :: struct {
	next: ^Draw_Block,
	draws: []Draw,
}

@(private)
Frame_Stage :: struct {
	queue: ^Frame_Queue,
	next: ^Frame_Stage,
	spec: Stage,
	first: Draw_Block,
	last: ^Draw_Block,
	count: int,
}

@(private)
queue_stage :: proc "contextless" (q: ^Frame_Queue, spec: Stage) -> (stage: ^Frame_Stage, ok: bool) {
	if len(spec.draws) != 0 { return nil, false }
	s := reserve_frame_value(q, Frame_Stage) or_return
	s.queue, s.spec = q, spec
	if spec.compute != nil {
		s.spec.compute = reserve_frame_value(q, Compute) or_return
		s.spec.compute^ = spec.compute^
	}
	if q.tail == nil { q.head = s } else { q.tail.next = s }
	q.tail = s
	q.stage_count += 1
	return s, true
}

@(private)
reserve_draws :: proc "contextless" (s: ^Frame_Stage, n: int) -> (draws: []Draw, ok: bool) {
	if s.spec.transfer != nil || s.spec.compute != nil || n <= 0 { return nil, false }
	items := reserve_frame_array(s.queue, Draw, n) or_return
	block := &s.first
	if s.last != nil {
		block = reserve_frame_value(s.queue, Draw_Block) or_return
		s.last.next = block
	}
	block.draws = items
	s.last = block
	s.count += n
	s.queue.draw_count += n
	return items, true
}

// The planner sees one draw sequence even when subscribers allocated separate blocks
@(private)
Queued_Stage :: Stage_Of(^Draw)

@(private)
pack_queue :: proc "contextless" (q: ^Frame_Queue, frame: ^Frame, out: ^Prepared) -> bool {
	work := reserve_storage(q, Queued_Stage, q.stage_count) or_return
	refs := reserve_storage(q, ^Draw, q.draw_count) or_return
	s := q.head
	for &stage in work {
		stage = {group=s.spec.group, target=s.spec.target, depth=s.spec.depth, load=s.spec.load,
			depth_load=s.spec.depth_load, depth_store=s.spec.depth_store, settings=s.spec.settings, transfer=s.spec.transfer, compute=s.spec.compute, draws=refs[:s.count]}
		if frame != nil && stage.transfer == nil && stage.compute == nil && stage.target == nil { stage.target = frame.target }
		for block := &s.first; block != nil; block = block.next {
			for &d, i in block.draws { refs[i] = &d }
			refs = refs[len(block.draws):]
		}
		s = s.next
	}
	cameras := 256
	if frame != nil { cameras = max(1, len(frame.cameras)) }
	if !plan(work, nil, allow_frame=frame == nil, camera_count=cameras, q=q) { return false }
	return pack_plan(out, work, nil, q)
}
