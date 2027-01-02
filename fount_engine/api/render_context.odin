package fount_api

import "core:mem"
import buffers "fount:fount_sdl/buffers/data"
import sdl "vendor:sdl3"

@(private)
Render_Data :: struct {
	next: ^Render_Data,
	kind: typeid,
	base: rawptr,
	count: int,
}

@(private)
Render_Plan :: struct {
	storage: Frame_Queue,
	packed: Prepared,
	next: ^Render_Plan,
	stages, draws: int,
}

// One stack record per dispatch, shared by consecutive scopes
@(private)
Render_Context :: struct {
	game: rawptr,
	game_type: typeid,
	frame: ^Frame,
	queue, prior_queue: ^Frame_Queue,
	slot: ^^Render_Plan,
	stage, prior_tail: ^Frame_Stage,
	upload: ^Pending_Upload,
	data: ^Render_Data,
	flags: bit_set[Render_Flag; u8],
	camera: u8,
}

@(private)
Render_Flag :: enum u8 {Active, Failed, Building, Replaying, Unculled, Described, Cancelled}

#assert(size_of(Render_Context) <= 11 * size_of(uintptr))

@(private)
Render_Tag :: 0x46524e44

@(private)
render_scope :: #force_inline proc(active: bool = true) -> ^Render_Context {
	if context.user_index != Render_Tag || context.user_ptr == nil {
		panic("Rendering requires a graphics callback")
	}
	r := cast(^Render_Context)context.user_ptr
	if active && .Active not_in r.flags { panic("Call render.start before describing graphics") }
	return r
}

start :: proc() {
	r := render_scope(false)
	if .Active in r.flags { panic("End the current render scope before starting another") }
	if .Building in r.flags || .Replaying in r.flags { panic("A cached update owns its callback") }
	r.prior_tail = r.queue.tail
	r.flags += {.Active}
}

@(private)
Pending_Upload :: struct {
	storage: ^buffers.Storage,
	payload: typeid,
	source: rawptr,
	count, capacity: int,
	stride: u32,
	partial: bool,
	changes: []Change,
}

// Borrow records until end or supply a custom packer there
upload :: proc(stream: ^Stream([$N]$T, $Usage), items: []T = nil) {
	r := render_scope()
	if r.frame == nil { panic("Uploads require a graphics update") }
	if r.upload != nil { panic("Only one upload per scope") }
	pending, ok := reserve_frame_value(r.queue, Pending_Upload)
	if !ok { r.flags += {.Failed}; return }
	pending^ = {&stream.storage, typeid_of([N]T), raw_data(items), len(items), N, size_of(T), false, nil}
	r.upload = pending
}

// A deferred end still closes the cancelled scope
cancel :: proc() {
	render_scope().flags += {.Cancelled}
}

end :: proc{end_records, end_upload}

@(private)
end_records :: proc() -> bool {
	r := render_scope()
	defer end_scope()
	if .Failed in r.flags || .Cancelled in r.flags { return false }
	u := r.upload
	if u == nil { return true }
	if u.count > u.capacity || r.frame.cmd == nil { r.flags += {.Failed}; return false }
	if u.partial {
		if u.storage.initialized && len(u.changes) == 0 { return true }
		last := 0
		for span in u.changes {
			if span.first < last || span.end <= span.first || span.end > u.count {
				r.flags += {.Failed}
				return false
			}
			last = span.end
		}
	}
	dst := map_storage(u.storage)
	if dst == nil { r.flags += {.Failed}; return false }
	if u.partial && u.storage.initialized {
		for span in u.changes {
			start := span.first * int(u.stride)
			size := (span.end - span.first) * int(u.stride)
			mem.copy(mem.ptr_offset(cast([^]u8)dst, start), mem.ptr_offset(cast([^]u8)u.source, start), size)
		}
		discard_mapping(u.storage)
		pass := sdl.BeginGPUCopyPass(r.frame.cmd)
		for span in u.changes {
			offset := u32(span.first) * u.stride
			size := u32(span.end - span.first) * u.stride
			sdl.UploadToGPUBuffer(pass, {u.storage.transfer, offset}, {u.storage.buffer, offset, size}, false)
		}
		sdl.EndGPUCopyPass(pass)
		return true
	}
	if u.count > 0 { mem.copy(dst, u.source, u.count * int(u.stride)) }
	_, ok := finish_count(r.frame, u.storage, u.count, u.capacity, u.stride)
	if !ok { r.flags += {.Failed} }
	return ok
}

