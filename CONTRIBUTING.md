# Contributing to plumb

Contributions are very welcome — especially new verified physics primitives, solver optimizations, game-engine integrations, and benchmark scenes.

## Principles

1. **No floats in `core/`**: All simulation state and math in `core/src/lib.rt` must stay pure Q16.16 fixed-point integer arithmetic so replay stays bit-exact.
2. **Real proofs, no shortcuts**: Every public kernel in `core/` should remain `#[total]` with `proved = True` and zero axioms. Do not weaken existing `Body` ghost invariants or add `unproved` to pass a build.
3. **Honest benchmarks and claims**: When optimizing, run `./bench/run_bench.sh` against Box2D v3 on the same hardware and check that `plumb verify-replay 2000 300` still passes. Keep the README section "What is proved, and what is not" true: a value-range proof is not a correctness proof.

## Quick Dev Loop

```bash
# Incremental proof checking on core
bazel run //core:plumb_core.dev -- --only <function_prefix>

# Full verification + O3 binary build
bazel build //core:plumb_core
bazel build //cli:plumb

# Determinism + benchmark check
./bench/run_bench.sh
```

## Good First Issues / Roadmap

- [ ] **Raycast & Point Queries (`raycast_world`)**: Formally verified DDA / slab raycast over the O(N) spatial grid with proven termination and zero out-of-bounds reads.
- [ ] **Contact Event Callbacks / Triggers**: Non-resolving sensor shapes (`is_sensor: bool`) + deterministic sorted contact event list for gameplay logic (hitboxes, scoring zones).
- [ ] **Distance & Spring Joints**: Verified fixed-point distance / spring constraints integrated into the Sequential Impulse solver.
- [ ] **Convex Polygons (up to 8 vertices)**: Fixed-capacity `Poly8` shape with verified SAT manifold generation.
- [ ] **C ABI (`libplumb.a`)**: Clean FFI header (`plumb.h`) for embedding into Godot, Unity (Linux server), or custom C/C++/Rust engines.
- [ ] **Rust/WASM Client Mirror**: Bit-exact client mirror matching `plumb`'s Q16.16 checksum for browser/Windows clients paired with verified Linux servers.
