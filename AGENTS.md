# AGENTS.md — Working with `plumb`

This repository contains **`plumb`**, a deterministic fixed-point 2D rigid-body physics engine whose core is machine-checked for the absence of overflow, division by zero, out-of-bounds access, panics and non-termination (rotating OBBs, circles, Coulomb friction, box stacking) written in Anthropic Rattle.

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

- `core/` (`//core:plumb_core`): Verified physics kernel (`specs/Lib.antt`, `proofs/`, `src/lib.rt`). Targets `x86_64-linux`. What the proofs do and do not cover is listed in `README.md` ("What is proved, and what is not"); keep that section true.
- `cli/` (`//cli:plumb`): Thin binary wrapper (`bench`, `verify-replay`, `pipe`, `render`). Built with `o3 = True`, `whole_program = True`, `fallback = False`.
- `bench/`: Box2D v3 C17 baseline (`box2d_bench.c`, `run_bench.sh`). The scenes match, but the engines do different work per step (substeps, CCD, warm starting); always report that next to the numbers.

## Rules for Editing `core/` with Rattle Contracts

1. **Zero floating-point math in `core/`.** Use pure Q16.16 fixed-point integer arithmetic (`SCALE = 65536`), the integer trigonometric LUT, and verified integer square root (`isqrt_u64`). Never introduce `f32`/`f64`, platform-dependent math libraries, or non-deterministic iteration order.
2. **Preserve `#[total]` totality.** Pure kernels (`clamp_i64`, `fp_mul`, `isqrt_u64`, LUT trig, `cell_coord`, `cell_index`, `Body::new`, `Body::integrate`, pair/contact resolvers) must remain provably free of integer overflow, division by zero, and panics. Express tight input/output bounds with `requires { ... }` and `ensures { ... }`.
3. **Maintain `Body` `ghost` invariants.** `Body` carries compile-time `ghost` invariants (arena bounds, velocity caps, valid radius/half-extents and inverse mass) that occupy **0 bytes** at runtime. Every constructor or mutator must clamp/preserve those bounds so AnTT discharges every proof obligation automatically.
4. **Keep every index proved in bounds.** Rattle inserts no run-time bounds checks; each `xs[i]` is a proof obligation. The code currently discharges many of them with hand-written guards (`if idx < len { ... }`) that skip silently. Do not describe that as "zero run-time checks", and prefer a real invariant over a new guard where you can.
5. **Keep `specs/` and `proofs/` synchronized.** Whenever you add or change constants or mathematical predicates in `core/src/lib.rt`, update `core/specs/Lib.antt` (and helper lemmas in `core/proofs/` if needed) so `bazel build //core:plumb_core` remains green.
6. **Preserve bit-exact `snapshot()` / `restore()`.** Any new state added to `World` (e.g., persistent solver fields, tick counter, accumulators) must be faithfully captured in `snapshot()`, restored in `restore()`, and folded into `checksum()` so rollback stays bit-exact.

## Driving `plumb pipe` (Headless RL & Agent Automation)

`./bazel-bin/cli/plumb pipe` reads plain-text commands on `stdin` (`init`, `box`, `circle`, `step`, `snapshot`, `restore`, `dump`, `quit`) and writes one JSON object per line on `stdout`. A number with a decimal point is in world units; a bare integer is a raw Q16.16 value.

- Launch `./bazel-bin/cli/plumb pipe` as a child process with line-buffered stdin/stdout.
- Check `cli/src/main.rt` for the exact active command schema in your checkout (scene initialization / body spawning, stepping `N` ticks, applying impulses/velocities, `snapshot` / `restore` for deterministic counterfactual branching, and querying body transforms + 64-bit world checksum).
- Prefer `snapshot` / `restore` over re-spawning a fresh process when evaluating multiple action branches from the same state, and assert identical checksums when validating determinism.

## Running `verify-replay` & Visual Checks

- **Rollback determinism test:**
  ```bash
  ./bazel-bin/cli/plumb verify-replay 2000 300
  ```
  Runs a 2,000-body simulation for 300 steps straight through and compares it against a mid-simulation `snapshot()` -> diverge -> `restore()` -> re-step run. Exits non-zero if the 64-bit checksums differ. This is a test on one scene, not a proof.
- **Showcase render (for visual inspection of OBB stacking / cascades):**
  ```bash
  ./bazel-bin/cli/plumb render showcase 720 1080 1080 \
    | ffmpeg -y -f image2pipe -vcodec ppm -r 60 -i - \
        -c:v libx264 -preset fast -crf 18 -pix_fmt yuv420p out/plumb_showcase.mp4
  ```
  (On WSL2, `ffmpeg.exe` can also be used if Linux `ffmpeg` is not installed.)

## Honest Benchmarking & Reporting

- Never fabricate or extrapolate benchmark numbers; run `./bench/run_bench.sh` on the target host and report exact measured figures.
- Always state scope when comparing against Box2D v3: `plumb` has boxes and circles only, no joints, no CCD, and does less solver work per step; say whether sleeping was on or off in both engines. Box2D v3.1+ is also deterministic across platforms; never claim otherwise.
- Only publish numbers and claims that are listed, with their source command, in `LAUNCH_NOTES.md`.
- Keep all repository files Unix LF (`\n`), never CRLF (`\r\n`).