@(private)
end_scope :: proc() {
	r := render_scope(false)
	if .Active not_in r.flags { panic("No active render scope to end") }
	if .Cancelled in r.flags {
		if .Building in r.flags {
			discard_plan(r.slot)
			r.queue = r.prior_queue
		} else {
			q := r.queue
			first := q.head
			if r.prior_tail != nil {
				first = r.prior_tail.next
				r.prior_tail.next = nil
			} else {
				q.head = nil
			}
			q.tail = r.prior_tail
			for s := first; s != nil; s = s.next {
				q.stage_count -= 1
				q.draw_count -= s.count
			}
		}
		r.flags -= {.Building, .Replaying}
	}
	r.upload = nil
	r.flags -= {.Active, .Unculled, .Described, .Cancelled}
	r.stage, r.data, r.camera = nil, nil, 0
}

state :: proc($Game: typeid) -> ^Game {
	r := render_scope()
	if r.game_type != typeid_of(Game) { panic("Wrong game type in render scope") }
	return cast(^Game)r.game
}

frame :: proc() -> ^Frame {
	r := render_scope()
	if r.frame == nil { panic("Frames are available only during graphics updates") }
	return r.frame
}

resolution :: proc() -> [2]u32 {
	f := frame()
	return {f.width, f.height}
}

time :: proc() -> f64 { return frame().time }
delta :: proc() -> f64 { return frame().delta }
frame_index :: proc() -> u64 { return frame().index }
interpolation :: proc() -> f32 { return frame().interpolation }
projection :: proc() -> matrix[4, 4]f32 { return camera().projection }

camera :: proc() -> ^Camera {
	r := render_scope()
	return camera_at(frame(), r.camera)
}

use_camera :: proc(index: u8) {
	r := render_scope()
	if r.frame != nil && int(index) >= max(1, len(r.frame.cameras)) {
		panic("Camera index outside the frame camera list")
	}
	r.camera = index
}

culling :: proc(enabled: bool) {
	r := render_scope()
	if enabled { r.flags -= {.Unculled} } else { r.flags += {.Unculled} }
}

fail :: proc() {
	render_scope().flags += {.Failed}
}

@(private)
description_queue :: #force_inline proc(r: ^Render_Context) -> ^Frame_Queue {
	if .Replaying in r.flags { panic("Skip descriptions when build returns false") }
	r.flags += {.Described}
	return r.queue
}

// A new scope borrows no payloads from the previous scope
provide :: proc(items: []$T) -> bool {
	r := render_scope()
	entry, ok := reserve_frame_value(r.queue, Render_Data)
	if !ok { r.flags += {.Failed}; return false }
	entry^ = {r.data, typeid_of(T), raw_data(items), len(items)}
	r.data = entry
	return true
}

get :: proc{scope_data, pack_data}

@(private)
scope_data :: proc($T: typeid) -> []T {
	return find_data(render_scope().data, T)
}

@(private)
pack_data :: proc "contextless" (input: Pack_Input($Game), $T: typeid) -> []T {
	return find_data(input.data, T)
}

@(private)
find_data :: proc "contextless" (head: ^Render_Data, $T: typeid) -> []T {
	for entry := head; entry != nil; entry = entry.next {
		if entry.kind == typeid_of(T) { return (cast([^]T)entry.base)[:entry.count] }
	}
	return nil
}

// Storage follows the active description's lifetime
reserve :: proc($T: typeid, count: int = 1) -> []T {
	r := render_scope()
	items, ok := reserve_frame_array(description_queue(r), T, count)
	if !ok { r.flags += {.Failed} }
	return items
}

create :: proc($T: typeid) -> ^T {
	items := reserve(T)
	if items == nil { return nil }
	return &items[0]
}

Load_Action :: enum u8 {CLEAR, LOAD, DONT_CARE}

Pass_Options :: struct {
	extent: [2]i32,
	depth: Texture,
	depth_store: sdl.GPUStoreOp,
	load, depth_load: Load_Action,
	group: u8,
}

target :: proc(image: Texture = nil, options: Pass_Options = {}) {
	r := render_scope()
	if .Failed in r.flags { return }
	loads := [Load_Action]sdl.GPULoadOp{.CLEAR=.CLEAR, .LOAD=.LOAD, .DONT_CARE=.DONT_CARE}
	spec := render(image, load=loads[options.load], group=options.group, depth=options.depth,
		depth_load=loads[options.depth_load], depth_store=options.depth_store)
	stage, ok := queue_stage(description_queue(r), spec)
	if !ok { r.flags += {.Failed}; return }
	r.stage = stage
	if options.extent != {} {
		if options.extent.x <= 0 || options.extent.y <= 0 { panic("Invalid target extent") }
		if settings := pass_settings(); settings != nil { settings.extent = options.extent }
	}
}

compute :: proc(description: Compute, group: u8 = 0) {
	r := render_scope()
	if .Failed in r.flags { return }
	update := description
	_, ok := queue_stage(description_queue(r), {compute = &update, group = group})
	if !ok { r.flags += {.Failed} }
	r.stage = nil
}

draw_program :: proc{queue_program, queue_draw}

Draw_Inputs :: struct {
	textures: []Texture_Binding,
	resources: ^Resources,
	vertex, fragment: []u8,
}

