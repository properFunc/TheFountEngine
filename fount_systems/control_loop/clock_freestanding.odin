package control_loop

import "core:time"
import sdl "vendor:sdl3"

tick_now :: proc() -> time.Tick {
	return time.Tick{i64(sdl.GetTicksNS())}
}

sleep :: proc(wait: time.Duration) {
	sdl.DelayNS(u64(wait))
}
