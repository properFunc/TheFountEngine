package main

import fount "fount:fount_engine/api"

Game :: struct {}

systems: fount.Subscriptions(Game)

launch :: proc "contextless" () -> i32 {
	defer fount.release_subscriptions(&systems)
	game: Game
	hooks := fount.App_Hooks(Game){state = &game, subscriptions = &systems}
	return fount.run_app(&hooks)
}

when ODIN_OS == .Freestanding {
	@(export)
	SDL_main :: proc "c" (argc: i32, argv: [^]cstring) -> i32 {
		return fount.android_main(launch)
	}
} else {
	main :: proc() {
		if launch() != 0 { panic("Fount startup failed") }
	}
}
