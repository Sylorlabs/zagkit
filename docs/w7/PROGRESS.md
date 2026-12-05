# W7 phase 1 progress (zk)

One line per passing step, newest last.

- 2026-12-04 read API/AUDIT/stack/centre/kit/app; baseline hand-built still rendered at 2x (out/review/zk/handbuilt.png).
- 2026-12-05 zk/ host, state, rec, theme, paint, audit written; host.zag typechecks (znc gotcha: freeing a non-owned raw pointer field inside a @consumes fn reports '@consumes requires named owner arguments').
- 2026-12-05 demo/zk_display builds and renders on the GPU (out/review/zk/zk_dark.png), audit clean, all text >= 5.0:1.
- 2026-12-05 adaptive tight scrims (only runs that measure < bar get one); 1:1 measurements out/review/zk/meas_zk.py; dark+light audit clean.
- 2026-12-05 tests/w7_zk.zag PASS (frames, value in/out, audit classes).
- 2026-12-05 gates: run_w2 PASS (incl. w7_zk), kit/tests/run.sh PASS.
- 2026-12-05 bare zk.slider line = device min target (audit caught it in the cheatsheet skeleton, which now compiles and audits clean); W4 GPU + W3 glass gates PASS.
