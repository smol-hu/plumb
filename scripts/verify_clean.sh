#!/usr/bin/env bash
# Re-verify plumb from a clean Bazel state and write a plain-text record to proofs/VERDICT.txt.
# Usage: ./scripts/verify_clean.sh [--no-clean]
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"
OUT="proofs/VERDICT.txt"
LOG="$(mktemp)"
mkdir -p proofs

if [ "${1:-}" != "--no-clean" ]; then
  bazel clean >/dev/null 2>&1
  CLEAN="bazel clean"
else
  CLEAN="(no clean, incremental)"
fi

START=$(date +%s)
bazel build //core:plumb_core //cli:plumb >"$LOG" 2>&1
RC=$?
END=$(date +%s)

count() { grep -cE "$1" $2 2>/dev/null | awk -F: "{s+=\$NF} END {print s+0}"; }
RATTLE_DIR="$(cd ../rattle 2>/dev/null && pwd || echo unknown)"

{
  echo "plumb verification record"
  echo "========================="
  echo "date (UTC):        $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "plumb commit:      $(git rev-parse HEAD)$(git diff --quiet HEAD -- core cli MODULE.bazel BUILD.bazel 2>/dev/null || echo " + uncommitted changes")"
  echo "rattle checkout:   $(git -C "$RATTLE_DIR" rev-parse HEAD 2>/dev/null || echo unknown) ($(git -C "$RATTLE_DIR" log -1 --format=%s 2>/dev/null))"
  echo "bazel:             $(bazel --version 2>/dev/null)"
  echo "host:              $(uname -srm)"
  echo
  echo "command:           $CLEAN && bazel build //core:plumb_core //cli:plumb"
  echo "exit code:         $RC"
  echo "wall time:         $((END - START)) s"
  echo
  echo "--- last lines of the build log ---"
  grep -vE "^\s*$|^\[[0-9,]+ / [0-9,]+\]|^(Loading|Analyzing|Computing)" "$LOG" | tail -n 12
  echo
  echo "--- axioms ---"
  echo "A passing Rattle verdict prints every axiom it rests on and writes them to"
  echo "NAME.verdict.axioms. Files found under bazel-bin:"
  AX=$(find -L bazel-bin/cli bazel-bin/core -maxdepth 1 -name "*.axioms" 2>/dev/null)
  if [ -z "$AX" ]; then echo "  (none: the verdict lists no axioms)"; else for f in $AX; do echo "  $f"; cat "$f"; done; fi
  echo "axiom lines in the build log: $(grep -ci "axiom" "$LOG")"
  echo
  echo "--- escape hatches in the sources (grep counts) ---"
  echo "unsafe blocks/fns in core/src + cli/src:   $(count "\bunsafe\b" "core/src/*.rt cli/src/*.rt")"
  echo "extern / foreign declarations:              $(count "\bextern\b" "core/src/*.rt cli/src/*.rt")"
  echo "axioms= / unproved= / proved=False in BUILD: $(count "axioms|unproved|proved *= *False" "core/BUILD.bazel cli/BUILD.bazel BUILD.bazel")"
  echo "\"axiom\" declarations in specs/ and proofs/:   $(count "^\s*axiom\b" "core/specs/*.antt core/proofs/*.antt")"
  echo "holes (?) in proofs:                        $(count "(^|[ (=])\?[a-zA-Z_]*(\s|$|\))" "core/proofs/*.antt")"
  echo
  echo "--- what was checked ---"
  echo "#[total] functions in core/src/lib.rt:      $(count "#\[total\]" core/src/lib.rt)"
  echo "fn items in core/src/lib.rt:                $(count "^\s*(pub )?fn " core/src/lib.rt)"
  echo "ghost invariants in core/src/lib.rt:        $(count "^\s*ghost [a-z_0-9]+:" core/src/lib.rt)"
  echo "requires clauses:                           $(count "^\s*requires\b" core/src/lib.rt)"
  echo "ensures clauses:                            $(count "^\s*ensures\b" core/src/lib.rt)"
  echo "cli dialect:                                $(grep -o "dialect([A-Za-z]*)" cli/src/main.rt || echo "plain Rattle")"
  echo
  echo "--- verified executable ---"
  if [ -f bazel-bin/cli/plumb ]; then
    echo "bazel-bin/cli/plumb:         $(stat -L -c %s bazel-bin/cli/plumb) bytes, sha256 $(sha256sum bazel-bin/cli/plumb | cut -d" " -f1)"
    echo "bazel-bin/cli/plumb.verdict: $(stat -L -c %s bazel-bin/cli/plumb.verdict) bytes, sha256 $(sha256sum bazel-bin/cli/plumb.verdict | cut -d" " -f1)"
  else
    echo "(no executable: the build failed)"
  fi
  echo
  echo "Reproduce: ./scripts/verify_clean.sh   (needs a bootstrapped Rattle checkout at ../rattle)"
} >"$OUT"

cat "$OUT"
rm -f "$LOG"
exit $RC
