#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

if [ ! -x "./bench/box2d_bench" ]; then
  echo "Error: ./bench/box2d_bench not found or not executable." >&2
  exit 1
fi

if [ ! -x "./bazel-bin/cli/plumb" ]; then
  echo "Error: ./bazel-bin/cli/plumb not found. Build it first with: bazel build //cli:plumb" >&2
  exit 1
fi

echo "=== 1. Box2D v3 (C17, gcc -O3 -march=native, 4 substeps, CCD on, dt=1/64s, 300 steps) ==="
./bench/box2d_bench
echo ""
echo "=== 2. plumb (Rattle -O3 whole-program, 4 velocity iterations, no CCD, dt=1/64s, 300 steps) ==="
./bazel-bin/cli/plumb bench
echo ""
echo "=== 3. Snapshot/restore rollback test ==="
./bazel-bin/cli/plumb verify-replay 2000 300
