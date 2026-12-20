#!/usr/bin/env bash
# Build ./bench/box2d_bench from a Box2D v3 checkout at bench/third_party/box2d.
#   git clone https://github.com/erincatto/box2d bench/third_party/box2d
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
B2=third_party/box2d
[ -d "$B2/src" ] || { echo "Error: $B2 not found (clone Box2D v3 there first)" >&2; exit 1; }
# is what Box2D's own CMake build sets.
gcc -std=gnu17 -O3 -march=native -DNDEBUG \
  -I"$B2/include" -I"$B2/src" -I"$B2/extern/simde" \
  box2d_bench.c "$B2"/src/*.c -lm -lpthread -o box2d_bench
echo "built bench/box2d_bench from Box2D $(git -C "$B2" rev-parse --short HEAD 2>/dev/null || echo unknown)"
