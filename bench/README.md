# Benchmark harness

`run_bench.sh` runs the same six scenes in Box2D v3 (`box2d_bench.c`) and in `plumb bench`,
single-threaded, `dt = 1/64 s`, 300 steps (600 for the two resting `stack_*` scenes), first with
sleeping off in both engines and then with it on.

```bash
git clone https://github.com/erincatto/box2d bench/third_party/box2d   # not vendored in this repo
./bench/build_box2d.sh        # gcc -O3 -march=native, Box2D sources compiled directly
bazel build //cli:plumb
./bench/run_bench.sh
```

The scenes have the same bodies, sizes, materials and start velocities. The work per step is
**not** the same; see the table in the top-level `README.md`. In short, Box2D runs 4 soft-step
substeps with warm starting, relaxation and continuous collision, on floats with a SIMD solver;
`plumb` runs 4 velocity iterations and one position pass on scalar 64-bit integers, with no CCD.

`PLUMB_BENCH_NO_CCD=1 ./bench/box2d_bench` turns Box2D's continuous collision off, which is the
closest configuration to `plumb` that the Box2D API offers. `run_bench.sh` prints both.

`PLUMB_BENCH_SLEEP=1 ./bench/box2d_bench` turns Box2D's sleeping on (it is off otherwise), and
`plumb bench all 300 sleep` does the same for `plumb` (`nosleep` is the default for `bench`).

Timing on a desktop varies by around 10% between runs. Report the best of several runs for both
engines, and name the machine.
