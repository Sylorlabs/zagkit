# W7 phase 1 progress (zk)

One line per passing step, newest last.

- 2026-12-04 read API/AUDIT/stack/centre/kit/app; baseline hand-built still rendered at 2x (out/review/zk/handbuilt.png).
- 2026-12-05 zk/ host, state, rec, theme, paint, audit written; host.zag typechecks (znc gotcha: freeing a non-owned raw pointer field inside a @consumes fn reports '@consumes requires named owner arguments').
- 2026-12-05 demo/zk_display builds and renders on the GPU (out/review/zk/zk_dark.png), audit clean, all text >= 5.0:1.
- 2026-12-05 adaptive tight scrims (only runs that measure < bar get one); 1:1 measurements out/review/zk/meas_zk.py; dark+light audit clean.
- 2026-12-05 tests/w7_zk.zag PASS (frames, value in/out, audit classes).
- 2026-12-05 gates: run_w2 PASS (incl. w7_zk), kit/tests/run.sh PASS.
- 2026-12-05 bare zk.slider line = device min target (audit caught it in the cheatsheet skeleton, which now compiles and audits clean); W4 GPU + W3 glass gates PASS.

## tooling

- 2026-12-05 `tools/zagkit_lint.zag` (pure Zag, `tools/build_lint.sh` -> `out/zagkit_lint`): Z001-Z004 ported, plus Z005 (open/close balance per function), Z006 (UI call in a loop before `zk.key`; the `zk.frame` loop is exempt), Z007 (0xRRGGBBAA, "#rrggbb", rgb/hsl/oklch), Z008 (app imports of render/ ui/ kit/ gfx/ core/ zk/ host/). `// lint:allow Z00x` suppresses one line; `art/` files get Z005/Z006 only. Output `file:line:col Z00x message — fix: ...`, exit 1 on findings. Fixtures `tests/lint_cases/` (neg_clean, pos_z001_z004, pos_z005, pos_z006, pos_z007_z008, art/art_exempt) run by `tests/run_lint.sh`, which also checks the Python oracle (Z001-Z004) on the fixtures and on every demo/ui/kit/test file (unique line+code agree). `tests/run_tools.sh` = lint gate + icon ink test. The Python version stays as the oracle only (it reports one Z003 per line; the Zag one every occurrence).
- 2026-12-05 `ui/icons.zag`: per-icon optical ink box measured at bake time (coverage > 2%, edge refined by the edge pixel's coverage), stored in metric lanes 20..23 (phase 3, unused). `icons.ink(&atlas, id)` -> `Ink{x0,y0,x1,y1}` in points relative to the draw centre; `ink_w/ink_h/ink_cx/ink_cy`, `centre_for_left/right/top/bottom`, `draw_ink_centred`, `box_pt(id)`. `draw()` unchanged. Test `tests/w7_icons_ink.zag` PASS.
- 2026-12-05 build-time study (znc 100 s on zk_display). The regression is NOT the new compiler: old (`znc-macos-arm64.bak-w7`) and new take the same time. Whole time is the front end (`znc check` alone = full build time); no flag shortens it. Full builds, wall seconds, machine under load from other agents:

  | file | compiler | default | --no-analyze | + --no-zagd --no-zagd-profile |
  |---|---|---|---|---|
  | demo/zk_display.zag | old (.bak-w7) | 97 | 99 | 103 |
  | demo/zk_display.zag | new | 106 | 114 | 110 |
  | demo/app.zag | old | 45 | 49 | 47 |
  | demo/app.zag | new | 42 | 42 | 45 |
  | tests/w5_bake.zag (`check`) | old / new | 35 / 34 | | 34 |
  | tests/w5_frame.zag | new | 14 | 14 (`--no-foreground-cache` too) | `--vectorize=off --cpu=generic` 14; `--debug` fails |

  Where it goes (`znc check` of a file that imports one module and has an empty main, seconds): core/math, gfx/font, ui/stack, zk/state, zk/rec 0; render/hdr/png/ttf/glass/png_gpu 1; render/text 3; ui/icons 5; ui/kit 5; render/gpu 7; ui/type 15 (icons + gpu); zk/theme 28; zk/paint 36; zk/host 44; zk/audit 100 (it imports host+theme+type; stubbing its two big functions `structural`/`contrast` changes nothing). Cost is roughly additive in reachable code volume (about 1 s per 200 lines), so zk imports what it needs once and the total is what it is. Safe wins: skip rebuilds when nothing changed, and build targets in parallel (front end is single-threaded). `tools/zkbuild.sh` does both.

## live host

- 2026-12-05 host/macos.zag: real event pump (`pump`: pointer, button, scroll, keys, content size, close/cmd-W/Q) + `set_resizable`; float returns through a new `zk_msg_ret` trampoline (host/trampolines.s). FOUND: the old `poll` mouse read returns (0,0) (an NSPoint comes back in d0/d1, not x0), so the old live app's real pointer never worked; scripted frames were unaffected.
- 2026-12-05 render/present.zag `present_resize`; zk/live.zag (`live.ui_new/open/frame/close`, same `view` as offline), zk/morph.zag (OKLab theme morph = centre.zag's theme_step as a value), zk/script.zag (pointer tour), demo/zk_live.zag, demo/zk_replay.zag (offline reference), demo/build_zk_live.sh. Needs the small zk.zag/zk/host.zag/zk/state.zag hooks in docs/w7/live-hooks.patch.
- 2026-12-05 `zk_live --script --exact --snap-frames` vs `zk_replay` (offline host): 14 frames incl. the morph, a slider drag and a toggle are bit-identical (max diff 0, mean 0).

## phase 2 (components)

- 2026-12-05 render: fb clip (CPU fb_blend/fb_add; lanes 44-47 on every recorded command; GPU fill dispatch, glyph clip, glass composite and shadow blend honour it), stroke_box fill kind 10 (CPU+Metal), rec lanes 48. ui/stack.zag: per-axis passes (layout_w / set_leaf_h / layout_h), shrink to min-content, fit-content in columns, scroll viewports (soff/stick/cext), grid axis, overlay roots (detach/set_ret), translate. w7_stack PASS.
- 2026-12-05 zk.zag phase 2 written (text wrap/truncate/lines/align, scroll physics, ~30 components, overlays, fields, host hooks ui_new_live/input/hs.measure/host_resize); zk/glyph.zag vector icons, zk/look.zag; zk_display still renders identically, audit clean.
- 2026-12-06 zk's own live hooks (ui_new_live, host_resize, measure, input) landed; rebuilt against them. ONE remaining hook, docs/w7/live-hooks.patch (2 lines in zk.zag settle): a repaint pass must not step the springs again (io.dt = 0). With it all 14 snapshot frames (morph, drag, toggle) are bit-identical live vs offline (max 0, mean 0); without it frames in motion differ because the offline measure passes advance springs several times.
- 2026-12-06 fps 111 @2x / 94 @1x (vsync-bound, cached scrims); idle: 0 presented frames, CPU delta ~0 over 6 s; exact (offline-equivalent) mode ~4 fps.
- 2026-12-06 contrast audit: the backdrop is the median of the pixels on the far side of the ink/backdrop midpoint, with the ink polarity known (theme ink; white on primary/destructive), so bold labels no longer read as low contrast. Adaptive scrims now apply to any short run in dark themes and never in light (a scrim only darkens). Light tone ink L 0.46 -> 0.42 (tinted/plain buttons 4.5:1 on light glass).
- 2026-12-06 zk/art.zag: a canvas larger than the 1100x720 wallpaper (phone 390x844) is first filled with the wallpaper's bottom colour (the light phone renders had a dark band below 720 pt). tab_bar points zk.last at the bar; sliders fill the width they are given.
- 2026-12-06 tests/w7_zk_components.zag PASS (46 checks: frames as token sums on desktop and phone, wheel/clamp/rubber band, checkbox/stepper/button/picker menu/tab bar/field editing/sheet). Gallery p0-p3 x desktop/phone x dark/light and examples p0-p9 (phone, dark+light, dashboard on desktop) all audit=0; lint clean on zk_gallery/zk_examples/zk_display.
- 2026-12-06 applied docs/w7/live-hooks.patch (io.dt = 0 before contrast repaints and the measured window record). zk_live/zk_replay build against phase 2. Gates: W2 PASS (incl. w7_zk_components, w7_icons_ink), W4/W5 GPU PASS, W3 glass PASS, kit PASS.

## images

Files: `render/image.zag` (texture, resample, CPU draw, recorder), `render/image_gpu.zag` (texture blob + params),
`render/metal/image.metal` (kernel `image`), `zk/image.zag` (paths, cache, zk glue), `zk/png_read.zag`,
`zk/svg_read.zag`, `tests/w7_zk_image.zag`, fixtures in `tests/fixtures/zkimg/`.

- Design: an image becomes a premultiplied linear 16-bit texture sized to its box in device px (cache key: source, size, fit),
  so a draw is a 1:1 blit with a rounded-box coverage mask and optional tint; CPU and GPU read the same texels.
- Kit decoders (kit/png_decode, kit/svg) are edition 2026 and fail the 2027 checker, so zk has its own: `png_read.zag`
  (8-bit gray/ga/rgb/rgba/palette, tRNS, CRC, own inflate; matches the kit fixtures byte-for-byte after sRGB round trip)
  and `svg_read.zag` (fresh: paths incl. arcs, basic shapes, fills, transforms, opacity; gradients paint their first stop; no strokes).
- Existing render files touched: cmds.zag (`k_image`, `image()`), gpu.zag (Gpu fields `img_pipe`, `img_blob`, `images`;
  pipeline/blob creation in `open`; `sess_image`; one branch + `blob_begin` in `fbg_record`; `images()` accessor),
  gpu_glass.zag (`load_image_shader`), shader_src.zag (regenerated), tools/embed_shader.py (one entry).
- Checker lessons: allocations that outlive a call go into i64-address tables via direct store (`tab[i] = f()`), freed
  through a named local; do not pass expressions derived from owned locals to uncontracted calls; do not name a param `exp`.

## phase 2 polish

- 2026-12-06 safe widths: ui/stack.zag `maxw` (clamp + centre, CSS max-width + mx-auto); zk `apply_caps` before layout on desktop/tablet (never phone): root column/card/glass/section/group -> Dim.readable 560, forms (labelled text_field, no list) -> Dim.form 448, root rows/grids -> Dim.wide 1152, unbounded surfaces -> readable. `zk.max_w`, `zk.full_width`. Login card on desktop 2100 px -> 896 px (448 pt). Audit `measure` flags body lines > 75 characters.
- 2026-12-06 halo-free legibility: tight glyph scrims removed. The contrast pass raises a per-run level: tier step-up -> full ink (tones keep hue) -> (dark only) a 40 pt-feather row shade at <= 0.30. Contrast measured on the drawn (aligned) first line (fixed the centred-title 1.2:1 false reading). 1:1 crops out/review/zk3/halo_*_1to1.png: near-ink backdrop dip -17..-27 L before, +0.4..+3 L after.
- 2026-12-06 popovers: menus and sheets use a light popover frost (bevel 8, refr 0.35, blur 32, no tint); progress ring track is the accent at 0.30 over the ink wash.
- 2026-12-06 `zk.dock(ui, labels, 5 icons)` + `zk.dock_running` (centre's dock as a component: glass shelf, gaussian 1.25x spring magnification on a baseline, running dots, hover label); gallery p4.
- 2026-12-06 art/wallpaper.zag (aurora light/dark; `field` = centre's 1100x720, `aurora` stretches the lights down tall canvases); zk/art.zag and demo/centre.zag import it.
- 2026-12-06 Type.large_title (34/40 SemiBold, atlas slot 8; no Inter Bold in gfx/fonts), used on login, onboarding, search.
- 2026-12-06 images wired: zk.image / zk.avatar_img / zk.icon_img, zk.Fit (K_IMAGE = 44; 43 is the dock); gallery p0 status card.
- 2026-12-06 renders out/review/zk3 (before_*, after_* : gallery p0-p4, examples p0-p9, desktop+phone, dark+light): all 70 audit=0; lint 0 findings; w7_zk_components 51 checks PASS.
- 2026-12-06 gates (in the repo, with the committed image work): W2 PASS (incl. w7_zk_components, w7_zk_image), W4/W5 GPU PASS, W3 glass PASS, kit PASS, lint PASS.

## Control Centre port

- 2026-12-06 demo/zk_centre.zag (whole Control Centre on zk: window + Now Playing + Devices, Display panel, dock, aurora, Light/Dark/Auto) renders offline dark+light at 2x, audit=0 both, lint 0 (out/review/zkcc/new_*.png). New zk: `zk.window` (glass + traffic lights), `zk.heading`, `zk.section_detail`, `zk.now_playing` + `zk.Media`, `zk.transport`, `zk.scrubber`, `zk.Hue` + `zk.tint` + `zk.dock_tints`, `Art.dusk` (art/dusk.zag, shared with centre.zag), `Icon.app_files/app_music/app_notes/app_settings/app_messages` (baked dock marks, crisp at every magnification), icon-own tile hues (display blue, headphones pink, keyboard gray, trackpad indigo, app marks their app's). Caps: a surface nested in a glass surface is no longer re-capped.
- 2026-12-06 spacing (1:1 on the 2x renders, out/review/zkcc/meas_cc.py; frames asserted in tests/w7_zk_components.zag desk_checks): C1 title block top = art top, scrubber bottom = art bottom (column justify between, by layout); C2 forward ink right 644.5 vs "-2:26" 643.5 (card content edge 644; was 23 vs 20 and 2.5 off); C3 back->disc 22.5 / disc->fwd 22.5 (was 15/17); C4 tile inset 16, tile->text 13 (frame 12); C5 chevron inset 16 = tile inset (ink-wide slot, ink on its right edge; was 17 vs 14); C6 status is a zk.pill (dot+label anatomy owned by the pill); C7 equal 24 pt glyph slots both ends (residual 3 pt is the small vs large sun's ink); C8 both row insets 16 by frame; C9 window and panel pad 24 (one glass pad); C10 Apply = desktop control 36, gaps from tokens; C11 every separator starts at its row's text column (group lane lead); C12 24 between sections, 12 inside; C13 dock dots centred in the 12 pt bottom pad (was 3 pt from the edge); C14 dock icon radius = shelf 26 - pad 12 = 14 (x magnification; was 11.6); C15 every label centred on its cap height in zk/theme.zag baseline().
- 2026-12-06 side by side at 2x: out/review/zkcc/sbs_dark.png, sbs_light.png, sbs_card_dark.png, sbs_rows_1to1_dark.png (old left, zk right). zk is halo-free (old row titles carried visible dark scrims), the device group is the glass platter (lighter than the old indigo slab), the Display panel spans the window's height (the old one started at the window title; zk's footer is pinned by a spacer, leaving ~60 pt of air above the divider).
- 2026-12-06 tour: zk/script.zag TOUR_CENTRE (centre.zag's 300-frame tour aimed at the zk layout), live.set_tour, demo/zk_centre_live.zag + demo/zk_centre_replay.zag, `demo/build_zk_live.sh centre|display|all`.

### What is dead in the hand-built stack once zk_centre is the demo

- demo/centre.zag: all of it is superseded by demo/zk_centre.zag (93 code lines vs 653): tokens S1..S12/R_*/A_*, the layout functions (win_x .. dock_y), App/app_new, theme_step/theme_skip/pal_at/pal_panel (= zk/morph.zag + zk/theme.zag), window_glass/window_chrome (= zk.window), device_icon (= list_row tiles + Hue), segmented_liquid (= zk.segmented), app_draw, dock_tile/dock_top_c/dock_bot_c (= zk.dock), fmt_pct (= zk.text_pct), row_* data, the scripted pointer (= zk/script.zag TOUR_CENTRE). The artwork already moved to art/dusk.zag and the wallpaper to art/wallpaper.zag.
- ui/kit.zag: zk still uses only `Pal`, `palette`/`palette_light`/`palette_mix`/`palette_mix_c`, `ia`, `ta`, `soft_shadow`. Dead outside centre.zag/app.zag/live.zag: `Ctx`, ctx_new/free/begin, slot, pulse/pulse_k/pulse_val/pulse_vel, max_widgets, label/label_center/label_right, top_sheen, bordered_box, glass_panel, surface_shadow, card_direct, card, window_direct, app_icon, glass_tile, toggle_row, slider_row, segmented3, button, pill_button, list_row (~600 of its 848 lines).
- To delete demo/centre.zag: (1) retire demo/app.zag and demo/live.zag (and tools/build_host.sh, which builds them) in favour of zk_centre / zk_centre_live / zk_centre_replay; (2) port tests/w5_bake.zag off `appui.W/H/stage_bg_px/stage_out_px/wallpaper/window_chrome`: bake art/wallpaper.zag `field` plus one zk window-glass surface (zk/paint.zag glass_surface at the zk window's frame) GPU vs CPU, with its own staging sizes (zk/host.zag's 800x800 / 680x600); (3) then move the five kit pieces zk uses into zk/theme.zag (Pal and the palette mix) and zk/look.zag (soft_shadow, ia/ta) and delete ui/kit.zag.
- 2026-12-06 live parity, zk_centre_live --script --snap-frames vs zk_centre_replay (2200x1440): `--exact`: f3, f30 (dock wave), f48 (Messages pressed) bit-identical, then the run blocks at 0% CPU inside a call after ~frame 50 (twice; --run-ms does not fire, so it is a blocking wait, not the idle loop; zk_live does not show it). OPEN: debug the exact-mode readback/present wait. Default (cached scrims): all 281 frames presented; f3 f30 f48 f80 (Night Shift) f120 (drag) f152 f170 f190 (Apply) f228 f250 bit-identical; f158 / f234 (mid-morph: blended cached levels) max 11 / 7, mean 0.001 / 0.002; f280 (pointer resting on a device row: the cache was measured unhovered) max 27, mean 0.015.
- 2026-12-06 gates: run_w2 PASS (w7_zk_components 68 checks), run_w4_gpu PASS (incl. w5_bake on the moved artwork), run_w3_glass PASS, kit PASS, run_lint PASS (zk_centre*, parity 42 files); out/zagkit_lint demo/zk_*.zag 0 findings; zk_centre audit=0 dark and light.
- 2026-12-06 zk Control Centre fixes (before/after 2x renders and 1:1 slider crops in out/review/zkfix/):
  (1) Footer gap: a floating surface (`zk.glass`, `zk.window`) in a row now hugs its content and sits at the row top (ui/stack.zag `selfal` = CSS align-self, set by zk.zag `float_in_row`; an explicit parent `zk.align` still wins, `zk.fill_h` opts back in to equal heights; cards still stretch). The Display panel ends 24 pt under Apply instead of pinning the footer under ~95 pt of air; the demo's `zk.spacer` before the divider is gone (obvious code is now correct; a spacer there takes nothing). desk_checks panel frame 568 -> 80 (hugs).
  (2) C7: slider end glyphs keep their 24 pt slots (stacked tracks line up) but each glyph's ink sits on the track side of its slot (paint `icon_edge`, icon lane 5), so the visible glyph->track gap is 8/8 (Brightness) and 7.5-8/8 (Sound), was 14/11 and 14.5/12.5. Trade-off: the outer insets now differ by the inks' widths (12 vs 6.5 pt), the glyph reads as part of the track.
  (3) Light render showed "Dark" selected: `n.appearance = zk.appearance(ui, n.appearance)` applies the theme and returns the selection that agrees with the host (`light`/`dark` override Light/Dark; Auto already follows). Replaces `zk.theme(ui, zk.appearance_at(...))` in zk_centre, zk_display, tests/w7_zk; cheatsheet updated. Audit 0 both themes; lint PASS.
- 2026-12-06 live host hang fixed (verified): the `--exact` hang was the main thread stuck in `waitUntilCompleted` in the measure readback inside zk.settle (0% CPU after ~frame 48): a measuring frame rewrote shared GPU buffers while the previous present was still in flight. Fix: `present_idle` before any measuring frame; every GPU wait is `mtl.wait_bounded` (2 s poll, then the present is marked stalled and refuses frames); `--run-ms` is checked on the wall clock at the top of `live.frame`. Verified at 2x: `--exact` ran 111 frames with no hang, and `--run-ms` ended it; the default tour presents all 281 frames, 2 measures, 90 fps without snapshots (the bounded poll costs nothing measurable; each `--snap-frames` readback costs ~1 s, so timing runs must not snap). Parity vs zk_centre_replay is unchanged: 10/13 frames are bit-exact, and f158/f234 (mid-morph cached blend, max 11/7) and f280 (hover over a cache measured unhovered, max 27) still differ. Measuring morph frames, or re-measuring after movement, would fix those, but a measure costs ~0.35 s at 2x (up to six full paints, each with a full readback), so it would stall every morph and hover: reverted. NEXT: make measure cheap (read back only the text bands, or compute contrast on the GPU), then measure in motion. Build trap: in zsh an unquoted `$FW` is ONE argument (no word splitting), so the frameworks don't link (`unresolved ... _CGColorSpaceCreateDeviceRGB`); use the build script or `sh`. Build scripts now run one znc at a time at nice 19.
- 2026-12-06 retired the hand-built stack: deleted demo/centre.zag, demo/app.zag, demo/live.zag, tools/build_host.sh, ui/kit.zag. Moved verbatim into the new zk/base.zag (imported as `zb`): `Pal`, `ta`, `ia`, `palette`, `palette_light`, `palette_mix`, `palette_mix_c`, `soft_shadow` (zk.zag, zk/look.zag, zk/paint.zag, zk/theme.zag use `zb.`). tests/w5_bake.zag now bakes art/wallpaper.zag `field` plus one zk window surface (zk/paint.zag `glass_surface`, traffic lights, a title) on the GPU and on the CPU (the Gpu handle switched to its CPU backend, the path zk takes with no device), with zk/host.zag's staging sizes; same checks (bakes >= 1, commands recorded, worst <= 0.02 against the GPU copy every frame starts from). Comments in art/, zk/, host/, render/metal/compose.metal (shader_src.zag regenerated with tools/embed_shader.py, comment-only diff) now point at the zk equivalents; docs/w6/TONIGHT.md Build is the zk commands. w4/w5/w6 docs keep the old names as history. Control Centre dark and light renders at 2x are byte-identical before and after (out/w8before, out/w8after).

## interactive frame cost: cheap measure, per-run legibility memory (2026-12-06)

Symptom: interactive zk apps felt "slow as hell". Cause, measured with the new `--bench` (every zk app; `tools/zkbench.sh` prints the table for centre, gallery p0-p4, examples p0-p9): the window host measured contrast with a whole-frame readback and a software-pow scan, and keyed its cache on every node's string lane, so any text change (a slider's "62%", typing, a counter) was a ~0.3 s measure frame; mid-morph and hover frames reused stale levels (live differed from offline at f158/f234/f280).

Root causes (Control Centre, 2x, dark; light in brackets; ms per frame, before = HEAD de58f39 with timers only):
1. `aud.contrast_t`: 126 [121] ms per call (3 calls / frame offline). `box_contrast_p` called `hst.lum_at` per pixel: three software `pow_d` (decode), a software `sqrt_d`, a malloc'd histogram; ~600k pixels.
2. `hst.host_end` readback: 17.4 [16.3] ms per pass (resolve ~12 + encode kernel + 9.5 MB copy ~8).
3. GPU resolve 12.0 [11.1] ms: the glass material kernel and the shadow kernel were dispatched as 1x1 threadgroups (one pixel per 32-wide SIMD group: 1/32 occupancy; their per-pixel bounds checks were already there). 8x8 groups: 7.0 ms, identical pixels.
4. live `signature` (every node's kind + string lane): any text change re-measured the screen (up to 6 paints, each a readback + 126 ms scan).
5. caches held two theme ends for one signature: morph frames blended them, hover frames used an unhovered measurement.

What changed:
- `zk/audit.zag`: `dec` as an exact 256-entry table (the same f64 values), the luminance bin read off a 65538-entry table in `Host` (`bint`, filled once; cells that straddle a bin edge fall back to `sqrt_d`, so bins are identical), a per-call colour -> bin memo, no per-pixel call; `eval_hist` split out. The final offline report reads the contrast the last pass measured (`cres`) instead of scanning the same pixels again (offline measure: 3 scans -> 2, then 2 -> 1). `contrast_t` has modes: 0 scan a readback, 1 gather the runs' boxes, 2 evaluate GPU histograms; and a mask (`only`) so a pass can measure just the flagged runs.
- `render/metal/hist.metal` (own library; embedded in `shader_src.zag`), `gpu.zag` `fbg_hist`, `gpu_glass.zag` `load_hist_shader`: one threadgroup per text box encodes its pixels exactly as the encode kernel does (tone map, sRGB, the same dither), takes the decoded luminance and counts the same 512 bins, in the same command buffer as the resolve: no frame readback, no per-pixel host work. The host evaluates the percentiles. If the kernel is missing (or `--cpu-hist`), the readback scan is the reference and the fallback; the two agree on every run of every frame checked (below). The float luminance can differ from the host's double only for a pixel within ~1e-7 of a bin edge.
- `render/gpu.zag`: glass material and shadow dispatches 8x8 (`(n + 7) / 8`, 8, 8); `fbg_record_only`, `set_skip` (bench).
- `zk/legible.zag` (new), `zk.zag` settle: a per-run memory keyed twice. K1 = what the run is (structural slot, kind, rect, text, style, role, lanes, theme, scale), K2 = what is behind it (hash of every recorded command within 64 pt of the run, except glyph runs and content scrims: fills, glass, shadows, images in painter's order, so a hover highlight, a moving pane, a dragged fill, the morph all change K2 of the runs near them and no others). A frame in which no run changed: one record, no readback. Changed runs restart at level 0 and are measured exactly as the offline host does (one level per pass, 6 measurements, the frame is the image painted before a last raise). A shade (level > 2) darkens its neighbours, so when any run shows or ends on one the frame is settled all together from level 0. The first pass reuses the first record when nothing was painted above level 0.
- `zk/live.zag`: signature / restore / save and the two theme-end caches are gone; `--exact` still measures everything. `zk.measure_pending` / `settle_measure` let the window wait for the previous present (present_idle) only when a frame has runs to measure.
- Debug/bench keywords on every zk app (offline): `--bench` (41 frames, per-phase table), `--incr` (the window host's incremental measure, offline: must give the same PNG), `--bench-dirty`, `--cpu-hist`, `--lv-trace`. `tools/zkbench.sh` runs them.

Control Centre (2x, ms per frame; the measure column is one pass of the window host's measure):

| | before | after |
|---|---|---|
| declare / layout+audit | 0.07 / 0.17 | 0.12 / 0.12 |
| interactive frame: record (CPU) + encode (CPU) | 3.1 + 0.9 | 3.1 + 0.8 (+0.8 K1/K2 on a live frame) |
| interactive frame: GPU resolve, waited | 12.0 (light 11.1) | 7.0 (7.2) |
| one measure pass: contrast scan | 126 (121) | GPU histograms: 0.1 + eval 0.4 |
| one measure pass: resolve + readback | 17.4 (16.3) | 7.4 (resolve + histograms) |
| measure frame, dark (2 passes) | ~290 (2 passes of record + readback + scan) | 22 |
| measure frame, light (1 pass) | ~145 | 11.7 |
| frame with a changed text, nothing else | measure frame (above) | the runs near it only: 1 pass |
| frame with nothing changed | 0 | 0 (one record) |

Other screens, dark, 2x (ms per frame; `tools/zkbench.sh` prints the full row). Interactive frame = GPU resolve, waited (CPU record + encode is 0.3-3.2 + 0.1-0.8 on every screen, unchanged). Measure frame = what a changed frame costs when every run must be measured: before the offline measure (record + readback + scans, final report scan included), after the window host's measure with its memory forgotten (first record + classify, repaints, GPU histograms, evaluation):

| screen | interactive GPU before -> after | measure frame before -> after |
|---|---|---|
| centre | 12.0 -> 7.2 | 290 -> 22 (dark), 145 -> 12 (light) |
| gallery p0 | 7.5 -> 6.1 | 143 -> 20 |
| gallery p1 | 8.0 -> 3.9 | 254 -> 14 |
| gallery p2 | 6.2 -> 3.7 | 52 -> 6 |
| gallery p3 | 8.7 -> 6.0 | 141 -> 20 |
| gallery p4 | 3.1 -> 1.8 | 61 -> 2.4 |
| examples p0 / p1 / p2 / p3 | 2.0 -> 1.7 / 1.3 -> 1.3 / 3.7 -> 2.4 / 1.5 -> 1.2 | 92 -> 7 / 123 -> 5 / 238 -> 18 / 150 -> 16 |
| examples p4 / p5 / p6 | 4.6 -> 2.4 / 1.6 -> 1.4 / 1.6 -> 1.4 | 41 -> 3.5 / 70 -> 4.3 / 374 -> 20 |
| examples p7 / p8 / p9 | 4.3 -> 2.5 / 1.6 -> 1.5 / 4.6 -> 2.4 | 109 -> 7 / 91 -> 5 / 148 -> 31 |

(The slow measure frames are the ones that need 3-6 passes: text that cannot reach its bar until a level-5 row shade; a still frame, or a hover that changes no run, costs none of this.)

Parity (nothing in the pictures changed):
- offline renders byte-identical before/after, with the same audit output: centre dark+light 2x; gallery p0-p4 x desktop/phone x dark/light; examples p0-p9 phone and p5 desktop x dark/light (42 renders for gallery/examples, all audit=0).
- the window host's measure, run offline (`--incr`), against the full measure over the whole Control Centre tour: all 281 frames byte-identical, with the CPU scan and with the GPU histograms (the intermediate versions failed at f160/f237: a row shade's neighbours, and an image painted before the last raise; both fixed above).
- live window (`zk_centre_live --script --scale 2 --snap-frames`) vs `zk_centre_replay`: f3 f30 f48 f80 f120 f152 f158 f170 f190 f228 f234 f250 f280 all max diff 0 (f158/f234 mid-morph and f280 hover were 11/7/27 before). The tour (every frame the pointer moves; the morph) presents 300 frames at 34 fps with 272 measuring frames (before: ~3 fps if it measured, or stale levels).

Left: GPU resolve is the floor (7 ms at 2x on the Control Centre, 4.7 of it the glass blur and material kernels); a measure frame cannot go under ~8-12 ms without a partial resolve (clip the blur and material dispatches to the dirty bands). Interactive frames CPU 4 ms, GPU 7 ms pipelined: ~140 fps at 2x on the Control Centre, more on the lighter screens.

Gates after this change: run_lint PASS (6 fixtures), run_w2 PASS, run_w4_gpu PASS, run_w3_glass PASS, kit/tests/run.sh PASS.

## speed during motion: the lagged in-frame measure (window host)

Problem: hover, springs and the pointer's specular changed the backdrop hash of nearly every frame, so the live Control Centre tour blocked on an exact measure in 272 of 300 frames (34-35 fps, vs ~90 with no measure).

Change (window host only; the offline host and `--exact` keep the exact multipass):
- A frame whose input changed, or in which a spring or the morph is moving, is measured in the frame it presents. The text_hist kernel is queued in the SAME command buffer as the resolve and the present (`gp.hist_enqueue`, `pres.fbg_resolve_present_h`): no second record, no resolve, no readback. The previous frame's counts are read after `present_idle` (it already waited there), evaluated, and any run still short is raised one level for the NEXT record (`zk.lag_read`, `leg.lag_apply`): the levels follow the picture by two frames.
- Only runs whose K1/K2 key changed are measured (the per-run memory is kept). A dirty run is painted at the level it was last painted at (`plv`, keyed by slot+kind), so nothing flickers; during motion levels only rise.
- Nothing lagged is written to the memory table. After motion one more frame is always drawn (`hot` while `lagpend`); with the input still and no spring moving it takes the exact blocking path, so a still window converges to what the offline host renders. The first 3 frames, a resize, a frame with more than 8 runs that have no level at all (a new screen) or more than 512 flagged runs take the blocking path too.
- `zk.settle` in a window: `prime(lag)`, record, `classify(keep)`, `contrast_t` mode 3 (boxes plus meta for the later evaluation), `lag_eval`.
- Live prints `measured=` (blocking measure frames) and `lagged=` (frames with in-frame boxes); `--trace --lag-trace` prints the mode per frame.

Result (Control Centre tour, `--script --scale 2`, no snapshots): presented=300 measured=10 lagged=273 fps=98 (before: measured 272 of 300, 35 fps). All 10 blocking frames are frames 0-2 (first frames) or still frames (198-200 and the tail, 279+), none during motion.

Parity (live `--snap-frames` vs `zk_centre_replay`): f3 f30 f50 f80 f84 f120 f198 f280 f299 max diff 0 (f198, f280, f299 are settled frames; f3-f120 happened to need no level change). Mid-motion frames differ by the lag: f160 (mid-morph: the offline frame already has the row shades, the live one is still raising levels) 1.1 M px max 163; f190 20.6 k px max 72; f236 13.4 k max 46; f250 1.5 k max 27 (hover springs still moving).
Offline: 42 gallery/examples renders and centre dark/light byte-identical to before this change.
Gates after this change: run_lint, run_w2, run_w4_gpu, run_w3_glass, kit/tests/run.sh all PASS (lagged measure).


## morph without under-contrast text (window host)

The lagged measure left mid-morph text low-contrast (f160: levels climbed one step per frame; 1.1 M px, max 163). Now:
- When a morph begins (or turns around) `zk.morph_begins` -> `measure_end`: if any run has no remembered level at the theme it heads to, one blocking measure at that theme (paint at the target, `measure_dirty`) fills the memory. The lagged raises are cleared (`leg.reset_lag`).
- In a morph the lagged level is seeded per run from the memory of the two ends (K1 at theme 0 and at theme 1, `leg.k1of`), blended by the shown theme, max with the lagged raises, clamped to the theme's top level (5 dark, 2 light). Raises are not carried over from before the morph or into the end of it.
- Lagged raises can jump a second ink level (never into the row shade) when the run is far short (contrast < 0.7 of the bar) (`aud.lag_eval`).
- The middle of the morph (shown theme 0.35..0.65, every surface near mid-grey, text needs the most ink and fast) is measured exactly with a blocking pass instead of lagged (`band` in zk/live.zag). A seed cannot predict that crisis.

Live tour (`--script --scale 2 --snap-frames`, vs the offline replay), band 0.2..0.8 build: f157 28 (1.7 k px, t=0.03), f159 0, f160 0, f163 7, f166 1, f170-f190 0, f198 0, f236 0, f250 28 (hover springs moving), f280 0, f299 0; f3 f30 f80 f120 0. (Before: f160 163, f163..f190 72.)
Cost: the exact frames at the crisis take ~100 ms each (up to 12 passes with row shades) and measure_end ~15-20 ms. Tour fps, no snapshots: band 0.2..0.8 (3 exact frames) 76 fps, band 0.35..0.65 (1 exact frame) 86 fps, measured=14 (no band: 92-98, f160 diff 163).
Gates after the morph change: run_lint, run_w2, run_w4_gpu, run_w3_glass, kit/tests/run.sh all PASS; offline renders (42 + centre dark/light) byte-identical.

## morph legibility by ink polarity; row shades retired (2026-12-07)

Defect: mid-morph (centre tour f160, f237) the offline renderer painted wide dark row shades behind "Display, devices and media", the Now playing block, "Devices", Brightness/Sound, "Applies to 2 displays": smudges. Root cause: two places used `theme < 0.5` as the ink's polarity, but the text flips at its surface's own crossing (glass 0.28, screen 0.365, zk/base.zag palette_mix_c). Between the crossing and 0.5 the text is already dark ink, yet (1) `legible_col` pushed level-2 ink toward WHITE (greying dark text: "Brightness" turned light grey), (2) the audit measured as light ink, and (3) the escalation went on into row shades, which darken, so dark ink only lost contrast and climbed to level 5.

Design:
- Ink polarity is the palette's own text crossing: `legible_col` uses `p.tk`, the audit measures each run in the polarity it is painted in (`th.ink_light(theme, on_glass)`, the same smoothstep as the palette). At rest tk = lt, so nothing at rest changes. Mid-morph every run now gets full-strength ink of the right polarity; the deficit no longer arises. No palette change was needed.
- The wide row shade is retired (`paint.row_shade`, `shade_band`, `leg.shaded`/`mark_all`, the coupled settle in `measure_dirty`). Survey at rest (62 renders): the light theme never went past level 2; the centre never past 1. Four dark runs needed more than full ink (chat bubble "Are we still on for Thursday?", the plain buttons "Forgot password?", "Skip", sheet "Cancel": light-blue/white ink on a bright patch of wallpaper; even pure white is under 4.5:1 for "Skip"). For those, levels 3..5 now exist only at rest in the dark theme (`th.lv_top(theme)`: 5 at theme 0, else 2), and they are a glyph-shaped shadow (`paint.ink_shadow`: the run's own glyphs in black on two rings, 1 and 2 pt, 8 taps each, alpha 0.35 x shade_a), i.e. a 2 pt web text-shadow, not a band. A morph never goes past full ink. Runs are independent again (a shadow never reaches a neighbour).

Images (out/review/morph/): before/ and after/ (tour frames 150-176, 226-252 and settled frames; rest/ = centre, gallery, examples), crops/ (1:1 left and right panels, before | after, f156-f164 and f232-f240; live_vs_offline_f160/f162), rest_crops/ (the four example runs that changed at rest, before over after).

Parity / results:
- Offline at rest: centre dark+light and gallery p0-p4 x desktop/phone x dark/light byte-identical to before, audit 0. Examples: light and 7 of 10 dark screens identical; ex p2/p3/p6/p9 dark change deliberately (band -> glyph shadow), all audit=0; `--incr` equals the full measure on those four.
- Centre tour offline: only the morph frames f159, f160, f237, f238 change (f160: 1.1 M px, the bands gone, all text dark ink); every other frame of 150-176/226-252 and f3/f80/f198/f280/f299 byte-identical.
- Live (`--script --scale 2 --snap-frames`) vs replay: f3 f30 f80 f120 f150 f198 f280 f299 max diff 0; mid-motion f158-f162 / f236-f238 differ by 2-37 k px (max 10-66), the lagged levels, both clean. Tour without snapshots: presented=300 measured=12 lagged=273 fps=94.

Gates after this change: run_w2, run_w4_gpu, run_w3_glass, run_lint (6 fixtures), kit/tests/run.sh all PASS.

## status pills legible through the morph (2026-12-07)

Defect: the Control Centre's green chip "Synced 2 min ago" (zk.pill, Tone.success, on the window's glass) went low-contrast mid-morph while the rest of the text had been fixed (83256fb). Root cause, three parts:
1. `th.tone_ink` keyed the tone's lightness on `p.lt` (the theme), `mix(0.88, 0.42, lt)`, not on the ink polarity `p.tk` (the surface's own text crossing). Mid-morph the label sat at OKLab L ~0.6-0.65, the same mid-grey as the glass under it, with none of the `tb` promotion the text tiers get at the crossing. (Plain/tinted button labels, the selected tab label and the nav back link share `tone_ink`.)
2. The pill label was not a measured run: `contrast_t` and `leg.measurable` only knew K_TEXT and K_BUTTON, so the audit never saw it (not even in `verbose`) and the legibility levels never adapted it, offline or live. It was already under the bar at rest in the dark theme (4.1:1), as were gallery/examples pills (down to 2.9:1).
3. A translucent wash cannot help near the crossing: the glass there is mid-grey, where even full black/white text measures 2.4-4.8 in a still at theme 0.35.

Design (kit level; nothing for the app to set):
- `th.tone_mark(p, tone)`: the tone at the polarity's lightness, `mix(0.88, 0.42, p.tk)` (the status dot). `th.tone_ink` = the mark promoted toward `p.text` by `p.tb`, like every text tier (button labels, tab, back link). At rest tk = lt and tb = 0: unchanged.
- The chip owns its backdrop, so through the morph it carries its own contrast: `th.chip_q(p) = max(p.tb, 4 lt (1 - lt))` (0 at rest, 1 mid-morph). `chip_back`/`chip_back_a`: the fill goes from the tone wash to a tonal backing on the far side of the ink (OKLab L 0.30 under light ink, 0.94 under dark ink, chroma x0.45, alpha up to 0.86); `chip_ink`: the label goes toward the full-strength primary by q. A first version used `tb` only: offline it passed with level raises, but past the crossing (theme 0.55-0.8 on still mid-grey glass) the label needed a raise, and in a window the lagged raise came two frames late (live f161 3.2:1, f235 3.6:1). With q the chip needs no raise anywhere in the morph. The glass is untouched.
- The pill label is a measured run (audit `contrast_t`: T_LABEL in the box after the dot, 22 pt lead, 12 pt tail; `leg.measurable`; `mark_partial`; audit paths name it `pill`). Its lane 1 is its legibility level: `legible_col` (tone path) for levels 0..2; levels 3..5 (at rest dark only, `lv_top`) deepen the capsule itself (`th.chip_deep`: a scrim inset 2 pt inside the chip, alpha 0.25 per level, max 0.75) instead of a glyph shadow. The scrim is a shadow command with the scrim flag, so the window host's backdrop key (K2) ignores it, like the glyph shadow (a level-dependent fill would have changed K2 and re-measured every frame).
- Debug keyword for any zk app on the offline host: `theme=0.35` renders that theme value (a still of the morph).

Chip contrast (the audit's own measure, `zk_centre out.png 2 theme=T verbose`; before measured with the same method on the old render):

| theme | 0 | 0.15 | 0.25 | 0.3 | 0.35 | 0.4 | 0.45 | 0.5 | 0.55 | 0.65 | 0.8 | 1 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| before | 4.1 | 3.3 | 2.6 | 2.4 | 2.1 | 1.9 | 1.6 | 1.4 | 1.2 | 1.3 | 2.3 | 4.9 |
| after | 4.8 | 7.2 | 10.9 | 15.0 | 13.2 | 14.3 | 15.0 | 15.3 | 15.1 | 14.0 | 9.9 | 4.8 |

Also after: 0.05 4.7, 0.27 8.6, 0.28 (the crossing itself, mid-flip) 4.6, 0.29 12.9, 0.6 14.6, 0.7 12.8, 0.9 6.9, 0.95 5.8. Other runs' audit counts at those stills unchanged (the bare-glass text still falls short mid-morph, as before: a separate limit, see above).

Images: out/review/chip/ (chip_t<T>.png before | after at 2x, chip_all.png stacked; before/ and after/ full frames; rest_*.png before over after for the stills that changed at rest; tour/ replay frames; live/ window frames; live_vs_offline_chip.png offline | live for f158-f163, f235-f240).

Renders that changed (all deliberate: pills that failed and are now measured):
- centre dark: the chip only (2115 px; 4.1:1 at rest -> level 1, 4.8:1). centre light byte-identical.
- gallery desktop p0 and p3 dark (the same pill row): Live 4.5 / Beta 3.7 / Late 2.9 / Failed 3.9 / Draft 3.9 -> 5.9 / 4.9 / 5.5 / 4.8 / 5.1 (levels 1..5; Beta/Late/Failed/Draft use the deepened capsule, which leaves a thin rim of the wash).
- examples p4 dark: "+2" 4.0 -> 5.2 (the other stat pills raised a level); p7 dark: "Rear Admiral" raised one level, 4.9.
- every other gallery/examples render (all light, the other dark) byte-identical; all audit 0.
- `--incr` equals the full measure on centre dark, gallery desktop p0 dark, examples p4 dark.
- Centre tour replay vs the previous tour frames: every difference is inside the chip (x 1039-1327, y 232-279 at 2x); f170-f231 (light) identical; the dark rest frames differ by the chip's level 1.
- Live (`--script --scale 2 --snap-frames`) vs replay, chip only: settled frames max diff 0; mid-morph f158-f163 / f235-f241 max diff 1-37, chip >= 4.8:1 on every captured frame (offline 4.8-15.2). Tour without snapshots: presented=300 measured=12 lagged=273 fps=93 (was 94).
