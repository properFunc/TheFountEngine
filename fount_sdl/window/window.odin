package window

import sdl "vendor:sdl3"
import window_data "data"

when #config(FOUNT_LINK_SDL, false) {
	foreign import lib "system:fount_sdl"

	@(link_prefix = "fount_sdl_")
	foreign lib {
		open :: proc "contextless" (title: cstring, width, height: i32) -> ^window_data.Window ---
		close :: proc "contextless" (window: ^window_data.Window) ---
	}
} else {
	// Open one window on the main thread and close it on the same thread
	@(export, link_name = "fount_sdl_open")
	open :: proc "contextless" (title: cstring, width, height: i32) -> ^window_data.Window {
		if !sdl.Init(sdl.INIT_VIDEO) {
			sdl.Quit()
			return nil
		}

		window := sdl.CreateWindow(title, width, height, {.VULKAN})
		if window == nil {
			sdl.Quit()
		}
		return window
	}

	@(export, link_name = "fount_sdl_close")
	close :: proc "contextless" (window: ^window_data.Window) {
		sdl.DestroyWindow(window)
		sdl.Quit()
	}
}