@(private)
queue_program :: proc(program: Program, inputs: Draw_Inputs = {}) {
	description := draw(program, textures=inputs.textures, resources=inputs.resources,
		vertex=inputs.vertex, fragment=inputs.fragment)
	if program.camera { description.camera = render_scope().camera }
	queue_draw(description)
}

@(private)
queue_draw :: proc(description: Draw) {
	r := render_scope()
	if .Failed in r.flags { return }
	if r.stage == nil { target() }
	if .Failed in r.flags { return }
	d := description
	if settings := r.stage.spec.settings; settings != nil {
		if settings.textures != nil {
			if d.textures != nil { panic("Textures supplied twice for this draw") }
			for pair in settings.textures {
				if pair.texture == nil { panic("Bind consecutive texture slots from zero") }
			}
			d.textures, settings.textures = settings.textures, nil
		}
		if settings.resources != nil {
			if d.resources != nil { panic("Resources supplied twice for this draw") }
			d.resources, settings.resources = settings.resources, nil
		}
		d.clip = settings.clip
		if d.clip != nil && (d.clip.area.w == 0 || d.clip.area.h == 0) { return }
	}
	batch, ok := reserve_draws(r.stage, 1)
	if !ok { r.flags += {.Failed}; return }
	batch[0] = d
}

// The packer and destination size are specialized at the call site
Pack_Input :: struct($Game: typeid) {
	game: ^Game,
	frame: ^Frame,
	camera: u8,
	unculled: bool,
	data: ^Render_Data,
}

// Close the scope even when mapping or packing fails
@(private)
end_upload :: proc(
	$pack: proc "contextless" (input: Pack_Input($Game), dst: ^[$N]$T) -> int,
) -> bool {
	r := render_scope()
	defer end_scope()
	if .Failed in r.flags || .Cancelled in r.flags { return false }
	u := r.upload
	if u == nil || u.payload != typeid_of([N]T) || u.source != nil {
		panic("Declare a matching upload destination before ending with a packer")
	}
	input := Pack_Input(Game){state(Game), frame(), r.camera, .Unculled in r.flags, r.data}
	if r.frame.cmd == nil { r.flags += {.Failed}; return false }
	dst := cast(^[N]T)map_storage(u.storage)
	if dst == nil { r.flags += {.Failed}; return false }
	_, ok := finish_count(r.frame, u.storage, pack(input, dst), N, size_of(T))
	if !ok { r.flags += {.Failed} }
	return ok
}

Region :: struct {x, y, width, height: f32}

frame_viewport :: proc() -> Region {
	f := frame()
	return {0, 0, f32(f.width), f32(f.height)}
}

@(private)
Pass_Settings :: struct {
	textures: []Texture_Binding,
	resources: ^Resources,
	extent: [2]i32,
	clip: ^Clip,
	region: Region,
	color: [4]f32,
	resolve: Texture,
}

@(private)
pass_settings :: proc(before_draws := true) -> ^Pass_Settings {
	r := render_scope()
	if .Failed in r.flags { return nil }
	if r.stage == nil { target() }
	if r.stage == nil { return nil }
	if before_draws && r.stage.count != 0 { panic("Set pass options before submitting draws") }
	if r.stage.spec.settings == nil { r.stage.spec.settings = create(Pass_Settings) }
	return r.stage.spec.settings
}

viewport :: proc(region: Region) {
	if !(region.width > 0 && region.height > 0) { panic("Expected a positive viewport size") }
	if settings := pass_settings(); settings != nil { settings.region = region }
}

clear_color :: proc(color: [4]f32) {
	if settings := pass_settings(); settings != nil {
		render_scope().stage.spec.load = .CLEAR
		settings.color = color
	}
}

resolve :: proc(destination: Texture) {
	if settings := pass_settings(); settings != nil {
		source := render_scope().stage.spec.target
		if source == nil || destination == nil || source == destination {
			panic("Resolve requires distinct multisampled and single sample targets")
		}
		settings.resolve = destination
	}
}

drawing_region :: proc() -> Region {
	stage := render_scope().stage
	if stage != nil && stage.spec.settings != nil {
		s := stage.spec.settings
		if s.region.width > 0 { return s.region }
		if s.extent.x > 0 { return {0, 0, f32(s.extent.x), f32(s.extent.y)} }
	}
	return frame_viewport()
}

Depth_Options :: struct {
	preserve: bool,
	discard_after: bool,
}

depth :: proc(image: Texture, options: Depth_Options = {}) {
	if image == nil { panic("Depth requires an attachment") }
	if pass_settings() == nil { return }
	s := &render_scope().stage.spec
	s.depth = image
	s.depth_load = options.preserve ? .LOAD : .CLEAR
	s.depth_store = options.discard_after ? .DONT_CARE : .STORE
}

preserve :: proc(image: Texture = nil) {
	target(image, {load=.LOAD})
}
