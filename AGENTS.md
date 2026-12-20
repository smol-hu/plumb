# AGENTS.md — Working with `plumb`

This repository contains **`plumb`**, a formally verified, bit-exact deterministic 2D rigid-body physics engine (rotating OBBs, circles, Coulomb friction, box stacking) written in Anthropic Rattle.

For a reusable step-by-step skill, see [`skills/plumb/SKILL.md`](skills/plumb/SKILL.md).

## Build & Verification Commands

Run all commands from the repository root (`~/plumb/` on Linux/WSL2):

```bash
# 1. Verify all Rattle/AnTT contracts, ghost invariants, and proofs
bazel build //core:plumb_core

# 2. Build the whole-program -O3 verified binary
bazel build //cli:plumb

# 3. Verify mid-simulation snapshot() / restore() bit-exact rollback equivalence
./bazel-bin/cli/plumb verify-replay 2000 300

# 4. Run full Box2D v3 vs. plumb benchmark + rollback check
./bench/run_bench.sh
```

Never claim a change is complete until `bazel build //core:plumb_core`, `bazel build //cli:plumb`, and `./bazel-bin/cli/plumb verify-replay 2000 300` all exit `0`.

## Architecture & Ownership Boundaries

- `core/` (`//core:plumb_core`): Verified physics kernel (`specs/Lib.antt`, `proofs/`, `src/lib.rt`). Targets `x86_64-linux` with formal verification down to machine bytes.
- `cli/` (`//cli:plumb`): Thin binary wrapper (`bench`, `verify-replay`, `pipe`, `render`). Built with `o3 = True`, `whole_program = True`, `fallback = False`.
- `bench/`: Official Box2D v3 C17 baseline (`box2d_bench.c`, `run_bench.sh`). Keep benchmark scenes apples-to-apples and disclose scope differences honestly.

## Rules for Editing `core/` with Rattle Contracts

1. **Zero floating-point math in `core/`.** Use pure Q16.16 fixed-point integer arithmetic (`SCALE = 65536`), the integer trigonometric LUT, and verified integer square root (`isqrt_u64`). Never introduce `f32`/`f64`, platform-dependent math libraries, or non-deterministic iteration order.
2. **Preserve `#[total]` totality.** Pure kernels (`clamp_i64`, `fp_mul`, `isqrt_u64`, LUT trig, `cell_coord`, `cell_index`, `Body::new`, `Body::integrate`, pair/contact resolvers) must remain provably free of integer overflow, division by zero, and panics. Express tight input/output bounds with `requires { ... }` and `ensures { ... }`.
3. **Maintain `Body` `ghost` invariants.** `Body` carries compile-time `ghost` invariants (arena bounds, velocity caps, valid radius/half-extents and inverse mass) that occupy **0 bytes** at runtime. Every constructor or mutator must clamp/preserve those bounds so AnTT discharges every proof obligation automatically.
4. **Keep broadphase indexing bounds-check-free.** All spatial grid indexing must route through verified coordinate/index helpers (`cell_coord`, `cell_index`) whose postconditions prove `< GRID_DIM` and `< GRID_CELLS`.
5. **Keep `specs/` and `proofs/` synchronized.** Whenever you add or change constants or mathematical predicates in `core/src/lib.rt`, update `core/specs/Lib.antt` (and helper lemmas in `core/proofs/` if needed) so `bazel build //core:plumb_core` remains green.
6. **Preserve bit-exact `snapshot()` / `restore()`.** Any new state added to `World` (e.g., persistent solver fields, tick counter, accumulators) must be faithfully captured in `snapshot()`, restored in `restore()`, and folded into `checksum()` so rollback equivalence remains 100% bit-exact.

## Driving `plumb pipe` (Headless RL & Agent Automation)

`./bazel-bin/cli/plumb pipe` exposes a deterministic newline-delimited JSON (**JSONL**) protocol over `stdin` / `stdout` designed for headless RL rollouts, property testing, and AI coding agents:

- Launch `./bazel-bin/cli/plumb pipe` as a child process with line-buffered stdin/stdout.
- Check `cli/src/main.rt` for the exact active command schema in your checkout (scene initialization / body spawning, stepping `N` ticks, applying impulses/velocities, `snapshot` / `restore` for deterministic counterfactual branching, and querying body transforms + 64-bit world checksum).
- Prefer `snapshot` / `restore` over re-spawning a fresh process when evaluating multiple action branches from the same state, and assert identical checksums when validating determinism.

## Running `verify-replay` & Visual Checks

- **Rollback determinism test:**
  ```bash
  ./bazel-bin/cli/plumb verify-replay 2000 300
  ```
  Runs a 2,000-body simulation for 300 steps straight through and compares it against a mid-simulation `snapshot()` -> diverge -> `restore()` -> re-step run. Exits non-zero on any single-bit mismatch.
- **Showcase render (for visual inspection of OBB stacking / cascades):**
  ```bash
  ./bazel-bin/cli/plumb render showcase 720 1080 1080 \
    | ffmpeg -y -f image2pipe -vcodec ppm -r 60 -i - \
        -c:v libx264 -preset fast -crf 18 -pix_fmt yuv420p out/plumb_showcase.mp4
  ```
  (On WSL2, `ffmpeg.exe` can also be used if Linux `ffmpeg` is not installed.)

## Honest Benchmarking & Reporting

- Never fabricate or extrapolate benchmark numbers; run `./bench/run_bench.sh` on the target host and report exact measured figures.
- Always state scope honestly when comparing against Box2D v3: `plumb` v0.1 benchmarks 2D OBB + circle stacking/cascades with Coulomb friction and a 4-iteration impulse solver, and does not yet implement joints, CCD, >4-vertex convex polygons, or sleep islands.
- Keep all repository files Unix LF (`\n`), never CRLF (`\r\n`).
