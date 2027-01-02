#+build !freestanding
package fount_api

import "core:testing"
import sdl "vendor:sdl3"

@(test)
ordered_barriers :: proc(t: ^testing.T) {
	target := (^sdl.GPUTexture)(uintptr(1))
	depth := (^sdl.GPUTexture)(uintptr(2))
	other := (^sdl.GPUTexture)(uintptr(3))
	draws := [?]Draw{{group=3},{group=1},{group=3},{},{group=2},{group=1}}
	read := [?]Draw{{textures={{texture=target}}}}
	stages := [?]Stage{
		{group=3,target=target,depth=depth,draws=draws[:]},
		{group=2,target=other,draws=read[:]},
		{group=1,target=(^sdl.GPUTexture)(uintptr(4)),depth=depth},
	}
	order: [7]int
	testing.expect(t, !plan(stages[:], order[:6]))
	testing.expect(t, plan(stages[:], order[:]))
	testing.expect(t, stages[0].group == 3 && stages[1].group == 1 && stages[2].group == 2)
	testing.expect(t, order == [7]int{1,0,2,3,5,4,0})
	testing.expect(t, conflict(&stages[2], &stages[0]))
	stages[0].group = 0
	stages[1].depth = nil
	testing.expect(t, plan(stages[:], order[:]))
	testing.expect(t, stages[0].target == target)
}

@(test)
compute_dependencies :: proc(t: ^testing.T) {
	a := (^sdl.GPUBuffer)(uintptr(1))
	b := (^sdl.GPUBuffer)(uintptr(2))
	c := (^sdl.GPUBuffer)(uintptr(3))
	first := Compute{input=a,output=b}
	second := Compute{input=b,output=c}
	x, y := Stage{compute=&first}, Stage{compute=&second}
	consumer := Stage{draws={{storage=b}}}
	testing.expect(t, conflict(&x, &consumer) && conflict(&consumer, &x))
	testing.expect(t, conflict(&x, &y) && conflict(&y, &x))
	testing.expect(t, !conflict(&consumer, &y))
	second.output = b
	second.input = a
	testing.expect(t, conflict(&x, &y))
}
