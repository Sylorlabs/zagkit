#!/bin/sh
# tests/run_w4_gpu.sh — W4/W5 gate: the GPU driver, the CPU/GPU agreement
# fixtures and the float-conversion fixture.
#
# Metal needs GPU access, which the app's command sandbox blocks; run this from a
# terminal to get real results. Without a device the GPU fixtures print SKIP and
# this script reports that honestly rather than pretending to pass.
#
#   w4_metal  — device, buffer round trip, a kernel's result against the CPU
#   w5_ab     — the material, the blur and the shadow: GPU against CPU, per pixel
#   w5_conv   — the f64<->f32 bit conversions (no GPU; pure arithmetic)
#   w5_frame  — the whole frame: every primitive and text, GPU against CPU
#   w5_bake   — the baked background, GPU against CPU, per pixel
#   w5_png    — the PNG encoder, GPU against CPU, byte for byte
set -eu

ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out/w4}"
SDK="${SDK:-$(xcrun --show-sdk-path)}"
mkdir -p "$OUT"

FAIL=0

FLAGS="--target macos-arm64 --dynamic -F $SDK/System/Library/Frameworks -framework Metal -framework Foundation"
# w5_frame draws real text, so it needs the font stack too.
FLAGS_TEXT="$FLAGS -framework CoreText -framework CoreGraphics -framework CoreFoundation"

for t in w4_metal w5_ab w5_conv w5_frame w5_bake w5_png; do
    echo "== $t =="
    TFLAGS="$FLAGS"
    if [ "$t" = "w5_frame" ] || [ "$t" = "w5_bake" ]; then TFLAGS="$FLAGS_TEXT"; fi
    # shellcheck disable=SC2086
    if ! "$ZNC" "tests/$t.zag" $TFLAGS -o "$OUT/$t" > "$OUT/$t.build.log" 2>&1; then
        echo "BUILD FAIL"; tail -3 "$OUT/$t.build.log"; FAIL=1; continue
    fi
    if ! "$OUT/$t"; then
        echo "$t FAILED"; FAIL=1
    fi
done

echo "== host trampolines =="
as -arch arm64 -o "$OUT/trampolines.o" host/trampolines.s && echo "assembled"

if [ "$FAIL" -ne 0 ]; then
    echo "W4/W5 GPU GATE: FAIL"
    exit 1
fi
echo "W4/W5 GPU GATE: PASS"
