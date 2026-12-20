# plumb

**A formally verified, bit-exact deterministic 2D rigid-body physics engine (rotating OBBs, circles, Coulomb friction, box stacking) written in [Anthropic Rattle](https://github.com/anthropics/rattle).**

Built for **rollback netcode**, **headless RL / AI-agent simulation**, and **deterministic replay verification** — compiled to a **369 KB** static x86-64 Linux binary with **0 floats, 0 runtime bounds checks, 0 axioms, and 0 `unsafe` blocks**, formally verified down to x86-64 machine bytes.

<p align="center">
  <img src="docs/plumb_demo.gif" width="480" alt="plumb 60fps showcase: rotating OBB pyramid smash & 5,000 rigid-body funnel cascade" />
</p>

## Why `plumb`?

Most 2D physics engines force a tradeoff: float engines are fast but drift across CPUs and can hit `NaN`, while verified/fixed-point engines are safe but slow.

In `plumb`, every `Body` carries compile-time **zero-cost `ghost` invariants** (41 ghost invariants across `Body`, `BodyCache`, `VelState`, `Contact`, and `World` — **0 bytes at runtime**):

```rattle
#[derive(Copy, Clone, Drop)]
pub struct Body {
    pub shape: u8,
    pub x: i64, pub y: i64,
    pub vx: i64, pub vy: i64,
    pub angle: i64, pub omega: i64,
    pub hx: i64, pub hy: i64,
    pub inv_mass: i64, pub inv_inertia: i64,
    pub friction: i64, pub restitution: i64,
    ghost hx_ok:  { types.MIN_EXTENT ≤ℤ hx × hx ≤ℤ types.MAX_EXTENT },
    ghost x_ok:   { pos 0 ≤ℤ x × x ≤ℤ types.ARENA_W },
    ghost vx_ok:  { (pos 0 -ℤ types.MAX_VEL) ≤ℤ vx × vx ≤ℤ types.MAX_VEL },
    ghost ang_ok: { pos 0 ≤ℤ angle × angle <ℤ types.ANGLE_FULL },
    // ... 41 ghost invariants total; wall tunneling & velocity overflow don't compile
}
```

### Formal Verification Guarantees (Checked to x86-64 Bytes)
- **Zero `NaN`, zero integer overflow, zero division-by-zero:** Every kernel in `core/` is `#[total]` using pure Q16.16 `i64` fixed-point math and a 64-segment integer quarter-wave trig LUT.
- **Zero runtime array bounds checks:** All O(N) uniform spatial grid and solver slice accesses are proved in-bounds at compile time.
- **Zero escape hatches:** `bazel build //core:plumb_core` and `bazel build //cli:plumb` pass with `fallback = False`, `o3 = True`, `whole_program = True`, **0 axioms**, **0 `unproved`**, and **0 `unsafe`**.
- **100% bit-exact rollback replay:** Built-in `World::snapshot()`, `World::restore()`, and FNV-1a `World::checksum()` verified bit-identical across mid-run rollbacks.

## Head-to-Head Benchmark vs. Box2D v3

Measured on the same 12-core x86-64 Linux host (`300` steps, `dt = 1/64 s`, `4` solver iterations/substeps, rotating OBB boxes + circles with Coulomb friction, sleep disabled):

<p align="center">
  <img src="docs/plumb_vs_box2d.png" width="540" alt="plumb vs Box2D v3 benchmark comparison" />
</p>

| Scene (300 steps, `dt = 1/64s`) | Box2D v3 (`gcc -O3 -march=native`) | **plumb (Rattle `-O3`, 369 KB)** | Notes |
|---|---:|---:|---|
| **`pyramid_210`** (20-row OBB pyramid + ball, `N=211`) | `106.3 µs/step` (`1.99M/s`) | **`119.1 µs/step`** (`1.77M/s`) | 1.12× of Box2D v3 |
| **`pyramid_820`** (40-row OBB pyramid + ball, `N=821`) | `325.7 µs/step` (`2.52M/s`) | **`557.1 µs/step`** (`1.47M/s`) | 40-row rotating OBB stack |
| **`mixed_5000`** (5,000 rotating OBBs + circles) | `3,699.9 µs/step` (`1.35M/s`) | **`3,345.9 µs/step`** (`1.49M/s`) | **`plumb` 1.11× faster** |
| **`mixed_10000`** (10,000 rotating OBBs + circles) | `8,531.3 µs/step` (`1.17M/s`) | **`11,491.0 µs/step`** (`0.87M/s`) | Pure integer fixed-point |
| **Static binary size** | `690 KB` (`box2d_bench`) | **`369 KB`** (`cli/plumb`) | **1.87× smaller** |
| **NaN / Integer Overflow** | Unverified float | **Proved 0 (x86-64 bytes)** | AnTT machine-checked |
| **Rollback Determinism** | Float-dependent | **100% Bit-Exact** | `verify-replay` PASS |

> **Honest scope disclosure:** These benchmarks compare 2D rotating OBB + circle rigid-body stacking and cascades with Coulomb friction and 4-iteration impulse solving. [Box2D v3](https://github.com/erincatto/box2d) is a full-featured production engine that also supports joints, continuous collision detection (CCD), >4-vertex convex polygons, and sleep islands, which `plumb` v0.1 does not yet implement.

## Quick Start

Requires x86-64 Linux with AVX2, Bazelisk (`bazel`), and a bootstrapped [Anthropic Rattle](https://github.com/anthropics/rattle) checkout at `../rattle/rattle` (configurable in `MODULE.bazel`).

```bash
# 1. Verify all AnTT contracts & proofs (0 axioms, 0 unsafe)
bazel build //core:plumb_core

# 2. Build the 369 KB O3 whole-program verified binary
bazel build //cli:plumb

# 3. Verify bit-exact rollback netcode (snapshot @ tick 150 -> restore -> re-step)
./bazel-bin/cli/plumb verify-replay 2000 300

# 4. Run head-to-head benchmark vs Box2D v3
./bench/run_bench.sh

# 5. Render the 60fps 1080x1080 showcase video
./scripts/render_demo.sh showcase 720 1080 1080 out/plumb_showcase.mp4
```

### Headless AI-Agent / RL Pipe (`plumb pipe`)

Drive `plumb` from Python, RL trainers, or coding agents over `stdin`/`stdout` JSONL with zero bindings:

```bash
printf 'init 0 98 4\nbox 500 500 0 0 0 10 10 1 0.5 0.2\nstep 60\nsnapshot\nstep 60\nrestore\nstep 60\nquit\n' \
  | ./bazel-bin/cli/plumb pipe
```

Agent instructions are bundled in [`AGENTS.md`](AGENTS.md) and [`skills/plumb/SKILL.md`](skills/plumb/SKILL.md).

## Roadmap (Contributions Welcome!)

- **Raycast & AABB Queries** — verified DDA raycast over the O(N) spatial grid
- **Sensor / Trigger Shapes & Collision Events** — deterministic sorted contact events for gameplay & hitboxes
- **Joints (Distance, Spring, Revolute)** — fixed-point constraints inside the Sequential Impulse solver
- **Convex Polygons (`Poly8`)** — general convex hulls up to 8 vertices
- **C ABI (`plumb.h`)** — drop-in FFI for Linux game servers, Godot, and RL frameworks

See [`CONTRIBUTING.md`](CONTRIBUTING.md) to get started.

## License

Apache License 2.0 — see [`LICENSE`](LICENSE).
