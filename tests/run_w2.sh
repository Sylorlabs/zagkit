#!/bin/sh
# tests/run_w2.sh — W2 core/layout/iface fixtures plus the Linux CPU canvas smoke
# test (pure Zag, so it also runs on the Mac). No GPU needed.
set -u
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out/w2}"
mkdir -p "$OUT" out/review/zkimg
FAIL=0
for t in w2_color w2_geom w2_layout w2_loop_headless w2_render_iface w2_tokens w2_widget_tree x11_cpu_smoke w7_stack w7_zk w7_zk_components w7_icons_ink w7_zk_image; do
    rm -f "$OUT/$t"
    # w7_zk imports zk.zag, which links the renderer (Metal); it runs headless.
    FLAGS=""
    if [ "$t" = "w7_zk" ] || [ "$t" = "w7_zk_components" ] || [ "$t" = "w7_icons_ink" ] || [ "$t" = "w7_zk_image" ]; then FLAGS="--target macos-arm64 --dynamic -F $(xcrun --show-sdk-path)/System/Library/Frameworks -framework Metal -framework Foundation"; fi
    # shellcheck disable=SC2086
    if ! "$ZNC" "tests/$t.zag" $FLAGS -o "$OUT/$t" > "$OUT/$t.build.log" 2>&1; then
        echo "$t: BUILD FAIL"; grep error "$OUT/$t.build.log" | head -3; FAIL=1; continue
    fi
    if "$OUT/$t" > "$OUT/$t.out" 2>&1; then echo "$t: ok"; else echo "$t: FAILED (rc=$?)"; FAIL=1; fi
done
[ "$FAIL" -eq 0 ] && echo "W2 GATE: PASS" || { echo "W2 GATE: FAIL"; exit 1; }
