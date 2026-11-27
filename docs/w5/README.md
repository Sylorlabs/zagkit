# W5 — GPU backends, and the material bug they exposed

The glass material now runs on the Metal GPU for every glass surface in the app,
and it is verified against the CPU material numerically rather than by eye.
Getting there turned up three bugs — one in the CPU material and two in the GPU
plumbing — that all presented as "the glass looks dark".

This pass took the rest of the per-pixel passes with it: the **backdrop blur**,
the **shadow** and the **sRGB encode** are now on the GPU too, each checked
against its CPU reference lane by lane. What is still on the CPU is text and
widget drawing, plus the transfer path that feeds and drains the GPU.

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
| Text + widget fills | **Still on the CPU** — the remaining per-pixel work |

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
| whole frame | ~1.6–2.0 s | **~0.67 s** |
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

The GPU fixtures (`tests/w4_metal.zag`, `tests/w5_ab.zag`) print `SKIP` without a
device; run `./tests/run_w4_gpu.sh` from a terminal, not through a sandbox. That
script is the gate: it builds and runs all three fixtures and fails on any
mismatch. `tests/w5_conv.zag` needs no GPU — it is the float conversion check.

## What is still on the CPU, in order of cost

1. **Text and widget fills.** Glyph blits and rounded rects, drawn per pixel on
   the CPU. This is now the largest single cost in a frame. The natural step is a
   glyph-atlas kernel (one atlas texture, one instanced draw per run of text) plus
   a rounded-rect kernel for the widget fills; both want the framebuffer to become
   a GPU-visible surface first, see (3).
2. **The transfer path.** Every panel still uploads its backdrop and downloads its
   result, because the framebuffer is an f64 array on the host. The conversions
   are exact and cheap now, but the copies remain. The real fix is to keep the
   framebuffer on the GPU and composite there.
3. **`fb_copy` (31 ms).** The frame starts from a baked background. Once the
   framebuffer lives on the GPU that becomes a GPU blit.

Also recorded: the panel dispatch is one thread per group. An 8x8 tiled dispatch
was re-tested this pass and is correct now (the earlier failure was the grid
index, not the tiling), but it measured the same speed, so the simpler form
stays.
