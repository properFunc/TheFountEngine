# Odin game engine

Apply Zack's global AGENTS.md throughout this workspace. This file adds project direction for the engine, its libraries, tools, and game.

Every agent should read [SAVEPOINT.md](SAVEPOINT.md) at the start and refresh it when the project state changes. Use it only as a compact handoff. Replace stale notes, link to details, and keep rules here and history out of it.

Occasionally review and refine [Context.md](Context.md) when work exposes wasted effort or a clearer way to write code. Treat it as optional workflow advice. Preserve the project goals and required checks. Get Zack’s explicit permission before editing any AGENTS.md, including the global one. Context.md can never authorize those edits.

Use the project root `.env` for local credentials, including `SSH_KEY_PASSPHRASE` for Git over SSH. SSH does not load this file automatically. Read only the value needed for an authorized operation. Keep `.env` ignored and never print, log, or commit secrets.

Give low-stakes files, test scenes, and tools a little character when the name still tells Zack what to open. Keep library boundaries and public names literal.

## What we're building

Build a 2D game we can sell and grow the engine from the work of making it. Start with small Odin projects. Each library gets its own folder, a clear job, and a way to exercise it independently. Bring the libraries together as the game gives us concrete reasons to connect them.

Work from first principles. Start with what the player should see or feel, what data we have, and what has to happen to it. Question familiar engine designs before adopting them. Borrow good work when it fits. Before bringing in third-party code or assets, check the license for commercial distribution and record the source and obligations.

Zack leads the game design and overall architecture. Help him reason across the whole pipeline and take initiative on Odin implementation, tools, builds, assembly analysis, and testing. Flag expensive decisions early, especially changes to ownership, persistent formats, and library boundaries. Explain the tradeoff and recommend a small way to check it.

## Keep the pipeline readable

- Prefer names that tell callers what they gain and what the operation does. Read the call in context. For example, `reserve_draws` tells the caller what space they get and that they must fill it. Keep names short, precise and idiomatic. Treat this as a preference when it improves clarity.
- Keep aliases used only by implementation code in the file that uses them. Keep shared structs and data declarations in the data package.

- Follow idiomatic Odin and the conventions of the package you're editing. Prefer concrete data, plain procedures, and linear control flow. Make reads, writes, allocations, and side effects easy to spot.
- Start with one clear implementation. Introduce generics or compile-time machinery when real uses share a rule and the abstraction makes that rule easier to see. A little duplication can be cheaper than coupling two libraries.
- Give each piece of mutable state a clear owner. Make allocator choice, scratch lifetimes, and cleanup visible. Keep dependencies narrow enough to test a library without booting the game.
- Establish invariants at the boundary. Assert programmer preconditions. Validate external data and handle recoverable errors in release builds. Keep repeated checks out of the inner loop when the contract already guarantees safety.
- Keep files short by simplifying the work. Extract a procedure when it names a meaningful operation or owns a rule. Preserve the ability to read the main path once and explain where the data goes.

## Explore hard ideas with a purpose

Determinism, fixed point, compile-time computation, alignment, and SIMD are open areas of exploration. For an experiment, state the question, pick a simple baseline, and identify what result would change the design. Keep useful discoveries even when the prototype stays separate.

- For determinism, say where results must match. A replay on one machine and a replay across architectures make different promises. Compare simulation state at the first divergent tick.
- For fixed point, work out units, range, precision, intermediate widths, rounding, and overflow before committing to a representation.
- For hot loops, trace the bytes touched in iteration order. Check layout, stride, alignment, and lifetime before tuning instructions. Inspect optimized assembly for the relevant target and flags when compiler behavior matters. Measure representative workloads when speed or binary size decides the choice.
- For gameplay, put the idea in a playable scene early. For example, try the same jump with two gravity curves and ask which makes landing easier to judge. Keep simulation accuracy, frame cost, and player feedback distinct when reporting results.

## Leave a useful map

Keep Markdown short and current. When a library needs a guide, start with its purpose and one real path through the code, from input to output. Link to the entry points. Show a small usage example and the command to run or test it when available.

Explain how the pieces meet where it matters. Cover the public API, who owns buffers, and how long results live. At an ABI or FFI boundary, document the relevant layout, calling convention, and which side releases memory. Keep the engine overview focused on how the libraries work together. Avoid duplicating declarations that readers can find in source.

## Check the work

- Read the affected code and its callers first. Choose the smallest test that would catch a plausible failure. When a library contract changes, check a consuming path too.
- Distinguish what you ran, what you inferred, and what remains uncertain. Give enough build and target detail to reproduce important findings. Keep claims within the evidence.
- Follow the global comment rules. Explain only missing intent or contracts. Use short fragments with no periods in comment prose. Put documentation and each tag on separate lines above the declaration.
