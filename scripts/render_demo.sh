#!/usr/bin/env bash
set -euo pipefail
SCENE="${1:-showcase}"
FRAMES="${2:-720}"
W="${3:-1080}"
H="${4:-1080}"
OUT="${5:-out/plumb_showcase.mp4}"

mkdir -p "$(dirname "$OUT")"
BIN="$HOME/plumb/bazel-bin/cli/plumb"
if [ ! -x "$BIN" ]; then
  echo "Building plumb (O3)..."
  (cd "$HOME/plumb" && bazel build //cli:plumb)
fi

# Prefer Linux ffmpeg if installed, otherwise use Windows ffmpeg.exe from WSL2!
if command -v ffmpeg >/dev/null 2>&1; then
  FFMPEG="ffmpeg"
  FFMPEG_OUT="$OUT"
elif command -v ffmpeg.exe >/dev/null 2>&1; then
  FFMPEG="ffmpeg.exe"
  if command -v wslpath >/dev/null 2>&1; then
    FFMPEG_OUT="$(wslpath -w "$OUT")"
  else
    FFMPEG_OUT="$OUT"
  fi
else
  echo "Error: neither ffmpeg nor ffmpeg.exe found in PATH" >&2
  exit 1
fi

echo "Streaming scene '$SCENE' x $FRAMES frames (${W}x${H} @ 60fps) -> $OUT"
"$BIN" render "$SCENE" "$FRAMES" "$W" "$H" \
  | "$FFMPEG" -y -f image2pipe -vcodec ppm -r 60 -i - \
      -c:v libx264 -preset fast -crf 18 -pix_fmt yuv420p -movflags +faststart "$FFMPEG_OUT"
echo "Done: $OUT"
