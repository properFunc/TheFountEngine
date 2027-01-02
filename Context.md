# Context

Revisit after a repeated mistake, a noisy tool result, or a change that made review easier. Keep the observation, the adjustment, and how to tell if it helped. Retire stale advice. Project state lives in [SAVEPOINT.md](SAVEPOINT.md).

## Where the tokens went

- Hello World emitted 54 assembly files. Listing them buried the useful part. Search for the procedure label first, then read just its body. Check linked size separately when it matters.
- The full instructions already arrive in context. For a targeted edit, locate the heading on disk and read the surrounding lines. A readback caught literal `x2e` in a previous edit. Verify rendered text even when the command succeeds.

## Keep linear work together

A 60-line procedure can be easier to follow than six 10-line helpers. Separate stages with blank lines. Put a short comment above a stage when the reason is hard to infer. Keep caller contracts above the procedure. Extract a helper when it owns a rule, names a distinct operation or removes meaningful duplication.

Keep the reserved package files. Git tracks the files and future contributors can see where new work belongs.

## Review experiment

Before adding a helper, trace one input to its final write. Keep the helper if it names a rule or makes ownership clearer. If Zack has to jump between files to find a single write, try the straight-line version. Compare both against the same failure case.

These notes can change freely. Any edit to any AGENTS.md needs Zack’s explicit permission first.
