# Launch notes: what is safe to say

Every number or claim in a post, video or card should come from this file. Each entry gives the
command that produced it and its output. All of it was measured on 2026-12-20 at the commit and
binary recorded in `proofs/VERDICT.txt`. If the code changes, re-run the command.

Machine for all timings: Intel(R) Core(TM) i5-10400F CPU @ 2.90GHz, Linux 6.18.58.1-microsoft-standard-WSL2.

## 1. Proof status

Command: `./scripts/verify_clean.sh` (runs `bazel clean && bazel build //core:plumb_core //cli:plumb`).
Full output: [`proofs/VERDICT.txt`](proofs/VERDICT.txt). The lines that matter:

```
plumb commit:      e71db5d2d029c0bceade3ebb20c2740f672686d9
command:           bazel clean && bazel build //core:plumb_core //cli:plumb
exit code:         0
wall time:         558 s
INFO: Build completed successfully, 81 total actions
  (none: the verdict lists no axioms)
unsafe blocks/fns in core/src + cli/src:   0
extern / foreign declarations:              0
axioms= / unproved= / proved=False in BUILD: 0
holes (?) in proofs:                        0
#[total] functions in core/src/lib.rt:      75
ghost invariants in core/src/lib.rt:        42
bazel-bin/cli/plumb:         394328 bytes, sha256 cd778436b54610382e6f7ae01c785fc0129e798357821f52f697a4cc49e69b6e
```

Safe to say:

| Claim | Why it is true |
|---|---|
| "The build is the proof: it verifies from a clean state with 0 axioms, 0 `unsafe`, no unproved modules and no foreign code." | output above |
| "Machine-checked: no integer overflow, no division by zero, no out-of-bounds access, no panic, and every step terminates, for all inputs." | every function in `core/` is `#[total]`; the build fails otherwise. Applies to the engine core. The CLI is only proved memory-safe. |
| "42 ghost invariants bound every stored quantity." | "ghost invariants" line above |
| "No floating point in the simulation core." | `grep -c "f32\|f64" core/src/lib.rt` prints `0` |
| "Snapshot then restore is proved to give back exactly the same state (tick, bodies, contacts and their warm-start impulses)." | `World::snapshot_restore_roundtrip` in `core/src/lib.rt`. Say "state", not "simulation": see section 5. |
| "A static x86-64 Linux binary of 394 kB (engine, CLI, benchmark, software renderer)." | "bazel-bin/cli/plumb" line above: 394,328 bytes |
| "Written in Rattle, a research-preview verification language released 2026-12-17." | fact about the toolchain |

## 2. Rollback test

```
$ ./bazel-bin/cli/plumb verify-replay 2000 300
PASS: rollback and replay checksums match (N=2000, steps=300, rollback_tick=150, contacts=3578, checksum=ad2639572af33058)
$ ./bazel-bin/cli/plumb verify-replay 5000 600
PASS: rollback and replay checksums match (N=5000, steps=600, rollback_tick=300, contacts=10316, checksum=4f2f01bebfedc9fd)
```

Safe to say: "A rollback test (snapshot, run on, restore, re-run) reproduces the checksum of a
straight run on 2,000- and 5,000-body scenes." It is a test, not a proof.

## 3. Stacking

```
$ ./bazel-bin/cli/plumb stack-test 20 600
stack-test: rows=20 boxes=210 ticks=600 dt=1/64 (box 16x16 units, y grows downward)
  top box drift          dx=-0.5539 dy=3.2386 units
  top box start gap sum  3.0397 units (rows are placed 0.16 units apart)
  top box net sink       0.1989 units below a perfectly tight stack
  top box tilt           10 / 65536 of a turn
  max drift of any box   dx=1.1360 dy=3.2386 units
  max tilt of any box    25 / 65536 of a turn
  max speed at the end   0.0712 units/s
  contact points         792
  checksum               309ce7ecc82de07f
RESULT: STANDING
```

| Pyramid | Result | Top box drift | Largest drift of any box | Largest tilt (of 65536 per turn) |
|---|---|---|---|---|
| 10 rows, 600 ticks | STANDING | dx=-0.1322 dy=1.5327 | dx=0.1509 dy=1.5327 | 18 |
| **20 rows, 600 ticks** | **STANDING** | dx=-0.5539 dy=3.2386 | dx=1.1360 dy=3.2386 | 25 |
| 20 rows, 6000 ticks | DRIFTED | dx=5.3277 dy=3.2180 | dx=5.3277 dy=3.2180 | 24 |
| 30 rows, 600 ticks | DRIFTED | dx=-4.4884 dy=5.7893 | dx=8.8220 dy=5.7893 | 246 |
| 40 rows, 600 ticks | COLLAPSED | dx=-301.1061 dy=504.6356 | dx=466.7169 dy=597.5803 | 26800 |

