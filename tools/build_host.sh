#!/bin/sh
# tools/build_host.sh — build everything that needs a real window.
#
#   ./tools/build_host.sh            # build the live app
#   ./tools/build_host.sh --run      # build it and start it
#
# Two things make this build different from the offline renderer:
#   1. host/trampolines.o is linked in. It defines the three float-shaped
#      objc_msgSend symbols the compiler audits but libobjc does not export, which
#      is what makes AppKit geometry callable at all. See host/trampolines.s.
#   2. AppKit and QuartzCore are added to the framework list.
set -eu

ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
SDK="${SDK:-$(xcrun --show-sdk-path)}"
OUT="${OUT:-$(pwd)/out}"
mkdir -p "$OUT"

echo "== assembling host/trampolines.s =="
as -arch arm64 -o host/trampolines.o host/trampolines.s

echo "== linking the live app =="
# shellcheck disable=SC2086
"$ZNC" demo/live.zag host/trampolines.o --target macos-arm64 --dynamic \
    -F "$SDK/System/Library/Frameworks" \
    -framework AppKit -framework Foundation -framework CoreText \
    -framework CoreGraphics -framework CoreFoundation -framework QuartzCore \
    -o "$OUT/zagkit_live"

echo "== built $OUT/zagkit_live =="
if [ "${1:-}" = "--run" ]; then
    "$OUT/zagkit_live"
fi
