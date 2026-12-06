#!/bin/sh
# tools/zkbuild.sh — development build helper for zk apps and tests.
#
#   ./tools/zkbuild.sh demo/zk_display.zag             # -> out/zk_display
#   ./tools/zkbuild.sh demo/zk_display.zag tests/w7_zk.zag   # several, one at a time
#   ./tools/zkbuild.sh --force demo/zk_display.zag     # ignore the staleness check
#   ./tools/zkbuild.sh demo/zk_display.zag -- --no-analyze   # extra znc flags after --
#
# What it does (and does not) do, from the build-time study in
# docs/w7/PROGRESS.md: znc spends almost all of a build in its front end
# (typed declaration check + capability proofs), about 1 s per ~200 lines of
# reachable Zag, so a zk demo is ~100 s on either compiler and NO znc flag
# shortens it (--no-analyze, --no-zagd, --no-zagd-profile, --no-foreground-cache,
# --vectorize=off, --cpu=generic all measured within +-5 %; --debug fails).
# So this helper saves time the only safe ways:
#   1. skip the build when no source file is newer than the binary,
#   2. build several targets one after another, at nice 19 (NOT in parallel:
#      each znc also starts a zagd check, a second compiler, and parallel
#      builds have frozen the whole machine),
#   3. link the frameworks a zk program needs (Metal, Foundation) so the one
#      command line is the same everywhere.
# The gate scripts (tests/run_*.sh) do not use it and keep their own flags.
set -u
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
SDK="${SDK:-$(xcrun --show-sdk-path)}"
OUT="${OUT:-$(pwd)/out}"
mkdir -p "$OUT"

FORCE=0
SRCS=""
EXTRA=""
while [ $# -gt 0 ]; do
    case "$1" in
        --force) FORCE=1 ;;
        --) shift; EXTRA="$*"; break ;;
        *) SRCS="$SRCS $1" ;;
    esac
    shift
done
[ -n "$SRCS" ] || { echo "usage: tools/zkbuild.sh [--force] <src.zag>... [-- znc flags]"; exit 2; }

# Is any toolkit or app source newer than the binary $1?
stale() {
    [ "$FORCE" = 1 ] && return 0
    [ -x "$1" ] || return 0
    [ -n "$(find zk.zag zk core render ui gfx host kit demo tests -name '*.zag' -newer "$1" 2> /dev/null | head -1)" ]
}

build_one() {
    src="$1"
    name="$(basename "$src" .zag)"
    bin="$OUT/$name"
    if ! stale "$bin"; then echo "$name: up to date (no source newer than $bin)"; return 0; fi
    start=$(date +%s)
    # shellcheck disable=SC2086
    rm -f "$bin"
    if nice -n 19 "$ZNC" "$src" --target macos-arm64 --dynamic \
        -F "$SDK/System/Library/Frameworks" -framework Metal -framework Foundation \
        $EXTRA -o "$bin" > "$OUT/$name.build.log" 2>&1; then
        echo "$name: built in $(( $(date +%s) - start ))s -> $bin"
    else
        echo "$name: BUILD FAIL (see $OUT/$name.build.log)"; grep error "$OUT/$name.build.log" | head -5
        return 1
    fi
}

RC=0
for s in $SRCS; do
    build_one "$s" || RC=1
done
exit $RC
