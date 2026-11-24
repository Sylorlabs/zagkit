#!/usr/bin/env bash
# kit/tests/run.sh — build + run every kit test and the gallery. Run anywhere.
set -euo pipefail
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
ZNC=${ZNC:-/Users/Shared/micah/Documents/zag/zag-poc/znc-macos-arm64}
mkdir -p ../out/kit-tests ../out/gallery
fail=0
for t in tests/t_*.zag; do
  n=$(basename "$t" .zag)
  if ! "$ZNC" "$t" --no-zagd --no-analyze -o "../out/kit-tests/$n" >"../out/kit-tests/$n.build.log" 2>&1; then
    echo "BUILD FAIL $n"; tail -5 "../out/kit-tests/$n.build.log"; fail=1; continue
  fi
  if ! "../out/kit-tests/$n"; then echo "RUN FAIL $n"; fail=1; fi
done
"$ZNC" demo/gallery.zag --no-zagd --no-analyze -o ../out/kit_gallery >/dev/null
../out/kit_gallery | tee ../out/gallery/frames.txt
grep -q 'overflow=[1-9]' ../out/gallery/frames.txt && { echo "gallery overflow"; fail=1; }
[ $fail -eq 0 ] && echo "kit tests: PASS" || { echo "kit tests: FAIL"; exit 1; }
