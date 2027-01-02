package fount_api

import sdl "vendor:sdl3"

// Owns the sorted commands and bindings, borrows GPU handles and uniform payloads
Prepared :: struct {
	max_camera: u8,
	passes: []Prepared_Pass,
	commands: []Command,
	uniforms: [][]u8,
	textures: []Texture_Binding,
	buffers: []^sdl.GPUBuffer,
}

Prepared_Pass :: struct {
	target, depth: Texture,
	load, depth_load: sdl.GPULoadOp,
	depth_store: sdl.GPUStoreOp,
	settings: ^Pass_Settings,
	transfer: ^Texture_Transfer,
	end: int,
	compute: Compute,
}

// Zero instances marks an indirect command with a byte offset in first
Command :: struct {
	clip: ^Clip,
	pipeline: Handle,
	vertices, instances, first: u32,
	textures: u32,
	vertex_buffers, fragment_buffers, camera: u8,
	vertex0, vertex1, fragment, world, batched: bool,
}

@(private)
allocate :: proc "contextless" (dst: ^[]$T, n: int, q: ^Frame_Queue = nil) -> bool {
	if q != nil {
		dst^ = reserve_storage(q, T, n) or_return
		return true
	}
	if n == 0 { return true }
	ptr := sdl.calloc(uint(n), size_of(T))
	if ptr == nil { return false }
	dst^ = (cast([^]T)ptr)[:n]
	return true
}

release_prepared :: proc "contextless" (p: ^Prepared) {
	sdl.free(raw_data(p.passes))
	sdl.free(raw_data(p.commands))
	sdl.free(raw_data(p.uniforms))
	sdl.free(raw_data(p.textures))
	sdl.free(raw_data(p.buffers))
	p^ = {}
}

// Build a replacement before retiring the current plan
prepare :: proc "contextless" (out: ^Prepared, stages: []Stage) -> (ok: bool) {
	next: Prepared
	defer if !ok { release_prepared(&next) }
	work: []Stage
	order: []int
	defer sdl.free(raw_data(work))
	defer sdl.free(raw_data(order))
	n := 0
	for &s in stages { n += len(s.draws) }
	if !allocate(&work, len(stages)) || !allocate(&order, n) { return false }
	copy(work, stages)
	if !plan(work, order, true) { return false }

	if !pack_plan(&next, work, order, nil) { return false }
	release_prepared(out)
	out^ = next
	return true
}

@(private)
Binding_Pools :: struct {
	uniforms: [][]u8,
	textures: []Texture_Binding,
	buffers: []^sdl.GPUBuffer,
}

@(private)
release_bindings :: proc "contextless" (p: ^Binding_Pools) {
	sdl.free(raw_data(p.uniforms))
	sdl.free(raw_data(p.textures))
	sdl.free(raw_data(p.buffers))
}

// Only offsets survive growth until packing publishes the final slices
@(private)
grow_pool :: proc "contextless" (pool: ^[]$T, needed: int) -> bool {
	if needed < 0 { return false }
	if needed <= len(pool) { return true }
	limit :: max(int)/size_of(T)
	if needed > limit { return false }
	capacity := max(8, len(pool))
	for capacity < needed {
		if capacity > limit/2 { capacity = needed; break }
		capacity *= 2
	}
	ptr := sdl.realloc(raw_data(pool^), uint(capacity*size_of(T)))
	if ptr == nil { return false }
	pool^ = (cast([^]T)ptr)[:capacity]
	return true
}

