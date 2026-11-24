# W5 — GPU backends, and the material bug they exposed

The glass material now runs on the Metal GPU for every glass surface in the app,
and it is verified against the CPU material numerically rather than by eye.
Getting there turned up three bugs — one in the CPU material and two in the GPU
plumbing — that all presented as "the glass looks dark".

What is still on the CPU: the backdrop blur, the sRGB encode, and text/widget
drawing. Those are the next targets, listed at the end.

![The UI, glass panel correct](freemilk://file?path=docs/w5/ui-frame.png)

## Status at the end of this wave

| Item | State |
|---|---|
| CPU material | Correct, and now correct at large panel sizes (fast path removed) |
| GPU material | **Correct and enabled for every panel**: matches the CPU to 2/10000 per channel |
| GPU blur kernel | Verified standalone; integrated pass writes a buffer the material reads as black, so it is off |
| GPU shadow kernel | Written, matches the CPU term for term; used for small shadows, CPU fallback for large boxes |
| `memcpy`-style buffer I/O | In: byte loops replaced by 8-byte word copies |
| f32 decode | Single `pow` instead of a 127-step loop |
| sRGB encode | 4097-entry direct table, no interpolation |
| GPU blur opt-in | `use_gpu_blur` in `render/gpu.zag` (0) |
| GPU panel policy | `panel_fx_limit`'s `gpu_area_limit` (4e6 px = GPU for any normal panel) |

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

The GPU *blur* still has the third class of bug in its integrated form and stays
off; the CPU blur runs (282 ms) and the material samples the uploaded blurred
region.

The dock tiles now go through the same GPU material path, so every glass surface
in the app is shaded by the Metal kernel. Frame cost went from ~2.3 s to ~2.0 s:
the material was only part of the frame, and the remaining time is the parts that
are still per-pixel on the CPU — the blur (282 ms), the sRGB encode (167 ms), and
the text and widget drawing.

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

Frame breakdown for one 1100x720 frame with the panel on the GPU, measured on
this machine:

| Section | Time |
|---|---|
| `fb_copy` (start from the baked background) | 32 ms |
| panel blur (CPU, separable) | 282 ms |
| GPU dispatch + readback | 157 ms → ~9 ms after the copy fix |
| composite GPU result into the framebuffer | 169 ms → ~57 ms |
| the rest of the UI (dock tiles, knobs, text, widgets) | ~470 ms |
| sRGB encode + PNG | 188 ms → ~167 ms |

One honest cost: removing the fast path made the CPU material pay full price on
every pixel, so a frame went from ~1.1 s to ~2.3 s. That is the correct trade —
the panel was rendering black — and it is exactly the work the GPU path exists to
take back.

So the material itself is off the CPU, and the frame is now bounded by things
that are *not* the material: the blur, the readback, and the many small controls
that still shade on the CPU. The next wins are obvious and listed at the bottom.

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
- `host/metal.zag` — device, pipelines, buffers, dispatch, readback.
- 8x8 threadgroups with a bounds-checked tail (a 1x1 group is a correct grid but
  wastes most of every SIMD lane).
- Output is **linear**: the kernel does not tone map. The framebuffer owns tone
  mapping, and an earlier version that tone-mapped in the kernel came out visibly
  dim because the composite linearised it again.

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

1. **Blur on the GPU or at half resolution.** 282 ms is now the single largest
   term, and it is a separable filter over a 608x448 region.
2. **Small controls off the CPU.** The dock tiles and the switch knobs shade
   per pixel on the CPU for a few hundred pixels each; batching them into one GPU
   pass removes ~470 ms of "everything else".
3. **Avoid the readback.** Let the kernel write into a texture the compositor
   samples, instead of dispatching, waiting and copying back.
4. **Vulkan**, once `@fnPtr` exists.

## Verification

| Check | Result |
|---|---|
| `tests/w3_math.zag` | PASS |
| `tests/w3_glass.zag` | PASS |
| `tests/w5_ab.zag` (CPU vs GPU material) | PASS — worst 2/10000, ratio 0.999 |
| `demo/app.zag`, `demo/live.zag` builds | clean |
| `tools/build_host.sh` | clean |
| Window on screen | `isVisible=1`, `layerHasImage=1` |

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
device; run `./tests/run_w4_gpu.sh` from a terminal, not through a sandbox.

## What is still on the CPU, in order of cost

1. **Backdrop blur, 282 ms.** The kernel exists (`render/metal/blur.metal`) and is
   verified in isolation, but the integrated two-pass version leaves the buffer
   the material samples empty. Two passes, ping-pong buffers, one thread per
   group — the plumbing is there and the write is not landing.
2. **sRGB encode, 167 ms.** A per-pixel tone map plus a table lookup. This wants a
   compute kernel that reads the linear framebuffer and writes RGBA8; it would
   also remove the CPU readback that currently precedes it.
3. **Text and widget fills.** Glyph blits and rounded rects on the CPU. Correct
   and fast enough for now; a glyph-atlas kernel is the natural next step but it
   is a bigger job than the two above.