Safe to say: "A 20-row box pyramid (210 boxes) stays standing for 600 ticks; the top box ends
0.55 units (3% of its width) off to the side and 0.20 units lower than a tight stack; no box
drifts more than 1.14 units sideways." Before this revision the same test collapsed
(top box 197 units down; measured at commit 29d86a2 with the same command).

Not safe to say: "stable stacking" without a number. 20 rows creep over 6000 ticks, and 30 or
more rows do not hold.

## 4. Benchmark

```
$ ./bench/run_bench.sh 7
host: Intel(R) Core(TM) i5-10400F CPU @ 2.90GHz, Linux 6.18.58.1-microsoft-standard-WSL2
runs per engine: 7, single thread, dt = 1/64 s, 300 steps per run

=== 1. Box2D v3 (gcc -O3 -march=native): 4 substeps, warm starting, relax, CCD on ===
box2d_v3 (default, CCD on)   | pyramid_210  |      89.2 us/step (best of runs)
box2d_v3 (default, CCD on)   | pyramid_820  |     312.8 us/step (best of runs)
box2d_v3 (default, CCD on)   | mixed_5000   |    3015.9 us/step (best of runs)
box2d_v3 (default, CCD on)   | mixed_10000  |    7769.5 us/step (best of runs)

=== 2. Box2D v3, continuous collision off (closest configuration to plumb) ===
box2d_v3 (CCD off)           | pyramid_210  |      92.5 us/step (best of runs)
box2d_v3 (CCD off)           | pyramid_820  |     319.0 us/step (best of runs)
box2d_v3 (CCD off)           | mixed_5000   |    3084.9 us/step (best of runs)
box2d_v3 (CCD off)           | mixed_10000  |    7949.7 us/step (best of runs)

=== 3. plumb (Rattle -O3 whole-program): 4 solver passes + 4 relax passes, warm starting, no CCD ===
plumb                        | pyramid_210  |     374.3 us/step (best of runs)
plumb                        | pyramid_820  |    1268.3 us/step (best of runs)
plumb                        | mixed_5000   |    4082.4 us/step (best of runs)
plumb                        | mixed_10000  |   10160.5 us/step (best of runs)

=== 4. Snapshot/restore rollback test ===
PASS: rollback and replay checksums match (N=2000, steps=300, rollback_tick=150, contacts=3578, checksum=ad2639572af33058)
```

| Scene | Box2D v3 (default) | Box2D v3 (CCD off) | plumb | plumb vs. Box2D default |
|---|---:|---:|---:|---:|
| `pyramid_210` (20-row box pyramid + ball, N=211) | 89.2 µs/step | 92.5 µs/step | **374.3 µs/step** | 4.20× slower |
| `pyramid_820` (40-row box pyramid + ball, N=821) | 312.8 µs/step | 319.0 µs/step | **1268.3 µs/step** | 4.05× slower |
| `mixed_5000` (5,000 boxes + circles) | 3015.9 µs/step | 3084.9 µs/step | **4082.4 µs/step** | 1.35× slower |
| `mixed_10000` (10,000 boxes + circles) | 7769.5 µs/step | 7949.7 µs/step | **10160.5 µs/step** | 1.31× slower |

Safe to say: "plumb is about 4x slower than Box2D v3 on stacked pyramids and about 1.3x slower
on loose 5,000 to 10,000-body cascades, single-threaded, with fixed-point scalar math against
Box2D's float SIMD solver." Always mention that Box2D does more per step (CCD, substeps) and
still wins.

Not safe to say: any "faster than Box2D" claim. The earlier README's "1.11x faster" on
mixed_5000 was measured before warm starting, with a solver that could not hold a stack.

## 5. Do not say

- "Formally verified physics" / "verified correct" / "provably correct simulation". What is
  proved is the absence of crashes and overflows, value ranges, `isqrt`, and the snapshot
  round trip. `World::step` has no functional specification.
- "Proved deterministic" / "proved bit-exact rollback". The state round trip is proved; that
  `step` gives the same result afterwards is tested (section 2), not proved.
- "Zero run-time checks" / "0 bounds checks". The compiler inserts none, but the code has
  hand-written guards (`if id < n`) that skip silently.
- "Tunneling is impossible" / "wall tunneling doesn't compile". There is no CCD. Only the
  arena boundary is safe, because positions are clamped.
- "Overflow is impossible because of physics". It is impossible because values are clamped;
  in an extreme scene the clamp changes the physics.
- "Box2D is not deterministic" / "float-dependent". Box2D v3.1+ is cross-platform
  deterministic and has snapshots (`bench/third_party/box2d/docs/questions.md`, "Determinism").
