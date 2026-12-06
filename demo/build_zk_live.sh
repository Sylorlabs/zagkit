#!/bin/sh
# demo/build_zk_live.sh — build a zk live host (a window) and its offline reference.
#
#   ./demo/build_zk_live.sh                # Display panel: out/zk_live, out/zk_replay
#   ./demo/build_zk_live.sh centre         # Control Centre: out/zk_centre_live, out/zk_centre_replay
#   ./demo/build_zk_live.sh all            # both (one build at a time)
#   ./demo/build_zk_live.sh [centre] --run # ... then run the window for 8 s
#
# SRC overrides the tree to build (default: this repo).
set -eu
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
SDK="${SDK:-$(xcrun --show-sdk-path)}"
SRC="${SRC:-$(pwd)}"
OUT="${OUT:-$SRC/out}"
APP="display"
case "${1:-}" in centre|display|all) APP="$1"; shift ;; esac
mkdir -p "$OUT"
cd "$SRC"
as -arch arm64 -o host/trampolines.o host/trampolines.s
FW="-F $SDK/System/Library/Frameworks -framework AppKit -framework Foundation -framework CoreText -framework CoreGraphics -framework CoreFoundation -framework QuartzCore -framework Metal"
# One znc at a time, at low priority: each build also starts a zagd check
# (a second compiler), and parallel builds have frozen the whole machine.
build() {   # live-source replay-source live-bin replay-bin
    rm -f "$OUT/$3" "$OUT/$4"
    # shellcheck disable=SC2086
    nice -n 19 "$ZNC" "$1" host/trampolines.o --target macos-arm64 --dynamic $FW -o "$OUT/$3" > "$OUT/$3.build.log" 2>&1 \
        || { echo "BUILD FAIL $3"; tail -5 "$OUT/$3.build.log"; exit 1; }
    # shellcheck disable=SC2086
    nice -n 19 "$ZNC" "$2" --target macos-arm64 --dynamic $FW -o "$OUT/$4" > "$OUT/$4.build.log" 2>&1 \
        || { echo "BUILD FAIL $4"; tail -5 "$OUT/$4.build.log"; exit 1; }
    echo "built $OUT/$3 $OUT/$4"
}
if [ "$APP" = "all" ]; then
    build demo/zk_live.zag demo/zk_replay.zag zk_live zk_replay
    build demo/zk_centre_live.zag demo/zk_centre_replay.zag zk_centre_live zk_centre_replay
elif [ "$APP" = "centre" ]; then
    build demo/zk_centre_live.zag demo/zk_centre_replay.zag zk_centre_live zk_centre_replay
else
    build demo/zk_live.zag demo/zk_replay.zag zk_live zk_replay
fi
if [ "${1:-}" = "--run" ]; then
    if [ "$APP" = "centre" ]; then "$OUT/zk_centre_live" --run-ms 8000; else "$OUT/zk_live" --run-ms 8000; fi
fi
