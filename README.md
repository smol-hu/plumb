# plumb

**`plumb` — A formally verified, bit-exact deterministic 2D rigid-body physics engine (rotating OBBs, circles, Coulomb friction, box stacking) written in [Anthropic Rattle](https://github.com/anthropics/rattle). Built for rollback netcode, headless RL/AI-agent simulation, and replay verification.**

---

## Why `plumb`?

Mainstream floating-point physics engines rely on IEEE-754 arithmetic where FMA contraction, compiler flags, SIMD width, or cross-CPU rounding differences can silently desynchronize replays, and where NaN, Inf, or out-of-bounds failures must be defended at runtime.

`plumb` takes a different approach: every core physics kernel in `plumb_core` is written in pure **Q16.16 fixed-point integer arithmetic** with an **integer trigonometric LUT** and formally verified in Anthropic Rattle / AnTT down to **x86-64 Linux machine bytes**.

## Formal Guarantees (Verified Down to x86-64 Machine Bytes)

- **Zero integer overflow, zero NaN, zero division-by-zero** — Pure Q16.16 fixed-point arithmetic, integer LUT trigonometry, and verified integer square root, checked under `#[total]` contracts with zero floating-point operations in `plumb_core`.
- **Compile-time `ghost` invariants on `Body`** — Arena containment, bounded velocities, and valid mass/shape bounds are encoded as `ghost` fields on `Body` (**0 bytes runtime overhead**, 0 emitted instructions). Invalid states such as wall tunneling or velocity blowup are unrepresentable.
- **Zero runtime array bounds checks** — The O(N) uniform spatial grid broadphase (`cell_coord`, `cell_index`) statically proves every grid lookup is within `GRID_DIM` / `GRID_CELLS`.
- **Bit-exact `snapshot()` / `restore()` rollback determinism** — Taking a world snapshot mid-simulation, continuing or perturbing state, restoring the snapshot, and re-stepping produces bit-for-bit identical trajectories and 64-bit state checksums across runs and x86-64 Linux hosts.

## Benchmarks & Honest Scope Disclosure

### Scope Comparison (v0.1 vs. Box2D v3)

To keep comparisons intellectually honest and apples-to-apples:

- **What is benchmarked:** 2D rigid-body oriented bounding boxes (OBBs) + circles, multi-row rotating box pyramid stacking under gravity with a heavy wrecking-ball impact, large mixed OBB + circle cascades, Coulomb friction, and a 4-iteration impulse solver (`dt = 1/64s`, 300 steps, sleep disabled in Box2D so all bodies stay active).
- **What `plumb` v0.1 does *not* yet implement:** [Box2D v3](https://github.com/erincatto/box2d) is a full-featured general-purpose C17 physics engine that also supports **joints/constraints**, **continuous collision detection (CCD)**, **arbitrary convex polygons with >4 vertices**, and **sleep islands**. `plumb` v0.1 deliberately focuses on the formally verified, bit-exact rigid-body core needed for rollback netcode, replay verification, and headless RL/agent simulation.

### Box2D v3 Baseline (Measured) vs. `plumb`

Measured on a 12-core x86-64 Linux machine with `gcc 15.2.0 -O3 -march=native` against official `erincatto/box2d` v3 (`1b7aa84`, `enableSleep = false`, 4 substeps, `dt = 1/64s`, 300 steps):

| Scene | Description | N | Box2D v3 (`gcc -O3 -march=native`) | Box2D v3 Throughput | `plumb` (Rattle `-O3`, verified) |
|---|---|---:|---:|---:|---|
| `pyramid_210` | 20-row rotating OBB box pyramid + wrecking ball | 211 | `93.8 us/step` | `2.25M body-steps/s` | *Run `./bench/run_bench.sh`* |
| `pyramid_820` | 40-row rotating OBB box pyramid + wrecking ball | 821 | `341.9 us/step` | `2.40M body-steps/s` | *Run `./bench/run_bench.sh`* |
| `mixed_5000` | 5,000 rotating OBB boxes + circles w/ friction | 5,000 | `3,809.6 us/step` | `1.31M body-steps/s` | *Run `./bench/run_bench.sh`* |
| `mixed_10000` | 10,000 rotating OBB boxes + circles w/ friction | 10,000 | `9,306.1 us/step` | `1.07M body-steps/s` | *Run `./bench/run_bench.sh`* |

| Property | Box2D v3 (C17 `-O3`) | `plumb` (Rattle `-O3`) |
|---|---|---|
| Arithmetic | IEEE-754 `float` | Pure Q16.16 fixed-point + integer LUT trig |
| Overflow / NaN / Div-by-zero | Runtime float behavior | **Proved 0 (verified to x86-64 bytes)** |
| Broadphase bounds checks | Runtime | **Proved 0 (`ghost` + `#[total]`)** |
| Rollback determinism | Compiler/arch float-dependent | **100% bit-exact `snapshot()` / `restore()`** |
| Feature scope | Full (joints, CCD, >4-gon, sleep islands) | Focused v0.1 (OBBs, circles, Coulomb friction, stacking) |

Reproduce both engines side-by-side locally with `./bench/run_bench.sh`.

## Quick Start

### 1. Verify Proofs & Build

```bash
bazel build //core:plumb_core   # Type-check and verify all Rattle/AnTT contracts & proofs
bazel build //cli:plumb         # Compile whole-program -O3 verified x86-64 binary
```

### 2. Practical Usage Out of the Box

```bash
# Run the full Box2D v3 vs. plumb benchmark suite + rollback verification
./bench/run_bench.sh

# Run plumb benchmarks directly
./bazel-bin/cli/plumb bench

# Verify mid-simulation snapshot() / restore() bit-exact rollback equivalence
./bazel-bin/cli/plumb verify-replay 2000 300

# Headless stdin/stdout JSONL streaming for RL environments & AI coding agents
./bazel-bin/cli/plumb pipe

# Render the 720-frame 1080x1080 showcase as raw P6 PPM frames piped to 60fps H.264 MP4
./bazel-bin/cli/plumb render showcase 720 1080 1080 \
  | ffmpeg -y -f image2pipe -vcodec ppm -r 60 -i - \
      -c:v libx264 -preset fast -crf 18 -pix_fmt yuv420p out/plumb_showcase.mp4
```

## Subcommands

| Command | Purpose |
|---|---|
| `plumb bench` | Runs the rigid-body OBB/circle pyramid and cascade benchmarks and prints per-step latency, throughput, and deterministic 64-bit state checksums. |
| `plumb verify-replay [N] [STEPS]` | Executes a simulation straight through to `STEPS` and compares it against a mid-simulation `snapshot()` / diverge / `restore()` rollback run, asserting 100% bit-exact checksum equality. |
| `plumb pipe` | Line-delimited JSON (JSONL) stdin/stdout server for headless RL loops, deterministic fuzzing, and AI coding agents (step, inspect state/checksums, branch via `snapshot` / `restore`). |
| `plumb render showcase 720 1080 1080` | Streams raw binary `P6` PPM frames to `stdout` at 1080×1080 for zero-dependency piping directly into `ffmpeg`. |

## Repository Structure

```text
plumb/
├── core/                  # //core:plumb_core — Formally verified Rattle physics kernel
│   ├── specs/Lib.antt     # Mathematical specs (fixed-point constants, InRange, IsISqrt, ValidCell)
│   ├── proofs/            # AnTT lemmas and invariant proofs
│   └── src/lib.rt         # Verified Q16.16 rigid-body OBB/circle solver, LUT trig, spatial grid, snapshot/restore
├── cli/                   # //cli:plumb — Whole-program -O3 verified CLI binary
│   └── src/main.rt        # bench, verify-replay, pipe (JSONL), render
├── bench/                 # Apples-to-apples C17 Box2D v3 benchmark harness
│   ├── box2d_bench.c      # pyramid_210, pyramid_820, mixed_5000, mixed_10000
│   └── run_bench.sh       # Runs box2d_bench, plumb bench, and plumb verify-replay 2000 300
├── scripts/               # Video rendering helper scripts
├── AGENTS.md              # Instructions for AI coding agents (Claude Code, Codex, Cursor)
└── skills/plumb/SKILL.md  # Reusable agent skill for driving plumb pipe & editing verified kernels
```

## For AI Coding Agents

If you are using Claude Code, Codex, Cursor, or another coding agent with `plumb`, see:
- [`AGENTS.md`](AGENTS.md) — Repository rules, Rattle contract hygiene, and verification commands.
- [`skills/plumb/SKILL.md`](skills/plumb/SKILL.md) — Reusable skill for driving `plumb pipe`, running `verify-replay`, and safely modifying `core/`.

## License

Apache-2.0.

## Roadmap (Contributions Welcome!)

`plumb` v0.1 ships the core deterministic 2D rigid-body engine (rotating OBBs, circles, Coulomb friction, 2-point SAT stacking, O(N) spatial grid, rollback `snapshot()`/`restore()`, and headless JSONL `pipe`). Next milestones open for PRs:

- **Raycast & AABB Queries** — verified DDA raycast over the spatial grid
- **Sensor / Trigger Shapes & Collision Events** — deterministic sorted contact events for gameplay & hitboxes
- **Joints (Distance, Spring, Revolute)** — fixed-point constraints inside the Sequential Impulse solver
- **Convex Polygons (`Poly8`)** — general convex hulls up to 8 vertices
- **C ABI (`plumb.h`)** — drop-in FFI for Linux game servers, Godot, and RL frameworks

See [`CONTRIBUTING.md`](CONTRIBUTING.md) to get started.

## License

Apache License 2.0 — see [`LICENSE`](LICENSE).
