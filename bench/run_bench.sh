#!/usr/bin/env bash
# Run the six benchmark scenes in Box2D v3 and in plumb, RUNS times each, and print the best
# (lowest) us/step per scene, first with sleeping off in both engines and then with it on. Usage: ./bench/run_bench.sh [RUNS]   (default 7)
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"
RUNS="${1:-7}"

if [ ! -x "./bench/box2d_bench" ]; then
  echo "Error: ./bench/box2d_bench not found. Build it with ./bench/build_box2d.sh" >&2
  exit 1
fi
if [ ! -x "./bazel-bin/cli/plumb" ]; then
  echo "Error: ./bazel-bin/cli/plumb not found. Build it first with: bazel build //cli:plumb" >&2
  exit 1
fi

# best <label> <command...>: run RUNS times, keep the lowest us/step for each scene.
best() {
  local label="$1"; shift
  for _ in $(seq "$RUNS"); do "$@"; done \
    | awk -v label="$label" -F'|' '
        / us\/step / {
          scene = $2; gsub(/ /, "", scene);
          us = $6; sub(/ us\/step.*/, "", us); gsub(/ /, "", us); us += 0;
          if (!(scene in min) || us < min[scene]) min[scene] = us;
          if (!(scene in seen)) { seen[scene] = 1; order[++n] = scene }
        }
        END { for (i = 1; i <= n; i++) printf "%-28s | %-12s | %9.1f us/step (best of runs)\n", label, order[i], min[order[i]] }'
}

echo "host: $(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ //'), $(uname -sr)"
echo "runs per engine: $RUNS, single thread, dt = 1/64 s, 300 steps per run (600 for the stack_* scenes)"
echo
echo "=== 1. Box2D v3 (gcc -O3 -march=native): 4 substeps, warm starting, relax, CCD on, sleeping off ==="
best "box2d_v3 (default, CCD on)" ./bench/box2d_bench
echo
echo "=== 2. Box2D v3, continuous collision off, sleeping off (closest configuration to plumb) ==="
best "box2d_v3 (CCD off)" env PLUMB_BENCH_NO_CCD=1 ./bench/box2d_bench
echo
echo "=== 3. plumb (Rattle -O3 whole-program): 4 solver passes + 4 relax passes, warm starting, no CCD, sleeping off ==="
best "plumb" ./bazel-bin/cli/plumb bench all 300 nosleep
echo
echo "=== 4. Both with sleeping on (Box2D: CCD off, enableSleep; plumb: default) ==="
best "box2d_v3 (CCD off, sleep)" env PLUMB_BENCH_NO_CCD=1 PLUMB_BENCH_SLEEP=1 ./bench/box2d_bench
best "plumb (sleep)" ./bazel-bin/cli/plumb bench all 300 sleep
echo
echo "=== 5. Snapshot/restore rollback test ==="
./bazel-bin/cli/plumb verify-replay 2000 300
