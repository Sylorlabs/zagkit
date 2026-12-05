#!/bin/sh
# tools/build_lint.sh — build the pure-Zag app lint into out/zagkit_lint.
#
#   ./tools/build_lint.sh            # then: out/zagkit_lint app.zag...
#
# No frameworks: the lint imports only std:rt, so this is a quick build.
set -eu
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out}"
mkdir -p "$OUT"
"$ZNC" tools/zagkit_lint.zag --target macos-arm64 -o "$OUT/zagkit_lint"
echo "== built $OUT/zagkit_lint =="
