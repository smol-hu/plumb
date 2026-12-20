---
name: plumb
description: Drive the formally verified deterministic 2D rigid-body physics engine `plumb` via `plumb pipe` (JSONL), verify bit-exact rollback determinism with `verify-replay`, benchmark against Box2D v3, render showcase videos, and edit `core/` safely with Anthropic Rattle contracts and AnTT proofs.
---

# `plumb` Agent Skill

Use this skill when interacting with `plumb` for headless RL/simulation loops (`plumb pipe`), rollback determinism verification (`plumb verify-replay`), performance benchmarking (`bench/run_bench.sh`), visual rendering (`plumb render`), or modifying the verified Rattle physics kernel (`core/`).

## Prerequisites

All commands run from the `plumb` repository root (`~/plumb/` on Linux/WSL2):

```bash
bazel build //core:plumb_core   # Verify all Rattle/AnTT contracts & proofs
bazel build //cli:plumb         # Build whole-program -O3 verified binary
```

## 1. Driving `plumb pipe` (Stdin/Stdout JSONL Streaming)

`./bazel-bin/cli/plumb pipe` is a headless, zero-GUI newline-delimited JSON (JSONL) server over `stdin`/`stdout` for RL rollouts, trajectory search, and automated testing.

### Workflow

1. **Inspect the active protocol in `cli/src/main.rt`** before writing a client script to confirm exact JSON command names and field schemas in the current checkout.
2. **Spawn one persistent process** (`./bazel-bin/cli/plumb pipe`) with line-buffered `stdin`/`stdout` so you avoid process startup overhead between steps.
3. **Send one JSON object per line** (`\n`-terminated) and read one JSON response line per request:
   - Initialize or reset a scene (or spawn OBB / circle bodies).
   - Advance physics with step commands (`dt = 1/64s`, Q16.16 fixed-point).
   - Apply control actions (impulses, velocities, spawns).
   - Use **`snapshot`** and **`restore`** to perform bit-exact rollback or tree search / counterfactual rollouts without restarting the engine.
   - Read the 64-bit deterministic world **checksum** to verify replay equivalence or detect unintended divergence.
4. **Close stdin** cleanly when finished so `plumb pipe` exits with status `0`.

## 2. Running `verify-replay` (Bit-Exact Rollback Equivalence)

Run the built-in rollback verifier after any physics, solver, or state-layout change:

```bash
./bazel-bin/cli/plumb verify-replay 2000 300
```

- Runs a 2,000-body simulation for 300 steps straight through (reference trajectory).
- Runs a second simulation that takes a mid-simulation `snapshot()`, continues/perturbs state, calls `restore()`, and finishes stepping to tick 300.
- Asserts 100% bit-exact 64-bit checksum equality and exits non-zero on any mismatch.

If `verify-replay` fails:
- Check that every field on `World` and `Body` (including rotational state, solver scratch/persistent fields, or RNG/tick state) is saved in `snapshot()`, restored in `restore()`, and cleared or re-derived deterministically during `step()`.

## 3. Benchmarking Against Box2D v3

Run the side-by-side benchmark harness:

```bash
./bench/run_bench.sh
```

This runs:
1. `./bench/box2d_bench` (official Box2D v3 C17 `-O3 -march=native`: `pyramid_210`, `pyramid_820`, `mixed_5000`, `mixed_10000`)
2. `./bazel-bin/cli/plumb bench`
3. `./bazel-bin/cli/plumb verify-replay 2000 300`

When reporting benchmark comparisons, always include the honest scope disclosure: `plumb` v0.1 compares 2D rotating OBB + circle stacking/cascades with Coulomb friction and a 4-iteration impulse solver, and does not yet implement Box2D v3's joints, continuous collision detection (CCD), >4-vertex convex polygons, or sleep islands.

## 4. Rendering Visual Showcase Checks

Stream raw `P6` PPM frames to `ffmpeg` (60fps H.264 MP4) to visually inspect OBB stacking stability, friction, and wrecking-ball cascades:

```bash
mkdir -p out
./bazel-bin/cli/plumb render showcase 720 1080 1080 \
  | ffmpeg -y -f image2pipe -vcodec ppm -r 60 -i - \
      -c:v libx264 -preset fast -crf 18 -pix_fmt yuv420p out/plumb_showcase.mp4
```

## 5. Editing `core/` with Rattle Contracts

When modifying `core/src/lib.rt`, `core/specs/Lib.antt`, or `core/proofs/`:

1. **Stay strictly fixed-point and total:**
   - Pure Q16.16 integer arithmetic (`SCALE = 65536`) + integer LUT trig + `isqrt_u64`.
   - Zero `f32`/`f64` operations anywhere in `core/`.
   - Annotate pure helpers and kernels with `#[total]` plus explicit `requires { ... }` / `ensures { ... }` bounds so overflow, NaN, and division-by-zero are statically ruled out.
2. **Respect `Body` `ghost` invariants (0 runtime bytes):**
   - Keep coordinates, velocities, half-extents/radius, and inverse mass clamped within the `ghost` bounds checked by AnTT.
   - If you add a new bounded invariant field to `Body`, declare its bounds in `core/specs/Lib.antt` and prove preservation in `Body::new` and `Body::integrate`.
3. **Preserve bounds-check-free spatial grid indexing:**
   - Always map coordinates through `cell_coord` (`< GRID_DIM`) and `cell_index` (`< GRID_CELLS`).
4. **Use Unix LF line endings only** (`\n`, never `\r\n`) across all `.rt`, `.antt`, `.sh`, and `.md` files.

## Completion Checklist

Before wrapping up any task in `plumb`, verify:
- [ ] `bazel build //core:plumb_core` passes with zero proof/contract errors.
- [ ] `bazel build //cli:plumb` builds cleanly (`o3 = True`, `whole_program = True`, `fallback = False`).
- [ ] `./bazel-bin/cli/plumb verify-replay 2000 300` prints `PASS` and exits `0`.
- [ ] `./bench/run_bench.sh` succeeds (when performance or benchmark behavior was touched).
