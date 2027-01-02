#+build !freestanding
package pipeline

import "core:fmt"
import "core:testing"
import "core:time"
import sdl "vendor:sdl3"

@(test)
reject_invalid_header :: proc(t: ^testing.T) {
	info: sdl.GPUShaderCreateInfo
	bad: [20]u8
	testing.expect(t, !reflect(bad[:], .VERTEX, &info, true))
}

when #config(SHADER_DIR, "") != "" {
	@(test)
	fitted_bindings :: proc(t: ^testing.T) {
		code := #load(#config(SHADER_DIR, "") + "/fitted.vert")
		N :: 10000 when #config(BENCH_QUEUE, false) else 1
		start := time.tick_now()
		for _ in 0..<N {
			info: sdl.GPUShaderCreateInfo
			if !reflect(code, .VERTEX, &info, true) || info.num_uniform_buffers != 2 ||
			   info.num_storage_buffers != 1 || info.num_samplers != 0 {
				testing.expect(t, false)
				return
			}
		}
		when N > 1 { fmt.println("Reflect fitted vertex", time.tick_since(start)/N) }
	}
}
