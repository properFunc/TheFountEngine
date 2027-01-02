#+build !freestanding
package fount_api

import "core:testing"
import sdl "vendor:sdl3"

@(test)
prepare_replacement :: proc(t: ^testing.T) {
	a := Program{handle=Handle(uintptr(1)), camera=true, key=2}
	b := Program{handle=Handle(uintptr(2)), key=1}
	textures := [?]Texture_Binding{{texture=Texture(uintptr(3))}}
	buffer := (^sdl.GPUBuffer)(uintptr(4))
	r := Resources{vertex={.Instance}, fragment={.Material}}
	r.buffers[.Instance], r.buffers[.Material] = buffer, buffer
	value := u32(10)
	draws := [?]Draw{
		draw(a, 6, resources=&r, textures=textures[:], vertex=uniform(&value), reorderable=true),
		draw(b, 6, resources=&r, textures=textures[:], reorderable=true),
		draw(a, 3),
		draw(b, 3, reorderable=true),
	}
	stages := [?]Stage{render(nil, draws[:])}
	p: Prepared
	defer release(&p)
	if !testing.expect(t, prepare(&p, stages[:])) { return }
	testing.expect(t, p.commands[0].pipeline == b.handle && p.commands[1].pipeline == a.handle)
	testing.expect(t, p.commands[1].world && p.commands[1].vertex1 && !p.commands[1].vertex0)
	testing.expect(t, p.commands[2].pipeline == a.handle && p.commands[3].pipeline == b.handle)
	testing.expect(t, len(p.uniforms) == 1 && len(p.textures) == 1 && len(p.buffers) == 2)
	testing.expect(t, draws[0].pipeline == a.handle)
	textures[0].texture = Texture(uintptr(5))
	r.buffers[.Material] = nil
	testing.expect(t, !prepare(&p, stages[:]))
	testing.expect(t, p.textures[0].texture == Texture(uintptr(3)) && p.buffers[1] == buffer)
	r.buffers[.Material] = (^sdl.GPUBuffer)(uintptr(6))
	testing.expect(t, prepare(&p, stages[:]))
	testing.expect(t, p.textures[0] == textures[0] && p.buffers[1] == r.buffers[.Material])
	testing.expect(t, !prepare(&p, {render(nil, {draw(nil, 3)})}))
	testing.expect(t, len(p.commands) == 4)
}

@(test)
packed_buffer_prefix :: proc(t: ^testing.T) {
	full := Resources{vertex={.Frame, .Scene}, fragment={.Frame, .Scene}}
	full.buffers[.Frame] = (^sdl.GPUBuffer)(uintptr(1))
	full.buffers[.Scene] = (^sdl.GPUBuffer)(uintptr(2))
	short := full
	short.vertex, short.fragment = {.Frame}, {.Frame}
	changed := short
	changed.buffers[.Frame] = (^sdl.GPUBuffer)(uintptr(3))
	pipeline := Handle(uintptr(4))
	draws := [?]Draw{
		draw(pipeline, 3, resources=&full),
		draw(pipeline, 3, resources=&short),
		draw(pipeline, 3, resources=&full),
		draw(pipeline, 3, resources=&changed),
		draw(pipeline, 3, resources=&full),
	}
	p: Prepared
	defer release_prepared(&p)
	if !testing.expect(t, prepare(&p, {render(nil, draws[:]), render(nil, draws[:1])})) { return }
	for n, i in ([6]u8{2,0,0,1,2,2}) {
		testing.expect(t, p.commands[i].vertex_buffers == n && p.commands[i].fragment_buffers == n)
	}
}

@(test)
indirect_draw_dependency :: proc(t: ^testing.T) {
	args := (^sdl.GPUBuffer)(uintptr(1))
	dispatch := Compute{pipeline=(^sdl.GPUComputePipeline)(uintptr(2)), output=args, groups={1,1,1}}
	r := Resources{indirect=args, indirect_offset=16}
	draws := [?]Draw{draw(Handle(uintptr(3)), 6, resources=&r), draw(Handle(uintptr(4)), 3)}
	stages := [?]Stage{{compute=&dispatch, group=2}, render(Texture(uintptr(5)), draws[:], group=1)}
	p: Prepared
	defer release_prepared(&p)
	if !testing.expect(t, prepare(&p, stages[:])) { return }
	testing.expect(t, p.passes[0].compute.output == args && p.passes[1].end == 2)
	testing.expect(t, len(p.buffers) == 1 && p.buffers[0] == args)
	testing.expect(t, p.commands[0].instances == 0 && p.commands[0].first == 16)
	testing.expect(t, p.commands[1].instances == 1)
	r.indirect_offset = 3
	testing.expect(t, !prepare(&p, stages[:]))
}
