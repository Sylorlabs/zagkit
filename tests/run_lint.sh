#!/bin/sh
# tests/run_lint.sh — fixture gate for tools/zagkit_lint.zag (and its Python oracle).
#
# Every file under tests/lint_cases/ marks the lines that must be flagged with a
# trailing `// expect: Z00x [Z00y ...]`. A file with no marker (neg_*) must lint
# clean. The expected set of (line, code) is compared with the lint's output.
# If python3 is available, tools/zagkit_lint.py (Z001-Z004 only) runs the same
# fixtures and must agree on those codes, and the Zag lint must agree with it
# on the real app files (Z001-Z004, unique line+code).
set -u
ZNC="${ZNC:-$HOME/Documents/zag/zag-poc/znc-macos-arm64}"
OUT="${OUT:-$(pwd)/out}"
LINT="$OUT/zagkit_lint"
TMP="$OUT/lint_test"
mkdir -p "$TMP"
FAIL=0

if ! ZNC="$ZNC" OUT="$OUT" ./tools/build_lint.sh > "$TMP/build.log" 2>&1; then
    echo "lint: BUILD FAIL"; grep error "$TMP/build.log" | head -5; exit 1
fi

# expected "line code" pairs from the markers in $1, optionally limited to $2 (regex)
expected() {
    awk -v pat="${2:-Z00[0-9]}" '
        /\/\/ expect:/ {
            s = $0; sub(/.*\/\/ expect:/, "", s)
            n = split(s, w, " ")
            for (i = 1; i <= n; i++) if (w[i] ~ "^" pat "$") print NR, w[i]
        }' "$1" | sort -u
}
# "line code" pairs from lint output on stdin, optionally limited to $1
found() {
    awk -v pat="${1:-Z00[0-9]}" '{ split($1, a, ":"); if ($2 ~ "^" pat "$") print a[2], $2 }' | sort -u
}

N=0
for f in tests/lint_cases/*.zag tests/lint_cases/art/*.zag; do
    N=$((N + 1))
    "$LINT" "$f" > "$TMP/out.txt" 2>&1; rc=$?
    expected "$f" > "$TMP/want.txt"
    found < "$TMP/out.txt" > "$TMP/got.txt"
    want_rc=0; [ -s "$TMP/want.txt" ] && want_rc=1
    if cmp -s "$TMP/want.txt" "$TMP/got.txt" && [ "$rc" -eq "$want_rc" ]; then
        echo "$f: ok ($(wc -l < "$TMP/want.txt" | tr -d ' ') finding(s), rc=$rc)"
    else
        echo "$f: FAILED (rc=$rc, want rc=$want_rc)"; diff "$TMP/want.txt" "$TMP/got.txt" | head -10; FAIL=1
    fi
    # the prototype must agree on Z001-Z004
    # (the Python oracle has no art/ exemption)
    if command -v python3 > /dev/null 2>&1 && [ "${NO_PY:-0}" != 1 ] && [ "${f#tests/lint_cases/art/}" = "$f" ]; then
        python3 tools/zagkit_lint.py "$f" | found 'Z00[1-4]' > "$TMP/pygot.txt"
        expected "$f" 'Z00[1-4]' > "$TMP/pywant.txt"
        if ! cmp -s "$TMP/pywant.txt" "$TMP/pygot.txt"; then
            echo "$f: PYTHON ORACLE DISAGREES"; diff "$TMP/pywant.txt" "$TMP/pygot.txt" | head -5; FAIL=1
        fi
    fi
done

# parity on real files (the Python lint reports one Z003 per line, the Zag lint
# one per occurrence, so compare unique line+code)
if command -v python3 > /dev/null 2>&1 && [ "${NO_PY:-0}" != 1 ]; then
    P=0
    for f in demo/*.zag ui/*.zag kit/kit.zag tests/*.zag zk.zag; do
        python3 tools/zagkit_lint.py "$f" | found 'Z00[1-4]' > "$TMP/pygot.txt"
        "$LINT" "$f" | found 'Z00[1-4]' > "$TMP/got.txt"
        if ! cmp -s "$TMP/pygot.txt" "$TMP/got.txt"; then
            echo "parity: $f differs"; diff "$TMP/pygot.txt" "$TMP/got.txt" | head -5; FAIL=1
        fi
        P=$((P + 1))
    done
    echo "parity: $P real files agree with the Python oracle on Z001-Z004"
fi

# the shipped example apps must stay clean
for f in demo/zk_display.zag demo/zk_centre.zag demo/zk_centre_live.zag demo/zk_centre_replay.zag; do
    if "$LINT" "$f" > "$TMP/out.txt" 2>&1; then echo "$f: lint clean"; else echo "$f: LINT FINDINGS"; head -5 "$TMP/out.txt"; FAIL=1; fi
done

[ "$FAIL" -eq 0 ] && echo "LINT GATE: PASS ($N fixtures)" || { echo "LINT GATE: FAIL"; exit 1; }
