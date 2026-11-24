# ZagKit native backend — work prompts

Context for every prompt: the pure-Zag PrismStudio workbench lives in
`/Users/Shared/micah/Documents/Zagkit-native/zagnative/` (`workbench.zag`,
`raster.zag`, `font.zag`, `app.zag`, built by `./build.sh` with
`/Users/Shared/micah/Documents/zag/zag-poc/znc-macos-arm64`). Rule: **100% native
Zag** — no C/Objective-C shims, no HTML/JS, no foreign UI or render engines.
Public OS ABIs (syscalls, libobjc message sends, X11/Wayland wire protocol,
Metal via the ObjC runtime) are allowed only as narrow seams called from Zag.
Measured today: one 2880×1800 frame = **3.24 s, 62 MB RSS**, headless only.

Run them in this order; 1 and 2 can run in parallel.

---

## 1. Frame-time budget: make the CPU renderer interactive

> In `Zagkit-native/zagnative`, the renderer takes 3.24 s per 2880×1800 frame.
> Get the full workbench frame under 16 ms steady-state (repaint after one
> property change) and under 250 ms cold, in pure Zag, without changing the
> pixels: keep `artifacts/workbench-native.png` byte-identical (sha256) or
> document every intentional diff.
> Profile first and report the top costs, then attack them in order:
> - a glyph cache: rasterize each (face, size, glyph, 1/4-px subpixel phase) once
>   into a coverage atlas, then blit it. Today `text_draw2` re-flattens outlines
>   and allocates `outline_new(8192)` on every call.
> - `path_fill` cost: replace the per-subscanline edge scan with an active-edge
>   table, and stop allocating a coverage buffer per call.
> - `f64_sqrt` runs 26 Newton iterations; use a bit-trick seed plus 3 iterations,
>   or the compiler's sqrt builtin if one exists.
> - a per-frame arena allocator to replace leak-everything `_zag_malloc`.
> - damage rectangles: `app.zag` already has a dirty flag. Track rects per panel
>   and only re-rasterize what changed.
> Add `tools/bench_frame.zag` that prints cold and warm frame times, and keep all
> `tests/t_*.zag` passing.

## 2. Native window + input on macOS (no C)

> Give the `zagnative` workbench a real macOS window, driven entirely from Zag.
> Use the Objective-C runtime through `extern fn` declarations
> (`objc_getClass`, `sel_registerName`, `objc_msgSend` with typed variants) to
> create an `NSApplication`, an `NSWindow`, and an `NSView` subclass registered
> at runtime (`objc_allocateClassPair`). Present the Zag pixel buffer each frame
> through a `CGImage`/`CALayer.contents` blit.
> First check whether `znc-macos-arm64` can link frameworks and declare
> variadic/struct-returning externs. If it can't, stop and write that up as an
> upstream compiler issue with a minimal repro; do not add a C shim.
> Then route mouse down/up/move, scroll, key and resize events into
> `app.zag`'s event queue (`EV_CLICK`, `EV_KEY`, …), and redraw at display
> refresh using `CVDisplayLink` or a timer.
> Handle Retina backing scale (the frame is authored at 2×).
> Done when: `./run.sh` opens the workbench window, it resizes, and quitting
> works.
> Leave `macos/PrismStudio.m` untouched; it is the legacy AppKit mock and will
> be deleted later.

## 3. Hit-testing, interaction state and real layout

> The workbench now uses hard-coded device-pixel coordinates in `workbench.zag`.
> Introduce a retained node tree in pure Zag. Each node has an id, a rect, a
> role, state (hover/pressed/selected/focused) and a draw callback index. Build
> it each frame from the app model, lay it out with simple flex rows/columns
> (fixed and flex children, gaps, padding), and hit-test pointer events against
> it.
> Wire up these interactions:
> - selecting a part from the outliner, the viewport or the timeline lanes
>   (pick the viewport through the projected box hulls already computed there)
> - hover states on rows and buttons
> - the tool buttons and the Wire/Solid/X-ray segmented control
> - play/pause and seeking on the timeline
> - dragging the panel splitters
> - typing into the numeric fields, which updates the scene model and the
>   viewport
> Give every actionable node a stable Talkback ID string (see `GOAL.md`
> G6-AUTOMATION).
> Keep the default frame pixel-identical to the current
> `artifacts/workbench-native.png`.

## 4. Upstream Zag toolchain: unblock Zagkit `src/`

> Per `Zagkit-native/TOOLCHAIN-FINDINGS.md`, Zagkit's `src/` (display list, Flex,
> OpenType, semantics) does not compile with any available Zag. The pin
> `43870455` has no macOS arm64 build; the pinned std fails the pinned checker
> (`E0204 release requires a named owner argument in function free` from
> `std/list.zag`); and `render-headless-reference.zag` trips
> `E0204 address of local escapes through non-local aggregate store`.
> In the canonical Zag repo, add a minimal regression for each failure and fix
> the compiler/std so the issue is resolved at the source rather than worked
> around. Then re-pin `contracts/toolchain.json` to the fixed revision and get
> `tests/design_tokens_contract.zag` and `tools/render-system-font-reference.zag`
> compiling on macOS arm64.
> Report the exact fixed revision. Do not edit Zagkit sources to dodge checker
> rules.

## 5. GPU path (after 1–3 land)

> Add a Metal backend for the `zagnative` renderer, driven from Zag through the
> ObjC runtime: `MTLCreateSystemDefaultDevice`, `CAMetalLayer`, and pipeline
> state from MSL source compiled at runtime.
> Render the viewport geometry, shadows and waveguides on the GPU. Keep the CPU
> rasterizer as the reference oracle. Add a test that compares GPU output to the
> CPU frame within a small per-channel tolerance and writes a diff image.
> Record which backend is in use, and any fallback, in a capability record (see
> `README.md`, "Backend selection").
