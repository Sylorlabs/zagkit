#!/bin/sh
# tests/run_w4_gpu.sh — W4 gate: build the GPU fixtures and run them.
#
# Metal needs GPU access, which the app's command sandbox blocks; run this from a
# terminal to get real results. Without a device the fixtures print SKIP and this
# script reports that honestly rather than pretending to pass.
set -eu

ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out/w4}"
SDK="${SDK:-$(xcrun --show-sdk-path)}"
mkdir -p "$OUT"

FLAGS="--target macos-arm64 --dynamic -F $SDK/System/Library/Frameworks -framework Metal -framework Foundation"

for t in w4_metal; do
    echo "== $t =="
    # shellcheck disable=SC2086
    if ! "$ZNC" "tests/$t.zag" $FLAGS -o "$OUT/$t" > "$OUT/$t.build.log" 2>&1; then
        echo "BUILD FAIL"; tail -3 "$OUT/$t.build.log"; exit 1
    fi
    "$OUT/$t" || exit 1
done

echo "== host trampolines =="
as -arch arm64 -o "$OUT/trampolines.o" host/trampolines.s && echo "assembled"

echo "== w5_ab: CPU vs GPU material =="
# shellcheck disable=SC2086
"$ZNC" tests/w5_ab.zag $FLAGS -o "$OUT/w5_ab" > "$OUT/w5_ab.build.log" 2>&1 \
    && "$OUT/w5_ab" || { echo "AB FAIL"; tail -3 "$OUT/w5_ab.build.log"; }