@(private)
pack_plan :: proc "contextless" (p: ^Prepared, work: []Stage_Of($T), order: []int, q: ^Frame_Queue) -> (ok: bool) {
	count := len(order)
	when T == ^Draw { count = q.draw_count }
	if !allocate(&p.passes, len(work), q) || !allocate(&p.commands, count, q) { return false }
	owned: Binding_Pools
	pools := &owned
	if q != nil { pools = &q.bindings }
	defer if !ok && q == nil { release_bindings(&owned) }

	src, at, u, t, b := 0, 0, 0, 0, 0
	for &s, i in work {
		bound: []Texture_Binding
		vertex, fragment: Buffer_Slots
		for j in 0..<len(s.draws) {
			d: ^Draw
			when T == Draw { d = &s.draws[order[src+j]] } else { d = s.draws[j] }
			if d.instances == 0 || d.vertices == 0 { continue }
			if d.pipeline == nil || u64(len(d.textures)) > u64(max(u32)) { return false }
			for bytes in ([3][]u8{d.vertex[0], d.vertex[1], d.fragment}) {
				if len(bytes) == 0 { continue }
				if !grow_pool(&pools.uniforms, u+1) { return false }
				pools.uniforms[u] = bytes
				u += 1
			}
			textures: u32
			if !same_bindings(bound, d.textures) {
				bound = d.textures
				textures = u32(len(bound))
				if !grow_pool(&pools.textures, t+len(bound)) { return false }
				t += copy(pools.textures[t:], bound)
			}
			vb := pack_buffers(d, &vertex, true, &pools.buffers, &b) or_return
			fb := pack_buffers(d, &fragment, false, &pools.buffers, &b) or_return
			p.max_camera = max(p.max_camera, d.camera)
			p.commands[at] = {clip=d.clip, pipeline=d.pipeline, camera=d.camera, vertices=d.vertices, instances=d.instances,
				first=d.first, world=d.world, batched=d.batched, vertex0=len(d.vertex[0])>0,
				vertex1=len(d.vertex[1])>0, fragment=len(d.fragment)>0, textures=textures,
				vertex_buffers=vb, fragment_buffers=fb}
			if r := d.resources; r != nil && r.indirect != nil {
				if !grow_pool(&pools.buffers, b+1) { return false }
				pools.buffers[b] = r.indirect
				b += 1
				p.commands[at].instances = 0
				p.commands[at].first = r.indirect_offset
			}
			at += 1
		}
		src += len(s.draws)
		pass := &p.passes[i]
		pass^ = {target=s.target, depth=s.depth, load=s.load, depth_load=s.depth_load,
			depth_store=s.depth_store, settings=s.settings, transfer=s.transfer, end=at}
		if s.compute != nil { pass.compute = s.compute^ }
	}
	p.commands = p.commands[:at]
	p.uniforms = pools.uniforms[:u]
	p.textures = pools.textures[:t]
	p.buffers = pools.buffers[:b]
	return true
}

@(private)
pack_buffers :: proc "contextless" (
	d: ^Draw, bound: ^Buffer_Slots, $vertex: bool, pool: ^[]^sdl.GPUBuffer, at: ^int,
) -> (count: u8, ok: bool) {
	n := 0
	changed := false
	when vertex {
		if d.storage != nil {
			changed = bound[0] != d.storage
			bound[0], n = d.storage, 1
		}
	}
	if r := d.resources; r != nil {
		for scope in Scope {
			when vertex {
				if scope not_in r.vertex { continue }
			} else {
				if scope not_in r.fragment { continue }
			}
			buffer := r.buffers[scope]
			if bound[n] != buffer {
				bound[n] = buffer
				changed = true
			}
			n += 1
		}
	}
	if !changed { return 0, true }
	if !grow_pool(pool, at^+n) { return 0, false }
	copy(pool^[at^:], bound[:n])
	at^ += n
	return u8(n), true
}

execute_prepared :: proc "contextless" (frame: ^Frame, p: ^Prepared) -> bool {
	if frame.cmd == nil || p == nil { return false }
	if int(p.max_camera) >= max(1, len(frame.cameras)) { return false }
	if frame.target == nil {
		for &stage in p.passes {
			if stage.transfer == nil && stage.target == nil && stage.compute.pipeline == nil { return false }
		}
	}
	uniforms: Uniform_State
	at, u, t, b := 0, 0, 0, 0
	for &stage in p.passes {
		if stage.transfer != nil { transfer_texture(frame, stage.transfer); continue }
		if stage.compute.pipeline != nil {
			dispatch(frame, &stage.compute, &uniforms)
			continue
		}
		target := stage.target != nil ? stage.target : frame.target
		pass := begin_pass(frame, target, stage.load, stage.depth, stage.depth_load, stage.depth_store, stage.settings)
		defer end_pass(&pass)
		for &c in p.commands[at:stage.end] {
			apply_clip(&pass, frame, stage.settings, c.clip)
			vertex: [2][]u8
			fragment: []u8
			if c.vertex0 { vertex[0] = p.uniforms[u]; u += 1 }
			if c.vertex1 { vertex[1] = p.uniforms[u]; u += 1 }
			if c.fragment { fragment = p.uniforms[u]; u += 1 }
			push_draw_uniforms(frame, &uniforms, vertex, fragment, c.camera, c.world, c.batched, &c.first)
			if c.vertex_buffers != 0 {
				sdl.BindGPUVertexStorageBuffers(pass.raw, 0, &p.buffers[b], u32(c.vertex_buffers))
				b += int(c.vertex_buffers)
			}
			if c.fragment_buffers != 0 {
				sdl.BindGPUFragmentStorageBuffers(pass.raw, 0, &p.buffers[b], u32(c.fragment_buffers))
				b += int(c.fragment_buffers)
			}
			end := t + int(c.textures)
			indirect: ^sdl.GPUBuffer
			if c.instances == 0 {
				indirect = p.buffers[b]
				b += 1
			}
			draw_now(&pass, c.pipeline, c.vertices, c.instances, p.textures[t:end], indirect=indirect, indirect_offset=c.first)
			t = end
		}
		at = stage.end
	}
	return true
}