- "Cross-platform deterministic". plumb runs on x86-64 Linux only.
- "369 KB". That was the old binary. The current one is 394,328 bytes.
- "41 ghost invariants". It is 42 now.

## 6. Video

The HUD now draws only values read from the running simulation: scene title, body count,
contact count, tick, world checksum, and the mean step time measured in that run
(`STEP:nnnUS`; it includes cache misses caused by rendering between steps, so it is higher
than the benchmark figure — do not quote it as a benchmark).

Scenes the final build renders (60 fps PPM stream, piped to ffmpeg by the script):

```
./scripts/render_demo.sh stack    600 1080 1080 out/plumb_stack.mp4      # 20-row pyramid at rest, the stack-test scene
./scripts/render_demo.sh pyramid  420 1080 1080 out/plumb_pyramid.mp4    # 20-row pyramid hit by two wrecking balls
./scripts/render_demo.sh cascade  600 1080 1080 out/plumb_cascade.mp4    # 5,000 bodies through a funnel
./scripts/render_demo.sh showcase 720 1080 1080 out/plumb_showcase.mp4   # pyramid, then cascade
```

Captions and voice-over may use the claims in sections 1 to 4. A caption such as
"0 axioms, 0 unsafe" is fine as an overlay added in editing; it must not look like a live
read-out from the engine.

Old assets that must not be reused: `docs/plumb_vs_box2d.png` ("0 Bounds", "1.11x FASTER",
"FNV-1a verified", old timings), `docs/plumb_demo.gif` and `out/*.mp4` (old HUD with
"OVERFLOW:PROVED 0", "NAN:0 BIT-EXACT", "369KB RATTLE", a hard-coded Box2D timing, and the
old solver).

## 7. Headlines that this file backs

- "Show HN: plumb – a 2D physics engine whose overflow- and panic-freedom is machine-checked (0 axioms, 0 unsafe)"
- "I wrote a fixed-point 2D physics engine in Rattle: every step is proved not to overflow, panic or hang. It is 4x slower than Box2D on stacks, and here is exactly what is and isn't proved."
- "plumb: integer-only 2D rigid bodies for rollback netcode, with a proved snapshot/restore round trip, in a 394 kB static binary"

## 8. v0.2 (branch `v0.2/physics-proofs`)

Sections 1 to 7 describe v0.1. For v0.2 the record is `proofs/VERDICT.txt` on this branch
(clean build, exit code 0, 0 axioms, 0 `unsafe`; 101 `#[total]` functions, 48 ghost invariants,
38 `requires` and 102 `ensures` clauses) and the theorems are quoted in `V0.2_NOTES.md`.

Safe to say, with the source of each:

- "Every contact impulse in plumb moves exactly the same integer amount of momentum from one
  body to the other, and that is machine-checked." Source: `exchange_momentum` contract,
  `bazel build //core:plumb_core`.
- "The contact solver is proved to conserve total linear momentum exactly, to the last bit, for
  any number of bodies, contacts and iterations." Add: between dynamic bodies; walls and static
  bodies are outside the theorem. Source: `step_solve_velocity` contract.
- "A whole simulation step is proved to conserve total linear momentum exactly when nothing
  outside acts: sleeping off, no gravity on that axis, no wall or static body touched in that
  tick." Source: `World::step` contract `momentum_x` / `momentum_y`.
- "In a test of 1000 bodies over 400 ticks (284,658 contact points) the total did not change by
  a single unit." Source: `plumb momentum-test 1000 400`.
- "Bodies at rest fall asleep; a resting 20-row pyramid then costs 79.0 µs/step instead of
  439.7 (5.6× less), and 8.2 instead of 458.1 over 6000 ticks." Source: `./bench/run_bench.sh 5`,
  `plumb stack-test 20 6000 [nosleep]`, i5-10400F under WSL2.
- "The snapshot/restore theorem covers the sleep state." Source: `snapshot_restore_roundtrip`.

Do not say:

- "plumb conserves momentum" without the conditions. Gravity, walls, static bodies and falling
  asleep change the total.
- Anything about angular momentum or energy. Neither is proved; angular momentum is not exact.
- "Box2D cannot conserve momentum." What can be said: a float engine rounds each body's
  velocity change separately, so its total is conserved up to rounding, not bit for bit, and
  no such machine-checked statement exists for it that we know of.
- That v0.2 is as fast as v0.1. With sleeping off it is about 10-15% slower, and it is 1.5×
  to 4.8× slower than Box2D v3 in the four original scenes. With sleeping on in both engines
  Box2D is still faster (`stack_210`: 18.9 vs 79.0 µs/step).
