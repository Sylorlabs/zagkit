# W5 — GPU backends, and the material bug they exposed

> Historical (2026-12-06): demo/app.zag, demo/live.zag, demo/centre.zag, ui/kit.zag and tools/build_host.sh named below were retired when the Control Centre moved to zk. Build and run it with `demo/build_zk_live.sh centre` (see docs/w6/TONIGHT.md, Build).

The glass material now runs on the Metal GPU for every glass surface in the app,
and it is verified against the CPU material numerically rather than by eye.
Getting there turned up three bugs — one in the CPU material and two in the GPU
plumbing — that all presented as "the glass looks dark".

This pass took the rest of the per-pixel passes with it: the **backdrop blur**,
the **shadow** and the **sRGB encode** first, and then the **whole frame** — text
and every widget fill — by turning the framebuffer into a GPU-resident surface
that the drawing API records into. Each step is checked against its CPU
reference, and the frame as a whole is checked pixel for pixel.

That work also turned up five more defects, four of them silent: two GPU passes
that had never actually run (the shadow was dispatched with its parameter buffer
unbound, and the encode was allocated too small for any real frame), a GPU blur
that was configured on but never invoked, and two float conversions that cost
more than the GPU saved. They are listed under "This pass" below.

![The UI, glass panel correct](freemilk://file?path=docs/w5/ui-frame.png)

## Status at the end of this wave

| Item | State |
|---|---|
| CPU material | Correct at every panel size (the fast path that skipped lens terms is gone); the reference for all GPU checks |
| GPU material | **Correct and on for every glass surface**: matches the CPU to 2/10000 per channel |
| GPU backdrop blur | **On.** Matches `hdr.fb_blur` to 0/10000 per channel over the whole region |
| GPU shadow | **On.** Matches `glass.shadow` to 0/10000; previously never ran at all |
| GPU frame encode | **On.** Byte-identical to `hdr.fb_to_rgb8_lut` to within 1 code |
| `memcpy`-style buffer I/O | In: byte loops replaced by 8-byte word copies |
| f32 decode / f64->f32 encode | Exact bit conversions, no `pow`, no normalising loop |
| GPU blur opt-in | `gpu_blur_enabled()` in `render/gpu.zag` (1); the CPU blur is the fallback |
| GPU panel policy | `panel_fx_limit`'s `gpu_area_limit` (4e6 px = GPU for any normal panel) |
| Text + widget fills | **On the GPU**: recorded as commands, drawn by a fill kernel and a glyph kernel |
| Whole-frame compositing | **On the GPU**: the framebuffer never leaves the device |
| Frame execution | One dispatch session: the whole frame encodes into one command buffer, one wait |
| PNG encoding | **On the GPU, in one session**: stream, block headers, Adler-32 and CRC-32 in kernels, both checksums folded and written by the GPU; no readback |
| Baked background | **On the GPU**: the wallpaper and window chrome are recorded and resolved once at startup |
| Window present | The encode writes the RGBA the layer takes, so presenting is a copy, not a per-pixel expansion |

## What was actually wrong with the GPU material

Three separate bugs, each of which produced a *dark panel with a correct rim*:

1. **The upload wrote a buffer the kernel never read.** `panel_fx` uploaded the
   backdrop into `raw` and then bound `bg` to the kernel — a buffer nothing ever
   filled, so every pixel sampled zeros. This was the real cause: the panel was
   dark because its backdrop was black.
2. **Mixed int/float parameter fields.** The parameter block had `int` fields
   first and `float` after; the kernel read `ox`/`ow` as 0 while `oy`/`oh` were
   correct. The block is now uniformly `float` and the kernel converts.
3. **The 8×8 threadgroup dispatch never delivered `gid.x`.** `gid.y` advanced and
   `gid.x` stayed 0, so the panel rendered column 0 into every column. Both the
   material and the blur now dispatch one thread per group.

With those fixed, `tests/w5_ab.zag` reports the CPU and GPU materials agreeing to
`worst = 2/10000` per channel (mean luminance ratio 0.999), and the GPU material
is what the app uses.

At that point the GPU *blur* was still believed broken — verified in isolation
but "not filling the buffer" in the integrated path — so it stayed off and the
CPU blur ran (282 ms). The next section is why that diagnosis was wrong.

The dock tiles go through the same GPU material path, so every glass surface in
the app is shaded by the Metal kernel.

## This pass: five more defects, four of them silent

Each of these had the same shape — a GPU path that reported success while doing
nothing, or the CPU doing work it had handed off.

1. **The tree did not build.** `encode_frame` read `g.bg_cap`, a field that does
   not exist, so `demo/app.zag`, `demo/live.zag` and `tests/w5_ab.zag` all failed
   to link. Fixed by sizing the encode staging from the frame itself.
2. **The GPU blur was configured on and never called.** `use_gpu_blur` was 1 but
   `blur_on_gpu` was 0 and the CPU blur was skipped whenever the radius was above
   0.01, so the GPU material sampled the *unblurred* snapshot — and when the GPU
   pass did fail, nothing filled the buffer at all. The upload also always read
   the raw snapshot, even on the CPU-blur path. The blur now runs on the GPU and
   falls back to the CPU blur (with a re-upload) if a dispatch fails.
3. **The shadow never ran.** Its parameters are `buffer(1)`, but only `buffer(0)`
   was bound, and its box — a panel plus its falloff reach — is always larger than
   the panel, so `out_px` rejected it every time and it silently took the CPU
   path. It now has its own capacity (`shad_px`) and binds both buffers.
4. **The encode never ran on a real frame.** Its buffers were sized from
   `OUT_PX` (560x400), so a 1100x720 frame always returned "not available"; the
   kernel also wrote RGBA8 that the host then unpacked pixel by pixel. The
   staging is now frame-sized, the kernel writes RGB8, and the download is one
   copy.
5. **The float conversions cost more than the GPU saved.** `from_f32_bits` spent
   150 ms of a 247 ms panel on `pow` calls, and `f32_bits` normalised with a loop.
   Both are now exact bit conversions (`tests/w5_conv.zag` pins them:
   520,192 round trips, 1,000,000 sweep values, 0 mismatches).

One more, found by the gate rather than by the app: `tests/w4_metal.zag` had been
failing with `worst |gpu-cpu| = 215` on any machine with a GPU. Its kernel indexed
a 2D grid with a scalar `threadgroup_position_in_grid`, which drops the row, so
every row read row 0. It passes now, so the gate is real.

## The whole frame on the GPU

The last CPU per-pixel work was text and widget fills, and the fix for both was
the same shape as the material's: stop rasterizing on the host and start
*recording*.

- `render/hdr.zag`'s framebuffer can now be a **recording target**. Turning it on
  makes `render/draw.zag`'s primitives, `render/text.zag`'s `draw`, the widget
  layer, the wallpaper patterns and `gp.panel` each append one command to a list
  the framebuffer owns (`render/cmds.zag`) instead of looping over pixels.
- `render/gpu.zag`'s **executor** walks that list and dispatches kernels into a
  linear f32 framebuffer that lives in a Metal buffer. The material composites
  into it with `compose`, the shadow with `alpha_blend`, fills with `fill`, text
  with `glyph`, and the encode reads it directly — no upload, no readback.
- `render/metal/compose.metal` is those seven kernels, compiled once as a single
  library and asked for each function (`mtl.lib_new_h` / `mtl.pipe_from_obj`).

The point of recording rather than reimplementing is that **the CPU path is the
same code**. A scene function calls `draw.fill_box` / `text.draw` / `gp.panel`
and does not know which executor will run; switching recording off rasterizes it
on the CPU exactly as before. That is also how the port is verified:
`tests/w5_frame.zag` draws the same scene both ways and compares every pixel
(worst 6/10000, zero pixels over tolerance), and the counters prove the GPU did
the work rather than falling back.

Two defects the port exposed, both the "silent" kind:

1. **The recorders and the kernel disagreed about lanes.** Each recorder wrote
   its colour and alpha into convenient slots, and the executor re-derived them
   per kind — so most fills read alpha 0 and drew nothing. Every kind now writes
   **one** layout, and that layout *is* the kernel's struct, so a command is
   passed straight through with no re-packing.
2. **The fill kinds were numbered independently of the kernel's branches**, so
   `vgrad` dispatched the capsule branch and vice versa. The record kinds are now
   the kernel's `kind` values verbatim.

Widgets that paint glass directly (`glass.paint` for the segment thumb, the
slider knob, the switch knob) go through `ui/kit.zag`'s `paint_glass`, which
records a glass command when recording and calls the material when not.

## What runs, and what it cost

`render/gpu.zag` is the backend layer. `gp.panel(gpu, fb, glass)` renders one
panel: on the GPU when a device is available, otherwise through the CPU material,
with identical parameters and the same picture.

The app reports which one it got, on startup:

```
backend=metal vulkan: loader, 20/20 symbols, invocation blocked (no @fnPtr)
backend=cpu   vulkan: loader, 20/20 symbols, invocation blocked (no @fnPtr)
```

(The second line is what you see when the process runs inside a sandbox that
blocks IOKit — Metal then reports no device and the layer falls back.)

Frame cost for one 1100x720 frame, measured on this machine with
`demo/app.zag still … 0 6 1` (6 frames, cold start included):

| Stage | Before this pass | Now |
|---|---|---|
| offline render, 1100x720 (writes a PNG each frame) | ~1.6–2.0 s | **~15 ms/frame**, 0.91 s for 60 |
| live window | ~0.39 s/frame | **~30 ms/frame of work** (33 fps, 16 ms of it deliberate pacing) |
| of the offline frame | — | 5.3 ms recording, 4.5 ms resolve, 5.4 ms PNG (write included) |
| backdrop blur (CPU, separable) | 282 ms | on the GPU |
| sRGB encode | 167 ms | on the GPU |
| shadow | CPU | on the GPU |

Inside one 508x348 glass panel, before and after this pass:

| Part | Before | Now |
|---|---|---|
| snapshot | 10 ms | 10 ms |
| upload + GPU blur (6 dispatches) | 84 ms | ~50 ms |
| material dispatch | ~0 ms | ~0 ms |
| readback | 3 ms | 3 ms |
| composite into the framebuffer | 150 ms | ~38 ms |
| **panel total** | **247 ms** | **~129 ms** |

The CPU material on the same panel is 1358 ms, so the GPU path is ~10x.

What is left is the transfer path (the f64 framebuffer has to be converted up and
the result back down) and text/widget drawing. Those are the next targets, at the
bottom of this file.

## The bug that made the panel dark

The CPU material had a "flat-face fast path": past a depth threshold it skipped
the lens terms on the theory that they were all below 1e-4 there. They were not.
A large panel came out **black with concentric rings** at the threshold, and the
W3 fixture could not catch it because it compares the CPU material against
itself — both sides took the same broken branch.

It is gone. `render/glass.zag` now runs the full path everywhere, and the panel
transmits the media block behind it the way it should (see the image above).
That is the visible improvement in this wave; the speed it was protecting is the
GPU path's job.

## Metal

- `render/metal/glass.metal` — the full material as MSL, one term per line of
  `render/glass.zag`.
- `render/metal/blur.metal` — the separable box blur, an exact match for
  `hdr.fb_blur` including its edge clamping.
- `render/metal/shadow.metal` — the soft analytic drop shadow.
- `render/metal/encode.metal` — tone map plus sRGB encode, RGB8 out.
- `host/metal.zag` — device, pipelines, buffers, dispatch, readback.
- **One thread per group.** An 8x8 tiled dispatch was blamed for the earlier
  all-columns-alike panel and re-tested this pass: it is correct (the defect was
  the grid index), but it measured the same speed, so the simpler form stays.
- Output of the material is **linear**: the kernel does not tone map. The
  framebuffer owns tone mapping, and an earlier version that tone-mapped in the
  kernel came out visibly dim because the composite linearised it again.
- Every kernel's parameter block is bound explicitly. The shadow's was not, for a
  while, and read whatever was in buffer 1.

## Vulkan

What is done and verified:

- `render/vulkan/glass.comp` — the same material in GLSL compute.
- It compiles: `glslc -O -fshader-stage=compute` produces a 17.7 KB SPIR-V module
  (verified).
- That module is embedded by `render/vulkan/glass_spv.zag`.
- `host/vulkan.zag` loads `libvulkan` (dlopen), resolves **20/20** compute entry
  points by name, and reports exactly that.

What is blocked, for two independent reasons:

1. **`@fnPtr` is not implemented.**

   ```
   arm64: unsupported builtin: @fnPtr
   ```

   A function pointer obtained from `dlsym` is the only way to reach a
   runtime-loaded API, and the backend cannot call one.

2. **`vk*` is not on the import allowlist.**

   ```
   znc macos-arm64: unsupported external symbol or ABI: vkCreateInstance
   ```

   So declaring the entry points and linking libvulkan directly is rejected too.

As a result `probe()` can find the loader and every symbol, and nothing can be
*called* through it. The remaining work is not design: once either gap closes,
`host/vulkan.zag`'s header comment carries the struct offsets, `sType` values and
call order needed to finish the compute path.

macOS also needs an ICD — MoltenVK — for Vulkan to have any device at all. It is
not installed here (`brew install molten-vk`), which is why even a working call
path would report zero devices on this machine today.

## Layout is shared

Both kernels read the same 35-lane parameter block, written by
`render/gpu_glass.zag` as little-endian bytes (typed element stores are broken on
this backend — `docs/w4/README.md`). One writer, two consumers, so the Metal and
Vulkan paths cannot drift apart over field order.

## Next, in order of value

1. **Keep the framebuffer on the GPU.** Every panel still uploads its backdrop and
   downloads its result because the framebuffer is an f64 array on the host. That
   transfer is now the largest part of a panel's 129 ms, and it is also what
   blocks (2) and (3).
2. **Text and widget fills off the CPU.** Glyph blits and rounded rects are the
   biggest remaining per-pixel CPU cost. A glyph-atlas kernel plus a rounded-rect
   kernel is the natural shape; both want a GPU-resident framebuffer first.
3. **`fb_copy` as a GPU blit** (31 ms), for the same reason.
4. **Vulkan**, once `@fnPtr` exists.

## Verification

| Check | Result |
|---|---|
| `tests/run_w3_glass.sh` | PASS |
| `tests/w4_metal.zag` (driver) | PASS — worst 0 after the grid-index fix |
| `tests/w5_ab.zag` material | PASS — worst 2/10000, mean ratio 1.000 |
| `tests/w5_ab.zag` blur | PASS — GPU vs `hdr.fb_blur`, worst 0/10000, and the panel's blur is proven to have run on the GPU |
| `tests/w5_ab.zag` shadow | PASS — GPU vs `glass.shadow`, worst 0/10000 |
| `tests/w5_ab.zag` encode | PASS — GPU vs `hdr.fb_to_rgb8_lut`, worst 1 code |
| `tests/w5_conv.zag` | PASS — 1,000,000 sweep values and 520,192 round trips, 0 mismatches |
| `tests/w5_bake.zag` (baked background, GPU vs CPU) | PASS — worst 1/10000 over 792,000 pixels, 31 commands, baked on the GPU |
| `tests/w5_png.zag` (GPU vs CPU PNG) | PASS — three images byte-identical |
| `tests/w5_frame.zag` (whole frame, GPU vs CPU) | PASS — worst 6/10000, zero pixels over tolerance, every primitive kind drawn on the GPU |
| `demo/app.zag`, `demo/live.zag` builds | clean |
| `tools/build_host.sh` | clean |
| Window on screen | `presented=1`, 8 frames |
| `kit/tests/run.sh` | PASS |

`tests/w4_gpu.zag` was removed: it predated the parameter-block and dispatch
rewrites and segfaulted on stale assumptions. `tests/w5_ab.zag` supersedes it —
it tests the same thing (does the GPU material match the CPU) with a numeric
pass/fail instead of a picture.

## Running it

```sh
./tools/build_gpu.sh          # embed MSL, compile GLSL -> SPIR-V, embed that
./tools/build_host.sh --run   # build and start the window app
```

The GPU fixtures (`tests/w4_metal.zag`, `tests/w5_ab.zag`, `tests/w5_frame.zag`,
`tests/w5_bake.zag`, `tests/w5_png.zag`) print `SKIP` without a device; run `./tests/run_w4_gpu.sh` from a terminal, not through a sandbox. That
script is the gate: it builds and runs every fixture and fails on any
mismatch. `tests/w5_conv.zag` needs no GPU — it is the float conversion check.

## PNG encoding on the GPU

`render/png.zag` writes dependency-free PNGs: 8-bit RGB, filter 0, and a zlib
stream of DEFLATE *stored* blocks. Correct and byte-exact, but it cost ~330 ms for
one 1100x720 frame — most of what a file-writing run spends — because the CRC-32
is bit-wise over 2.4 M bytes and the Adler-32 walks them again, both one byte at a
time.

`render/png_gpu.zag` keeps the layout and moves the per-byte work to
`render/metal/png.metal`, in **one dispatch session** with no readback:

- `png_pack` scatters the framebuffer's RGB into the stored-block stream,
  mapping each raw byte to its file offset (two header bytes, five per block).
- `png_blocks` writes the zlib header and each block's LEN/NLEN header.
- `png_adler` computes Adler-32 as two moments per block (sum(b) and sum(i·b)),
  and `png_adlerfold` folds them and writes the four bytes into the stream. The
  CRC covers those bytes, so this runs first.
- `png_crcblock` gives one thread per 8 KiB block the register after its own
  bytes, and `png_crcfold` combines them and writes the four bytes that seal the
  chunk.

The fold is where the thinking is. The reflected CRC register is *linear over
GF(2)*: running a string from a starting register `r` gives `M_|S|(r) ^ R(S)`,
where `R(S)` starts from zero and `M_n` advances over `n` zero bytes. So each
block only has to compute `R` for its own bytes, and the fold advances the
accumulator by one block length — the operator every block shares. `M_n` is
"multiply by `x^n` modulo the polynomial", so it lives in a single 32-bit field
element, not a 32x32 matrix. The matrix form (zlib's `crc32_combine` shape) was
the first attempt and cost 10 ms of a 20 ms encode; the field form costs 0.5 ms
and is the same operator. `tests/w5_png.zag` is what says so: it compares the
whole file byte for byte against `render/png.zag`'s independent bitwise CRC, and
its 200x120 image spans nine blocks with a short last one, so both branches of
the fold are exercised.

The host writes the 57 bytes of chunk framing and calls `write(2)`. `tests/w5_png.zag`
encodes three images both ways and compares the files byte for byte — one
single-block image, one spanning several blocks, and one whose rows sit near a
block boundary.

A whole frame written this way is **byte-identical** to the same frame written by
the CPU encoder.

## This pass: the last four things that were not per-pixel but still on the host

The frame budget said the renderer was done and a *file-writing* run was not: 195
ms per frame against 31 ms of rendering, thirteen times the render. Nearly all of
the difference was the PNG encoder, which was on the GPU and still slower than the
CPU writer it replaced: 193 ms of that 195 was one kernel.

1. **The CRC-32 was one thread, bit by bit**, over the whole 2.4 MB IDAT chunk:
   187 ms of a 193 ms encode. It is now one thread per block with a table, and a
   fold that combines the partials — see the PNG section below. 187 ms -> ~0.5 ms.
2. **Five dispatches, five round trips.** Each pass committed and waited, and the
   two checksums were folded back on the host in between. The encode is one
   dispatch session now, the folds are kernels that write their four bytes into
   the stream, and the host writes only the 57 bytes of chunk framing. Nothing is
   read back. 11 ms -> ~5 ms of which ~2 ms is the file write itself.
3. **The baked background was still rasterized on the host.** The wallpaper's
   rings, bands and grain and the whole window chrome are recorded now and
   resolved by the frame executor into the image every frame starts from
   (`gp.fbg_bake`). `tests/w5_bake.zag` compares the result against the CPU bake:
   worst 1/10000 over all 792,000 pixels, and the app's own frame differs by at
   most one 8-bit code from the frame the CPU bake produced.
4. **The window expanded RGB to RGBA on the host**, 792,000 iterations a frame,
   before handing the bitmap to CoreAnimation. The frame encode writes RGBA8
   straight into the target layout instead (`encode_fbg_rgba`), so presenting is a
   copy: `present` 18.5 ms -> 3.1 ms per frame, and the live window 22 -> 33 fps.

Four defects the pass turned up, all of the same shape as the earlier ones — a
path that reported success and did nothing:

- **A single dispatch binds its parameter block at offset 0**, and the arena
  offset only means anything inside a session. `fbg_clear` and the bake's copy
  wrote their parameters into a slot and bound the buffer at zero, so both kernels
  read a geometry of 0x0, returned on the first pixel, and left the buffer as it
  was. `bg_g` was therefore never written, and the frame that copied it out came
  back black.
- **The card's shadow box is larger than the frame it sits in.** Its alpha buffer
  was sized for the panel plus falloff, which the window's own shadow exceeds, so
  `out_px`-style capacity checks rejected it and the whole bake fell back. The box
  is clamped to the frame now — pixels outside it were discarded by the blend
  anyway — so one frame's worth is its true upper bound.
- **The CRC fold's matrix form cost 10 ms on one GPU lane.** 32-element arrays in
  thread-local memory, squared once per bit of the block length. The same operator
  in the field form (`x^n mod 0x04C11DB7` in one 32-bit register) is 10 ms -> 0.5.
- **The Adler-32 walk divided per byte** to map a raw offset to its file offset.
  Advancing the block shift instead of recomputing it took that kernel from 3 ms
  to nothing measurable.

## The visual pass: why it looked like 1990s software

The renderer was correct and the design was not. The first frame anyone saw had
five specific things wrong with it, and each was in the drawing code rather than
the material:

1. **The wallpaper was a motif**: rainbow concentric rings, three saturated
   discs and diagonal stripes. It also gave the glass almost nothing to refract,
   because the window card covers it. It is now a deep graphite field with three
   very soft low-chroma aurora lights — enough structure for a lens to bend, no
   pattern to compete with the content.
2. **The glass was a bubble.** Two separate causes: the corner exponent was low
   enough that a 508x348 panel came out as an *ellipse* whose bevel band swept
   across the middle like a comet trail, and the bevel itself was 18 px of lit
   lens. A superellipse only reads as a rounded rectangle past n ≈ 12 at this
   size, so the exponent is 20 now and the lens band is 3 px.
3. **The highlight was a bezel.** `rim`, `sheen`, `spec` and `refl` were tuned
   on a 220x130 test panel, where a 5 px band is a line; on the real panel the
   same band is a silver frame. Measured at the panel's edge: the band was
   `#31343a` against a `#020714` field. Every one of those terms is down, and
   the edge is now a hairline.
4. **The chrome was skeuomorphic.** Slider knob, switch knob and the segmented
   selection pill were all glass; at 16-23 px a glass knob is a bubble with a
   highlight in it. They are flat white (knobs) and flat translucent (pill),
   which is also what a real switch is — opaque plastic.
5. **The text collided.** The title sat on the subtitle's baseline, and the row
   labels were flat grey slabs with colon-like marks. The header is one title,
   one subtitle and a hairline; rows are a hairline divider, a dot and a hover
   wash, with a chevron on hover only.

Two of these were caught by measurement rather than by eye: the `#31343a` band
above, and the bake fixture, which failed with `worst 277` over 90,220 pixels
because the recording path had stopped drawing the diagonal bands while the CPU
reference still did. Both paths now draw the same backdrop, which is the rule
that fixture exists to enforce.

The corner exponent was the one value that could not be tuned by eye. A 508x348
panel needs n ≳ 12 to read as a rounded rectangle rather than an ellipse, but the
material's distance is `(F-1)/|grad F|`, which *underestimates* the distance
outside a boxy superellipse: at n = 6 a pixel 4px outside the outline reports 0.13
of coverage instead of 0, so the anti-aliased edge bleeds. `tests/w3_glass.zag`
pins exactly that, and it failed when this pass tried `expn 20` and again at `6`.
That is what the next section is about.

## The second visual pass: corners, and what a lens needs to show

The restyle above fixed the motif, the bezel and the skeuomorphism, and the
window still did not look like a modern app, for two reasons.

**A superellipse's corner is relative to its own size.** `expn 4.5` on a 508x348
panel gives a corner that curves over ~90 px: it is a squircle in the sense a
blob is a squircle. At 72 px (a dock tile) the same exponent is invisible, and at
980x566 (the window) it is a stadium. No exponent fixes all three, because what a
design actually specifies is an *absolute* radius — 22 px on the panel, 18 on the
tiles and the window.

So `render/glass.zag` gained a `radius` field: when it is set the material's
outline is `sdf.round_box`, an exact rounded rectangle with an exact unit
gradient, and when it is 0 the superellipse stays for lenses that have nothing but
glass to be. `render/metal/glass.metal` carries the same function, the parameter
block grew a lane (35 -> 36) and `render/cmds.zag` carries it through the
recording path, so all three consumers agree. The shadow follows it too:
`glass.shadow_radius` replaces `min(hw,hh) * 0.62` — the superellipse's effective
corner, which is 175 px on a 980x566 window and is why the window's own shadow
was an oval behind a rectangle.

**The lens had nothing to bend.** Refraction displacement goes as
`thickness² / bevel`, so the 3 px bevel the previous pass tuned brought the band
down to a hairline and the panel became a grey sheet with a lit border — correct,
and invisible. The bevel is 12 px against a 13 px slab now: about 10 px of
displacement over a 12 px band, which bends the window's dividers, the progress
bar and the list text where they cross the panel's edge, and reads as glass at a
glance. The other half of it was composition — the panel now crosses the
now-playing card's progress bar and its time labels instead of hovering over an
empty patch of window — because a lens with no content crossing it has nothing to
show.

The band came back as a bezel at first with the wider bevel, so the surface
parameters were cut again for this material specifically: `sheen 0.003`,
`rim 0.10`. On a UI surface the broad face gloss reads as a grey wash and a
bright rim reads as a frame; the lens terms carry the material instead.

Everything else in this pass is composition and detail, all of it in
`demo/centre.zag` and `ui/kit.zag`:

- the panel is anchored to the window's right edge (a floating surface that stops
  24 px short of what it is anchored to reads as a mistake), and its own corner
  radius matches the window's;
- the dock is five flat plates with geometric marks instead of five glass
  bubbles, with a hover lift — true glass at 72 px has nowhere to show a lens;
- switches are the accent when on (the old on-colour was a teal from no palette
  in the app) and the segmented selection is a 7% white pill, not a grey slab;
- the now-playing card has cover art, which is the only saturated thing in the
  window and gives the glass something coloured to bend;
- the window has a footer line and breathing room in its header.

The glass parameters the app draws with are now: `radius 22`, `expn 4.5`,
`bevel 12`, `thickness 13`, `blur 11`, `refl 0.09`, `spec 0.07`, `rim 0.10`,
`sheen 0.003`, `inner_ao 0.016`, `edge_dark 0.010`, `fill 0.04`, `gain 1.10`.

## The window crash, found by running it

Launching the window and leaving it up for half a minute killed it:
`zag runtime: corrupt allocator free list`. It was not the frame path. The window
host registers Objective-C selectors into a 16 KB arena, and `sel_at` *appended*
to it on every call — and `present` called it once a frame. At 33 fps the arena
was 15 bytes fuller each frame, and the process died around frame 1,100 as it
wrote past the end. Every selector now has a fixed slot, and 1,800 frames (the
point it used to die, passed) complete at 39 fps.

## What is still on the CPU

Measured on this machine: a frame that writes a PNG is **~15 ms** (5.3 recording,
4.5 resolving on the GPU, 5.4 encoding and writing the file), from 195 ms before
this pass. A live window frame is ~14 ms of work plus the deliberate 16 ms of
pacing, from 29 ms. Nothing per-pixel runs on the host in either.

1. **Nothing per-pixel, anywhere.** The material, the blur, the shadow, every
   fill and glyph, the encode, the PNG stream and checksums, the background bake,
   and the RGBA the window presents are all produced by kernels. The host no
   longer loops over pixels in either the offline renderer or the window.
2. **Recording** (5.3 ms of a frame). Layout, hit-testing, spring animation and
   appending one command per primitive — O(primitives), plus one glyph-list entry
   per glyph. This is what a retained-mode UI *is*; it is not per-pixel work.
3. **Dispatch encoding and the readback** (4.5 ms). ~100 dispatches encoded into
   one command buffer, then one 2.4 MB copy of the encoded frame out of GPU
   memory, which is what the presenter and the PNG writer consume. The GPU itself
   finishes the frame in ~6 ms.
4. **Presenting** (3.1 ms of a live frame): a 3.2 MB copy into the bitmap context
   and `CGBitmapContextCreateImage`, whose copy is CoreGraphics' own.
5. **The file write** (~2 ms of the offline frame).

Also recorded: the panel dispatch is one thread per group. An 8x8 tiled dispatch
was re-tested and is correct now (the earlier failure was the grid index, not
the tiling), but it measured the same speed, so the simpler form stays.

### The dispatch session, and the bug it found

The first version of this path dispatched each command on its own: create a
command buffer, encode one kernel, commit, wait. A couple of hundred of those a
frame is mostly overhead. `mtl.session_begin` / `session_dispatch_off` /
`session_end` (`host/metal.zag`) now encode the whole frame into one command
buffer with a single commit and wait, and resolve the Objective-C selectors once
per session instead of six times per dispatch.

That change immediately failed the frame fixture, and the failure was worth
having: **every dispatch had been sharing one parameter buffer.** It only worked
before because each dispatch waited for the GPU before the next write. With one
command buffer, nothing runs until the end, so every dispatch read the last
parameter block written. The frame path now writes each dispatch's parameters into
its own slot of a parameter arena and binds it with a buffer offset — and the
slot is 256 bytes, because the material's block (35 f32 lanes) does not fit in a
128-byte slot and bled into the next one.

## Verification

| Check | Result |
|---|---|
| `tests/run_w3_glass.sh` | PASS |
| `tests/w4_metal.zag` (driver) | PASS — worst 0 after the grid-index fix |
| `tests/w5_ab.zag` material | PASS — worst 2/10000, mean ratio 1.000 |
| `tests/w5_ab.zag` blur | PASS — GPU vs `hdr.fb_blur`, worst 0/10000, and the panel's blur is proven to have run on the GPU |
| `tests/w5_ab.zag` shadow | PASS — GPU vs `glass.shadow`, worst 0/10000 |
| `tests/w5_ab.zag` encode | PASS — GPU vs `hdr.fb_to_rgb8_lut`, worst 1 code |
| `tests/w5_conv.zag` | PASS — 1,000,000 sweep values and 520,192 round trips, 0 mismatches |
| `tests/w5_bake.zag` (baked background, GPU vs CPU) | PASS — worst 1/10000 over 792,000 pixels, 31 commands, baked on the GPU |
| `tests/w5_png.zag` (GPU vs CPU PNG) | PASS — three images byte-identical |
| `tests/w5_frame.zag` (whole frame, GPU vs CPU) | PASS — worst 6/10000, zero pixels over tolerance, every primitive kind drawn on the GPU |
| `demo/app.zag`, `demo/live.zag` builds | clean |
| `tools/build_host.sh` | clean |
| Window on screen | `presented=1`, 8 frames |
| `kit/tests/run.sh` | PASS |

`tests/w4_gpu.zag` was removed: it predated the parameter-block and dispatch
rewrites and segfaulted on stale assumptions. `tests/w5_ab.zag` supersedes it —
it tests the same thing (does the GPU material match the CPU) with a numeric
pass/fail instead of a picture.

## Running it

```sh
./tools/build_gpu.sh          # embed MSL, compile GLSL -> SPIR-V, embed that
./tools/build_host.sh --run   # build and start the window app
```

The GPU fixtures (`tests/w4_metal.zag`, `tests/w5_ab.zag`, `tests/w5_frame.zag`,
`tests/w5_bake.zag`, `tests/w5_png.zag`) print `SKIP` without a device; run `./tests/run_w4_gpu.sh` from a terminal, not through a sandbox. That
script is the gate: it builds and runs every fixture and fails on any
mismatch. `tests/w5_conv.zag` needs no GPU — it is the float conversion check.


