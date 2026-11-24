#!/bin/sh
# tests/run_w3_glass.sh — W3 gate: the numeric kernel, the material fixture and
# the showcase renders. Exit 0 means every fixture passed and both PNGs exist
# with plausible content.
set -eu

ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out/w3}"
mkdir -p "$OUT"

fail=0

build_and_run() {
    src="$1"; name="$2"
    if ! "$ZNC" "$src" --no-zagd --no-analyze -o "$OUT/$name" > "$OUT/$name.build.log" 2>&1; then
        echo "BUILD FAIL $name"; tail -3 "$OUT/$name.build.log"; return 1
    fi
    "$OUT/$name"
}

echo "== core/math.zag =="
build_and_run tests/w3_math.zag w3_math || fail=1

echo "== render/glass.zag =="
build_and_run tests/w3_glass.zag w3_glass || fail=1

echo "== demo/liquid.zag =="
if "$ZNC" demo/liquid.zag --no-zagd --no-analyze -o "$OUT/liquid" > "$OUT/liquid.build.log" 2>&1; then
    "$OUT/liquid" hero "$OUT/hero.png" | sed 's/^/  /'
    "$OUT/liquid" compare "$OUT/compare.png" | sed 's/^/  /'
else
    echo "BUILD FAIL liquid"; tail -3 "$OUT/liquid.build.log"; fail=1
fi

# A PNG that decodes to the right dimensions is the cheapest real check that
# the render actually happened: the file is 1440x900 and > 500 KB.
for f in hero compare; do
    if [ ! -f "$OUT/$f.png" ]; then
        echo "MISSING $OUT/$f.png"; fail=1; continue
    fi
    dims=$(sips -g pixelWidth -g pixelHeight "$OUT/$f.png" 2>/dev/null | awk '/pixel/ {print $2}' | tr '\n' 'x')
    size=$(stat -f%z "$OUT/$f.png")
    echo "  $f.png $dims ${size}B"
    [ "$dims" = "1440x900x" ] || { echo "  BAD DIMENSIONS"; fail=1; }
    [ "$size" -gt 500000 ] || { echo "  SUSPICIOUSLY SMALL"; fail=1; }
done

if [ "$fail" -ne 0 ]; then
    echo "W3 GATE: FAIL"
    exit 1
fi
echo "W3 GATE: PASS"
