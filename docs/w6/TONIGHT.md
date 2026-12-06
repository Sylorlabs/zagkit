# W6 tonight: resume log

A new session or a cloud run starts here. The plan is to bring the Control Centre demo up to the quality of the best web UI. Nothing should look like a 1990s UI.

Branch: `zagkit-unify`. After every finished item, commit and run `git push origin zagkit-unify`.

![Latest frame](frame.png)

## Rules
- **Gate before every commit:** `./tests/run_w4_gpu.sh && ./tests/run_w3_glass.sh && ./kit/tests/run.sh`.
- **Render a 2x still, look at it, then copy it here.** Use `sips -s format png` to compress it, because our encoder writes stored deflate.
- **Models:** Sonnet subagents do mechanical and infra work; Opus subagents do design.
- **Ownership:** each agent owns separate files and never commits. The main session verifies and commits.
- **Cloud:** cloud runners are Linux with no Metal, so the GPU fixtures print SKIP there. The cloud can do design and CPU-path work; GPU checks need the Mac.

## Build
The hand-built stack (demo/app.zag, demo/live.zag, demo/centre.zag, ui/kit.zag, tools/build_host.sh, binaries `zagapp` / `zagkit_live`) is retired; the Control Centre is now demo/zk_centre.zag on zk (docs/w7/API.md). One znc at a time, at `nice -n 19`:
```bash
./tools/zkbuild.sh demo/zk_centre.zag                     # offline stills -> out/zk_centre
out/zk_centre out/still.png dark 2                        # [out.png] [dark|light] [scale]; run from the repo root (font lookup)
./demo/build_zk_live.sh centre                            # -> out/zk_centre_live (window) + out/zk_centre_replay (offline reference)
out/zk_centre_replay scratch.png auto 2 --snap-frames 3,40,155 out/fr   # tour frames as PNGs (step 1/30 s, clicks included)
out/zk_centre_live --script --snap-frames 3,40,155 out/lf  # the same tour in a window (needs a display)
./demo/build_zk_live.sh centre --run                      # build, then run the window for 8 s
```

## Checklist
- [x] 0. Checkpoint: pure-Zag Inter text, 2x device scale, W6 liquid glass, Control Centre redesign
- [x] 1. Get rid of the gradient banding: dither in the final encode, identical on CPU and GPU
- [x] 2. Layout defects: stray dark box in Now Playing, dark band where the panel overlaps the window edge, contrast of the selected segment, shadow slab
- [x] 3. Real typography: Inter Medium and SemiBold atlases, GPOS kerning, font lookup that doesn't depend on the current folder
- [x] 4. Live window at 120 Hz: present straight to the CAMetalLayer drawable, display-link pacing
- [x] 5. Motion: springs, a liquid segmented thumb, specular that follows the pointer, press squish, dock magnification
- [x] 6. Glass polish: Gaussian-quality blur, a legibility parameter, merged shadow, light theme
- [x] 7. Design review passes (after 3, 5 and 6)
- [x] 8. Kit stack (iPhone galleries) to the same bar

## Known issues
- Compiler/runtime: every non-byte pointer element (`*i32`, `*u16`, `*f32`, `*f64`, `*bool`, ...) is a full 8-byte word on this backend (stores are 8 bytes wide), so `_zag_malloc(count * 4) as *i32` overruns the block and corrupts the allocator ("corrupt allocator free list"). Size such buffers `count * 8` (`al.words(count)`); only `*u8`/`*i8` have stride 1. Odd byte sizes are not a problem by themselves.
- `app.zag` frames mode misses clicks when the frame step is above 1.
- Live 2x before item 4: 23 fps (41 fps at 1x); the 12.7 MB RGBA copy plus a CGImage every frame.

