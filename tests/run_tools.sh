#!/bin/sh
# tests/run_tools.sh — the tooling gate: the lint fixtures and the icon ink bounds.
set -u
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out}"
mkdir -p "$OUT"
FAIL=0
./tests/run_lint.sh | tail -3 || FAIL=1
if "$ZNC" tests/w7_icons_ink.zag --target macos-arm64 -o "$OUT/w7_icons_ink" > "$OUT/w7_icons_ink.build.log" 2>&1 && "$OUT/w7_icons_ink"; then :; else echo "w7_icons_ink: FAILED"; FAIL=1; fi
[ "$FAIL" -eq 0 ] && echo "TOOLS GATE: PASS" || { echo "TOOLS GATE: FAIL"; exit 1; }
