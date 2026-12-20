<p align="center">
  <img src="docs/logo.svg" width="96" height="96" alt="plumb logo" />
</p>

<h1 align="center">plumb</h1>

**A deterministic 2D rigid-body physics engine (rotating boxes, circles, Coulomb friction, box stacking) in pure Q16.16 fixed-point, written in [Rattle](https://github.com/anthropics/rattle) and machine-checked to be free of overflow, division by zero, out-of-bounds access, panics and non-termination.**

Built for rollback netcode, headless simulation and replay verification. The whole CLI (engine, benchmark, JSONL pipe, software renderer) is one static x86-64 Linux binary of about 394 kB.

<p align="center">
  <img src="docs/plumb_demo.gif" width="460" alt="plumb v0.1: 20-row standing OBB pyramid (600 ticks) and 5,000-body funnel cascade" />
</p>

> Rattle is a research preview released on 2026-12-17. Everything below that says "proved" means "accepted by the Rattle/AnTT toolchain", and rests on [its trusted base](https://github.com/anthropics/rattle/blob/main/rattle/docs/THREAT_MODEL.md). `plumb` is v0.1 and has not been used in a shipped game.

## What is proved, and what is not

The build is the proof: `bazel build //cli:plumb` fails unless every proof obligation checks. The last clean run is recorded in [`proofs/`](proofs/), and [`scripts/verify_clean.sh`](scripts/verify_clean.sh) reproduces it.

**Proved, for every input** (all of `core/`, where every function is `#[total]`):

- **No integer overflow, no division by zero, no out-of-range shift or cast, no out-of-bounds index, no panic.** Rattle inserts no run-time checks for these; each one is a proof obligation.
- **Termination.** Every loop has a decreasing measure, so `World::step` always returns.
- **No undefined behavior in the whole executable**, with 0 axioms, 0 `unsafe`, 0 `unproved` modules and no foreign code.
- **Value ranges.** 42 `ghost` invariants on `Body`, `BodyCache`, `VelState`, `Contact` and `World` bound every stored quantity: a body's centre stays inside the arena, speeds stay under `MAX_VEL`, angles stay in `[0, 65536)`, and so on. They cost 0 bytes at run time.
- **Snapshot/restore round trip.** `World::snapshot_restore_roundtrip` is proved to leave the persistent state exactly as it was: tick, bodies, contacts (with the warm-start impulses they carry), gravity and iteration count. `snapshot` and `restore` each have an exact contract. Planting a bug in either (for example, not restoring the contacts) makes the build fail.
- **Integer square root:** `isqrt_u64(n)` returns `r` with `r² ≤ n < (r+1)²`.
- The simulation core contains **no floating-point code**, so results do not depend on FPU modes or compiler float flags.

**Not proved:**

- **Physical correctness.** `World::step` has no functional specification. Nothing proves that contacts are found, that bodies do not interpenetrate, or that momentum or energy behave. The solver is tested, not verified.
- **Determinism of `step`.** The round-trip theorem says a restored world has the same persistent state. It does not say that `step` depends on nothing else (the scratch buffers are rebuilt, and nothing proves `step` ignores their old contents), and it says nothing about the checksum. `plumb verify-replay` *tests* that snapshot → run on → restore → re-run gives the same checksum as a straight run. That part is a test on one scene, not a theorem.
- **Tunneling.** There is no continuous collision detection. A small, fast body can pass through another body in one step. Only the arena boundary is safe: positions are clamped to it.
- **Cross-platform behaviour.** Rattle targets x86-64 Linux only, so `plumb` has exactly one platform. Integer-only math should port cleanly, but that is untested.
- **The CLI.** `cli/` uses Rattle's Rust dialect, which is proved memory-safe but may panic (for example on bad arguments).

**How the proofs are obtained — read this before trusting the engine with more than it claims:**

- Most of the safety comes from **clamping**. Inputs and intermediate values are clamped into proved ranges (`clamp_i64`, `fp_mul_clamped`). A clamp never overflows, but in an extreme scene it silently changes the physics instead.
- There are **hand-written run-time guards** such as `if id < n { ... }` and early `return`s when a buffer is shorter than expected. They make the index proofs trivial; if one ever fired, that contact or step would be skipped silently. So "no compiler-inserted bounds checks" is true, "zero run-time checks" is not.

## Stacking

`plumb stack-test ROWS TICKS` rests the benchmark's box pyramid (16×16-unit boxes, no wrecking ball) and reports how far it moved. Measured with the default 4 solver iterations at `dt = 1/64`:

| Pyramid | Result | Top box drift | Largest drift of any box | Largest tilt (of 65536 per turn) |
|---|---|---|---|---|
| 10 rows, 600 ticks | STANDING | dx=-0.1322 dy=1.5327 | dx=0.1509 dy=1.5327 | 18 |
| **20 rows, 600 ticks** | **STANDING** | dx=-0.5539 dy=3.2386 | dx=1.1360 dy=3.2386 | 25 |
| 20 rows, 6000 ticks | DRIFTED | dx=5.3277 dy=3.2180 | dx=5.3277 dy=3.2180 | 24 |
| 30 rows, 600 ticks | DRIFTED | dx=-4.4884 dy=5.7893 | dx=8.8220 dy=5.7893 | 246 |
| 40 rows, 600 ticks | COLLAPSED | dx=-301.1061 dy=504.6356 | dx=466.7169 dy=597.5803 | 26800 |

So a 20-row pyramid holds for 600 ticks (about 9.4 s), which the previous revision could not do: in the same test its top box ended 197 units lower, with the pyramid collapsed. It is not rock solid: over 6000 ticks the 20-row pyramid stays upright but creeps sideways, and 30 rows and more do not hold. Box2D was not run on this test, so this is not a comparison.

How a step works now: gravity is applied to velocities; contacts are found where the bodies are; each contact point inherits last step's impulses from the nearest contact point of the same pair (warm starting); 4 sequential-impulse passes run with a push-out term for overlaps; bodies move; 4 more passes run without the push-out term so that fixing an overlap adds no energy.

## Benchmark vs. Box2D v3

**`plumb` is slower than Box2D v3 in every scene measured**, by about 4× where boxes are stacked and about 1.3× in the loose cascades:

| Scene | Box2D v3 (default) | Box2D v3 (CCD off) | plumb | plumb vs. Box2D default |
|---|---:|---:|---:|---:|
| `pyramid_210` (20-row box pyramid + ball, N=211) | 89.2 µs/step | 92.5 µs/step | **374.3 µs/step** | 4.20× slower |
| `pyramid_820` (40-row box pyramid + ball, N=821) | 312.8 µs/step | 319.0 µs/step | **1268.3 µs/step** | 4.05× slower |
| `mixed_5000` (5,000 boxes + circles) | 3015.9 µs/step | 3084.9 µs/step | **4082.4 µs/step** | 1.35× slower |
| `mixed_10000` (10,000 boxes + circles) | 7769.5 µs/step | 7949.7 µs/step | **10160.5 µs/step** | 1.31× slower |

<p align="center">
  <img src="docs/plumb_vs_box2d.png" width="540" alt="plumb v0.1 verification summary and Box2D v3 benchmark comparison" />
</p>

Best of 7 runs each, single thread, 300 steps, `dt = 1/64 s`, on an Intel(R) Core(TM) i5-10400F CPU @ 2.90GHz under WSL2, Linux 6.18.58.1-microsoft-standard-WSL2. Reproduce with `./bench/run_bench.sh` (see [`bench/README.md`](bench/README.md)). Run-to-run variation on this machine is around 10%.

The scenes are the same, the work per step is not:

| Per `step(dt = 1/64)` | Box2D v3 (`bench/box2d_bench.c`) | plumb |
|---|---|---|
| Solver | soft step: 4 substeps, each integrate + solve + relax | 4 solve passes, move, 4 relax passes |
| Warm starting | yes | yes |
| Continuous collision (CCD) | on by default (second row: off) | none |
| Broadphase | dynamic AABB tree, any world size | uniform grid over a fixed 1000×1000 arena |
| Shapes | polygons (≤ 8 vertices, rounded), capsules, circles, segments, joints | boxes and circles only |
| Arithmetic | `float`, SIMD contact solver | `i64` fixed-point, scalar |
| Sleeping | disabled for the benchmark | none |

Box2D is a complete production engine and it is faster. What `plumb` offers instead is in the section above: integer-only arithmetic and a machine-checked absence of crashes.

On determinism: **Box2D v3.1+ is itself deterministic across platforms** (a tested, first-class feature) and has its own snapshot system for rollback. `plumb`'s difference is not "deterministic vs. not".

## Quick start

### Try the prebuilt static binary (x86-64 Linux / WSL2, AVX2)

```bash
curl -sSfL https://github.com/smol-hu/plumb/releases/latest/download/plumb-linux-x86_64 -o plumb
chmod +x plumb
./plumb stack-test 20 600
./plumb verify-replay 2000 300
./plumb bench
```

> Prebuilt binaries are provided for convenience. To verify the proofs yourself from source, build with Rattle below.

### Build and verify from source

Requires x86-64 Linux (x86-64-v3 / AVX2), Bazelisk (`bazel`), and a bootstrapped [Rattle](https://github.com/anthropics/rattle) checkout at `../rattle/rattle` (see `MODULE.bazel`).

```bash
# 1. Check every contract and proof in the core
bazel build //core:plumb_core

# 2. Build the verified whole-program -O3 executable
bazel build //cli:plumb

# 3. Test rollback: snapshot at tick 150, run on, restore, re-run, compare checksums
./bazel-bin/cli/plumb verify-replay 2000 300

# 3b. Rest a 20-row box pyramid for 600 ticks and report its drift
./bazel-bin/cli/plumb stack-test 20 600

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
- Stacks taller than about 20 boxes do not hold with the default 4 iterations.
- Slower than Box2D v3 (see the benchmark).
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
