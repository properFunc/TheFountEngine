# Save point — engine setup

Zack wants a 2D game we can sell. He leads design and architecture. Grow the engine one playable need at a time.

**Done** — Git initialized on `main` with SSH access to `properFunc/TheFountEngine`. See [Context.md](Context.md) for workflow lessons. Hello World ran on Linux ARM64 with Odin dev-2026-12-nightly (0cb00f8). Verified AArch64 assembly and a little-endian ELF64 executable. Test files removed.

**Next** — Finish setup with Zack. First library still open. Pick a small game behavior and give its library a standalone test.

**Library map** — No libraries yet. As they land, link each entry point and note what it produces, who uses it, and who owns the data.

**Bench notes**
- Start with [AGENTS.md](AGENTS.md). Zack likes a concrete tradeoff and the smallest check that settles it.
- From a library folder, use `odin test .` for tests. Use `odin run .` for a runnable demo.
- For hot loops, try `odin build . -build-mode:asm -o:speed` on the demo. Look for the package and procedure name across the emitted files.
