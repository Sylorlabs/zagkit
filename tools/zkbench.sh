#!/bin/sh
# tools/zkbench.sh — time the phases of a zk frame (offline, no window).
#
#   ./tools/zkbench.sh                       # centre, gallery p0-p4, examples p0-p9 (built apps in out/)
#   ./tools/zkbench.sh out/zk_centre         # one app, its default page
#   ./tools/zkbench.sh out/zk_gallery p2     # one app, one page
#
# Any zk app prints the table itself when given `--bench` after its output path
# (zk.zag `prof_report`): it runs 41 frames of the app's first screen, drops the
# first, and reports milliseconds per frame by phase. The clock is the runtime's
# millisecond clock, so a phase is the average over the 40 frames (an interval
# shorter than a millisecond still adds up correctly, it just carries noise).
#
# Phases (ms/frame):
#   declare       the app's view function (between two settles)
#   layout        ui/stack.zag passes, text wrap, snap, hit rects, structural audit
#   record        paint: the widgets walked into the command list (CPU)
#   encode        the command list encoded into a Metal command buffer (CPU)
#   gpu           the GPU resolve of that buffer, waited on (glass, fills, glyphs)
#   readback      resolve + encode RGB8 + copy the frame to the host (what a measure needed)
#   contrast      the audit's scan of every text band on that readback (CPU)
#   hist          the same on the GPU: counts the bands' luminance histograms (zk/legible.zag)
#
# Three runs per screen:
#   offline   `--bench`                      the offline host: every run measured on every frame
#   cheap     `--bench --incr --bench-dirty` the window host's measure with its memory forgotten
#                                            every frame (every run measured; GPU histograms)
#   still     `--bench --incr`               the window host on a frame where nothing changed
#
# Run it on an idle machine; it builds nothing (see tools/zkbuild.sh).
set -u
OUT="${OUT:-$(pwd)/out}"
TMP="${TMPDIR:-/tmp}/zkbench.$$"
mkdir -p "$TMP"

run() {   # binary page-or-empty mode...
    bin="$1"; page="$2"; shift 2
    # shellcheck disable=SC2086
    perl -e 'alarm shift; exec @ARGV' 240 "$bin" "$TMP/x.png" dark 2 $page "$@" 2>&1
}

field() { awk -v k="$2" 'index($0, k) { for (i = NF; i > 0; i--) if ($i == "ms/frame") { print $(i - 1); exit } }' "$1"; }

one() {   # binary page
    bin="$1"; page="$2"
    name="$(basename "$bin")"
    run "$bin" "$page" --bench > "$TMP/a.txt"
    run "$bin" "$page" --bench --incr --bench-dirty > "$TMP/b.txt"
    run "$bin" "$page" --bench --incr > "$TMP/c.txt"
    nodes="$(awk '/^bench frames=/ { for (i = 1; i <= NF; i++) if ($i ~ /^nodes=/) { sub("nodes=", "", $i); print $i } }' "$TMP/a.txt")"
    cmds="$(awk '/^bench cmds=/ { sub("bench cmds=", ""); print }' "$TMP/a.txt")"
    printf '%-14s %-4s nodes %-4s cmds %-4s declare %-5s layout %-5s record %-5s encode %-5s gpu %-5s | offline measure: record %-5s readback %-6s contrast %-6s | cheap measure: first record+classify %-5s repaint %-5s gpu+hist %-6s eval %-5s | still: classify %-5s\n' \
        "$name" "${page:-p0}" "$nodes" "$cmds" \
        "$(field "$TMP/a.txt" 'declare')" "$(field "$TMP/a.txt" 'layout+audit')" \
        "$(field "$TMP/a.txt" 'interactive: record')" "$(field "$TMP/a.txt" 'interactive: encode')" \
        "$(field "$TMP/a.txt" 'interactive: resolve')" \
        "$(field "$TMP/a.txt" 'measure: record')" "$(field "$TMP/a.txt" 'measure: resolve+rb')" "$(field "$TMP/a.txt" 'measure: contrast')" \
        "$(field "$TMP/b.txt" 'incr: record#1')" "$(field "$TMP/b.txt" 'measure: record')" \
        "$(field "$TMP/b.txt" 'measure: resolve+rb')" "$(field "$TMP/b.txt" 'measure: contrast')" \
        "$(field "$TMP/c.txt" 'incr: record#1')"
}

if [ $# -ge 1 ]; then
    one "$1" "${2:-}"
else
    [ -x "$OUT/zk_centre" ] && one "$OUT/zk_centre" ""
    for p in p0 p1 p2 p3 p4; do [ -x "$OUT/zk_gallery" ] && one "$OUT/zk_gallery" "$p"; done
    for p in p0 p1 p2 p3 p4 p5 p6 p7 p8 p9; do [ -x "$OUT/zk_examples" ] && one "$OUT/zk_examples" "$p"; done
fi
rm -rf "$TMP"
