#+build !freestanding
package fount_api

import "core:testing"
import sdl "vendor:sdl3"

@(test)
uniform_runs :: proc(t: ^testing.T) {
	a := [2]u32{1,2}
	b := a
	c := [2]u32{1,3}
	state: Uniform_State
	testing.expect(t, uniform_changed(&state.vertex[0], uniform(&a)))
	testing.expect(t, !uniform_changed(&state.vertex[0], nil))
	testing.expect(t, !uniform_changed(&state.vertex[0], uniform(&b)))
	testing.expect(t, uniform_changed(&state.vertex[1], uniform(&b)))
	testing.expect(t, uniform_changed(&state.fragment, uniform(&a)))
	testing.expect(t, uniform_changed(&state.compute, uniform(&a)))
	testing.expect(t, uniform_changed(&state.vertex[0], uniform(&c)))
	testing.expect(t, uniform_changed(&state.vertex[0], uniform(&c[0])))
	testing.expect(t, uniform_changed(&state.vertex[0], uniform(&a)))
}

@(test)
scope_dependencies :: proc(t: ^testing.T) {
	a := (^sdl.GPUBuffer)(uintptr(1))
	b := (^sdl.GPUBuffer)(uintptr(2))
	r := Resources{vertex={.Frame}, fragment={.Scene}}
	r.buffers[.Frame], r.buffers[.Scene] = a, b
	draws := [?]Draw{{resources=&r}}
	stages := [?]Stage{{target=(^sdl.GPUTexture)(uintptr(1)),draws=draws[:]}}
	order: [1]int
	testing.expect(t, plan(stages[:], order[:]))
	testing.expect(t, reads(&stages[0], a) && reads(&stages[0], b))
	r.fragment = {}
	testing.expect(t, !reads(&stages[0], b))
	r.fragment = {.Material}
	testing.expect(t, !plan(stages[:], order[:]))
	r.fragment = {.Scene}
	draws[0].storage = b
	testing.expect(t, !plan(stages[:], order[:]))
}

scope_updates :: proc(t: ^testing.T, device: ^sdl.GPUDevice) {
	stream: Stream([4]f32, {.GRAPHICS_STORAGE_READ})
	if !testing.expect(t, create_stream(&stream, Graphics(device))) { return }
	defer release_stream(&stream)
	value := [4]f32{1,0,0,1}
	for i in 0..<3 {
		frame := Frame{cmd=sdl.AcquireGPUCommandBuffer(device)}
		if !testing.expect(t, frame.cmd != nil) { return }
		if i == 2 { value[1] = 1 }
		group := begin_uploads(&frame)
		ok := write_scope(&group, &stream, &value, i == 2)
		testing.expect(t, ok && (group.pass != nil) == (i != 1))
		end_uploads(&group)
		if !testing.expect(t, sdl.SubmitGPUCommandBuffer(frame.cmd)) { return }
	}
}