## Log
- 2026-12-01: checkpoint pushed (step 0).
- 2026-12-02: usage limit hit mid Round A; agents resumed after reset.
- 2026-12-02: typography: Inter Regular/Medium/SemiBold atlases (ui/type.zag), GPOS kerning, cwd-independent font lookup. The 16-slot atlas limit in render/gpu.zag lands with the glass/banding commit.
- 2026-12-02: banding fixed (TPDF dither in the encode + a 16385-knot sRGB table): render/hdr.zag + compose.metal, committed with glass because hdr.zag is shared.
- 2026-12-02: live window presents through CAMetalLayer (render/present.zag, present.metal): 2x 21 -> 119 fps, 1x 38 -> 120 fps, idle 0.1% CPU. `fbg_record` split in gpu.zag and the regenerated shader_src land with the glass commit. Window pixels not yet checked by eye (screencapture came back black).
- 2026-12-02: layout fixes (the stray box was the Apply glow drawn at 1x; 32pt panel overlap; recessed segmented track) + motion (springs substepped at 1/240 s, liquid segmented thumb with glass_merge, pointer specular, dock magnification). Contact sheet: motion-contact.jpg. Glass polish (Gaussian blur, shadow fix, legibility) committed in its in-progress state; all gates pass.
- Design follow-ups from self-critique: the panel's left edge still shows a window strip; magenta contrast is about 4:1; the segmented thumb is a little candy-like; dock magnification 1.32x could drop to 1.25x; the toggle colour fade goes muddy; a panel blur above 18 overflows the GPU staging buffer and falls back to the CPU.
- Build trap: delete a binary before rebuilding over one that just ran, otherwise macOS kills the next run (exit 137).
- 2026-12-02: glass polish finished. Its final state is in 12008fc: separable Gaussian (CPU/GPU bit-exact), no shadow slab, legibility (1.0 = about 5.2:1 white text), merged shadows, light-backdrop edge, Vulkan shader regenerated. Gaps: big blurs are costly (needs a half-res blur), no milky light-mode tint.
- 2026-12-02: kit stack pass: visible elevation (two-layer shadow + lift + edge light), TPDF-dithered gradients, antialiased corner borders, mono SVGs in the text colour, avatars, a Paper accent at 4.6:1. Log in KIT-REVIEW.md; renders kit-style.jpg and kit-fx.jpg. Remaining: white on the dark-theme accent is 2.9:1 (a brand decision); the kit's glass still uses a box blur.
- 2026-12-02: review + fix loop (REVIEW.md): 15 defects fixed: smoky dark glass panel (no overlap, 40pt margins), vector icon atlas ui/icons.zag, a Sound slider, flat Apply button, lighter shadows, 1.25x dock, staging sizes from centre.stage_*_px (blur 24 on the GPU), light appearance via `zagapp light`.

## Next loop (ranked, from REVIEW.md and the kit review)
1. A faint grey band on the glass bevel (render/glass.zag)
2. Glass window: needs a half-res blur for cost first
3. The Apply button is the heaviest element
4. Toggle colour blend in OKLab
5. Picking Light should switch the theme live; the light wallpaper and panel edge are weak
6. Kit: stair-step corners on the fx-gallery glass card; the kit glass still uses a box blur; the tab bar isn't glass
- 2026-12-02: design loop 2: footer pill Apply button, OKLab colour blends, a live Light/Dark/Auto morph (palette in OKLab, a pastel light wallpaper, milky light glass, GPU re-bake per morph frame), two header tiers, a hairline dock rim, a dusk-lake album art, a 300-frame tour. Glass loop 2 checkpointed mid-flight (milk param, half-res blur in progress). Renders: frame.png, frame-light.jpg, theme-morph.jpg.
- 2026-12-02: glass loop 2 done (b632119): bevel grey band fixed, half/quarter-res blur (window 15.9 -> 5.2 ms), milky light glass.
- 2026-12-02: design loop 3: light text contrast 1.8 -> 5.3-7.1:1 (ui.ta/ui.ia), dock smudge removed, the morph keeps text readable (worst frame 3.7:1 at 30 fps), the app window is now frosted glass baked into the static layer (no per-frame cost), tests/w5_bake uses the app's stage sizes.

