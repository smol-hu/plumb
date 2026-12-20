# plumb

**A deterministic 2D rigid-body physics engine (rotating boxes, circles, Coulomb friction, box stacking) in pure Q16.16 fixed-point, written in [Rattle](https://github.com/anthropics/rattle) and machine-checked to be free of overflow, division by zero, out-of-bounds access, panics and non-termination.**

Built for rollback netcode, headless simulation and replay verification. The whole CLI (engine, benchmark, JSONL pipe, software renderer) is one static x86-64 Linux binary of about 377 kB.

> Rattle is a research preview released on 2026-12-17. Everything below that says "proved" means "accepted by the Rattle/AnTT toolchain", and rests on [its trusted base](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md). `plumb` is v0.1 and has not been used in a shipped game.

## What is proved, and what is not

The build is the proof: `bazel build //cli:plumb` fails unless every proof obligation checks. The last clean run is recorded in [`proofs/`](proofs/), and [`scripts/verify_clean.sh`](scripts/verify_clean.sh) reproduces it.

**Proved, for every input** (all of `core/`, where every function is `#[total]`):

- **No integer overflow, no division by zero, no out-of-range shift or cast, no out-of-bounds index, no panic.** Rattle inserts no run-time checks for these; each one is a proof obligation.
- **Termination.** Every loop has a decreasing measure, so `World::step` always returns.
- **No undefined behavior in the whole executable**, with 0 axioms, 0 `unsafe`, 0 `unproved` modules and no foreign code.
- **Value ranges.** 41 `ghost` invariants on `Body`, `BodyCache`, `VelState`, `Contact` and `World` bound every stored quantity: a body's centre stays inside the arena, speeds stay under `MAX_VEL`, angles stay in `[0, 65536)`, and so on. They cost 0 bytes at run time.
- **One functional specification:** `isqrt_u64(n)` returns `r` with `r² ≤ n < (r+1)²`.
- The simulation core contains **no floating-point code**, so results do not depend on FPU modes or compiler float flags.

**Not proved:**

- **Physical correctness.** `World::step` has no functional specification. Nothing proves that contacts are found, that bodies do not interpenetrate, or that momentum or energy behave. The solver is tested, not verified.
- **Determinism and rollback equality.** `plumb verify-replay` *tests* that snapshot → restore → re-step reproduces the same checksum on one scene. That is a run-time test, not a theorem.
- **Tunneling.** There is no continuous collision detection. A small, fast body can pass through another body in one step. Only the arena boundary is safe: positions are clamped to it.
- **Cross-platform behaviour.** Rattle targets x86-64 Linux only, so `plumb` has exactly one platform. Integer-only math should port cleanly, but that is untested.
- **The CLI.** `cli/` uses Rattle's Rust dialect, which is proved memory-safe but may panic (for example on bad arguments).

**How the proofs are obtained — read this before trusting the engine with more than it claims:**

- Most of the safety comes from **clamping**. Inputs and intermediate values are clamped into proved ranges (`clamp_i64`, `fp_mul_clamped`). A clamp never overflows, but in an extreme scene it silently changes the physics instead.
- There are **hand-written run-time guards** such as `if id < n { ... }` and early `return`s when a buffer is shorter than expected. They make the index proofs trivial; if one ever fired, that contact or step would be skipped silently. So "no compiler-inserted bounds checks" is true, "zero run-time checks" is not.

## Benchmark vs. Box2D v3

Numbers are being re-measured for this revision; see [`LAUNCH_NOTES.md`](LAUNCH_NOTES.md) for the current, sourced figures. Read them with these differences in mind — the two engines do **not** do the same work per step:

| Per `step(dt = 1/64)` | Box2D v3 (`bench/box2d_bench.c`) | plumb |
|---|---|---|
| Solver | soft-step: 4 substeps, each with integrate + solve + relax | 4 velocity iterations, 1 position pass |
| Warm starting | yes | no (planned) |
| Continuous collision (CCD) | on by default | none |
| Broadphase | dynamic AABB tree | uniform grid over a fixed 1000×1000 arena |
| Shapes | polygons (≤ 8 vertices, rounded), capsules, circles, segments, joints | boxes and circles only |
| Arithmetic | `float`, SIMD contact solver | `i64` fixed-point, scalar |
| Sleeping | disabled for the benchmark | none |

Box2D is a complete production engine; `plumb` is not. A benchmark where `plumb` is close to or ahead of Box2D mostly shows that it does less.

On determinism: **Box2D v3.1+ is itself deterministic across platforms** (a tested, first-class feature) and has its own snapshot system for rollback. `plumb`'s difference is not "deterministic vs. not"; it is that `plumb` uses integers only, and that its absence of crashes is machine-checked.

## Quick start

Requires x86-64 Linux (x86-64-v3 / AVX2), Bazelisk (`bazel`), and a bootstrapped [Rattle](https://github.com/anthropics/rattle) checkout at `../rattle/rattle` (see `MODULE.bazel`).

```bash
# 1. Check every contract and proof in the core
bazel build //core:plumb_core

# 2. Build the verified whole-program -O3 executable
bazel build //cli:plumb

# 3. Test rollback: snapshot at tick 150, run on, restore, re-run, compare checksums
./bazel-bin/cli/plumb verify-replay 2000 300

# 4. Benchmark next to Box2D v3 (needs ./bench/box2d_bench, see bench/README.md)
./bench/run_bench.sh

# 5. Render the showcase video (needs ffmpeg)
./scripts/render_demo.sh showcase 720 1080 1080 out/plumb_showcase.mp4
```

### Headless pipe (`plumb pipe`)

Plain-text commands on `stdin`, one JSON object per line on `stdout`. A number with a decimal point is in world units (`10.0` = 10 units); **a bare integer is a raw Q16.16 value** (`65536` = 1 unit).

```bash
printf 'init 0 98.0 4\nbox 500.0 500.0 0 0 0 10.0 10.0 1.0 0.5 0.2\nstep 60\nsnapshot\nstep 60\nrestore\nstep 60\nquit\n' \
  | ./bazel-bin/cli/plumb pipe
```

Agent instructions are in [`AGENTS.md`](AGENTS.md) and [`skills/plumb/SKILL.md`](skills/plumb/SKILL.md).

## Limits of v0.1

- Boxes and circles only; no joints, no convex polygons, no sensors, no ray casts.
- No CCD (see tunneling above) and no sleeping.
- A fixed 1000×1000 arena; half-extents between 0.25 and 50 units; speed capped at 500 units/s.
- Fixed `dt = 1/64 s`.
- x86-64 Linux only.

## Roadmap (contributions welcome)

- Ray casts and AABB queries over the grid
- Sensor shapes and sorted contact events
- Distance, spring and revolute joints
- Convex polygons up to 8 vertices
- A C ABI (`plumb.h`)
- Functional specifications for more of the engine (see "Not proved")

See [`CONTRIBUTING.md`](CONTRIBUTING.md).

## License

Apache License 2.0 — see [`LICENSE`](LICENSE).
