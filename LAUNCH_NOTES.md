# Launch notes: what is safe to say

Every number or claim in a post, video or card must come from this file. Each entry names the
command that produced it. Re-run the command if the code changed after the date shown.

Status: INTERIM (2026-12-20, before the warm-starting work). Benchmark and stacking numbers are
not final; do not publish any until this line is removed.

## Safe now

| Claim | Source |
|---|---|
| Builds and verifies from a clean state: `bazel clean && bazel build //core:plumb_core //cli:plumb` exits 0 | `proofs/VERDICT-baseline-29d86a2.txt` |
| 0 axioms, 0 `unsafe`, 0 unproved modules, no foreign code | same file, sections "axioms" and "escape hatches" |
| 41 ghost invariants | same file, "what was checked" |
| The core has no floating-point code | `grep -c "f32\|f64" core/src/lib.rt` prints 0 |
| Executable is 377,328 bytes, static | same file, "verified executable" (size changes with every build: re-read it) |
| Rollback test passes on a 2000-body scene | `./bazel-bin/cli/plumb verify-replay 2000 300` prints PASS |

## Do not say

- "Formally verified physics" or "verified correct". Only the absence of overflow, division by
  zero, out-of-bounds access, panics and non-termination is proved, plus value ranges and `isqrt`.
- "Zero run-time checks" / "0 bounds". There are hand-written guards.
- "Tunneling is impossible". There is no CCD.
- "Box2D is not deterministic" or "float-dependent". Box2D v3.1+ is cross-platform deterministic.
- "Faster than Box2D" without the per-step work table from the README next to it.
- "Proved bit-exact" for rollback. It is tested by checksum.

## Old assets that must not be reused

- `docs/plumb_vs_box2d.png`: says "0 Bounds", "1.11x FASTER", "FNV-1a verified", old timings.
- `docs/plumb_demo.gif` and `out/*.mp4`: recorded with the old HUD ("OVERFLOW:PROVED 0",
  "NAN:0 BIT-EXACT", "369KB RATTLE", a hard-coded Box2D timing) and the old solver.

## The video HUD

`plumb render` now draws only values read from the running simulation: scene title, live body
count, tick, world checksum, and the measured mean step time of that run (`STEP:nnnUS`, which
includes cache effects of rendering between steps, so it is slower than `plumb bench`).