## Next loop candidates
- Light panel bevel shows a faint grey double edge at the bottom (glass)
- The Apply colour passes through teal on the green->blue return
- The dark device group reads cooler grey than the indigo frost
- Verify the live window at 120 Hz with the glass window + morph (someone has to look at it)
- w5_bake worst=92 with glass in the bake (passes tolerance; investigate CPU/GPU rim drift)
- 2026-12-02: polish loop 4: light-bevel double edge gone (inner dark line fades on edges away from the light), w5_bake drift 92 -> 23 (the CPU window glass now draws in paint_shadowed order), Apply fades via neutral (no teal), indigo device group, lighter light-theme shadows. Remaining: dark dock lip, grey-mauve switch group, live 120 Hz still unverified by eye.
- 2026-12-02 bug-fix pass: (1) `zagapp frames` simulates every frame from 0 (dt 1/30, same state as step 1) and resolves/writes only sampled ones; `frames 0 300 10` PNGs are byte-identical to the step-1 frames (max diff 0). (2) render/ttf.zag: font probing builds paths in one scratch buffer (freed); only the final `_zag_read_file` path still concatenates (checker ties the returned view to its path), a few hundred bytes per atlas. (3) live window is now explicitly non-resizable (fixed-size UI); CAMetalLayer has no preferredFrameRateRange, nextDrawable + displaySync paces at the display rate (measured 111-119 fps), dead request removed. (4) `zagkit_live N scale 0 0 --snap out.png` reads the presented drawable back to a PNG: identical to `zagapp still` (max 0, mean 0 at 1x and 2x). (5) gfx/raster.zag shadow table has a 2-entry LRU; st_accent gradient starts at the verified 4.6:1 point; tab-bar selected pill no longer casts a shadow (k_backdrop_ex). (6) core/alloc.zag `al.round8`: use `_zag_malloc(al.round8(n))` for any computed size (a wrapper hides the alloc from the ownership checker); applied across render/ kit/ gfx/ host/ demo/ core/ tests/.
- 2026-12-03 live verification: `zagkit_live ... --script` / `--snap-frames 50,120,155,160,190,235,240 <dir>` replays the offline tour (centre.script_*, dt 0.0333, no wall clock) through the CAMetalLayer path and reads the drawable back per frame; all 7 frames are byte-identical to `zagapp frames` (max 0, mean 0, 2x, incl. mid theme-morph 155/160 and mid segmented/slider frames).
- 2026-12-03 x11_cpu.zag: did not compile at all (import "rt.zag", top-level `let`, enum literals, owned-allocation escapes, returned view). Fixed; now `pub`, `x11_cpu_pixels` replaced by `x11_cpu_read` (copy-out). znc has no Linux userspace target (`--target linux-x64` unsupported), but the file is pure Zag, so tests/x11_cpu_smoke.zag builds and RUNS on macOS (clear + clip + rounded rect, pixel check passes).
- 2026-12-03 tests: w2_layout and w2_render_iface build and pass (new tests/run_w2.sh; w2_widget_tree still fails to build at HEAD, excluded). w2_render_iface had real test bugs: `iface.OK` compared as a function value (submit never recorded), and diff expectations ignored that diff dirties the whole changed middle range. Contracts added: core/layout.zag children_styles `@borrows`/children_results `@borrows_mut`, render/iface.zag cmd_eq `@borrows`.
- 2026-12-03 render/ttf.zag path leak: still open. Checker ties `_zag_read_file`'s view to its path argument, so freeing the file contents is "release through a borrow" and freeing the path is a double free (tried scratch buffer, local `@borrows` extern, wrapper, int round-trip). The dynamic (exe-relative / $ZAGKIT_ROOT) path leaks a few hundred bytes per atlas; literal folders allocate nothing.
- 2026-12-03: open items closed: all informational text >= 4.5:1 on every tour frame (37 boxes measured) except one segmented-flight frame (needs a text clip primitive); 0.6pt hairline rims on all glass; orchid slider tracks; hovered rows step up contrast; pointer face light limited on dark glass.

- 2026-12-03 text clip: `text.draw_clipped(fb, atlas, x, y, s, color, alpha, cx0, cy0, cx1, cy1)` (points; AA fractional edge coverage; GPU glyph record lanes 9-12 + glyph kernel clip, shader_src regenerated); w5_frame has a split-text case (clipped_text_worst 0, GPU==CPU). segmented_liquid draws each label dark inside the chip rect and light outside it; the coverage-switch hack is gone. Worst segmented label 3.38 (frame 157) -> 4.54:1 (frame 159); all other tiers unchanged.
- 2026-12-03 w2_widget_tree: builds and passes, in tests/run_w2.sh. core/widget.zag: WidgetTree is an @resource with four @owned arrays created by `widget_tree_new(cap, draw_cap)` (the old init stored a fresh allocation through a pointer); `widget_tree_init(&tree)` zeroes them, `widget_tree_deinit(&tree)` consumes the tree.

## Still open
- ttf final-path leak: blocked on znc (_zag_read_file's returned view is tied to the path; needs a return-borrow contract)
- x11_cpu untested on real Linux (znc has no Linux target; no host/x11.zag yet)
