#!/bin/sh
# demo/build_zk_live.sh — build the zk live host (a window) and its offline reference.
#
#   ./demo/build_zk_live.sh            # out/zk_live and out/zk_replay
#   ./demo/build_zk_live.sh --run      # ... then run the window for 8 s
#
# SRC overrides the tree to build (default: this repo).
set -eu
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
SDK="${SDK:-$(xcrun --show-sdk-path)}"
SRC="${SRC:-$(pwd)}"
OUT="${OUT:-$SRC/out}"
mkdir -p "$OUT"
cd "$SRC"
as -arch arm64 -o host/trampolines.o host/trampolines.s
FW="-F $SDK/System/Library/Frameworks -framework AppKit -framework Foundation -framework CoreText -framework CoreGraphics -framework CoreFoundation -framework QuartzCore -framework Metal"
# shellcheck disable=SC2086
"$ZNC" demo/zk_live.zag host/trampolines.o --target macos-arm64 --dynamic $FW -o "$OUT/zk_live"
# shellcheck disable=SC2086
"$ZNC" demo/zk_replay.zag --target macos-arm64 --dynamic $FW -o "$OUT/zk_replay"
echo "built $OUT/zk_live $OUT/zk_replay"
if [ "${1:-}" = "--run" ]; then "$OUT/zk_live" --run-ms 8000; fi
