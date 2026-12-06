# W4 — the backend, and the two compiler gaps it closed

> Historical (2026-12-06): demo/app.zag, demo/live.zag, demo/centre.zag, ui/kit.zag and tools/build_host.sh named below were retired when the Control Centre moved to zk. Build and run it with `demo/build_zk_live.sh centre` (see docs/w6/TONIGHT.md, Build).

> **Superseded in part by [W5](../w5/README.md)**, which puts the glass material on
> the GPU and reports the Vulkan situation. This file remains the record of the
> window and selector work that made it possible.

This wave is the half under the UI. It now has a **real window**, and the last
obstacle in front of the GPU is a shader fix rather than an unknown.

![The UI in a live window](freemilk://file?path=docs/w4/live-frame.png)

That frame is `demo/app.zag` rendering `demo/centre.zag` — the same module
`demo/live.zag` presents into a window, so this is not a mock-up of the port.

## What runs

| File | What it does | State |
|---|---|---|
| `host/macos.zag` | Real AppKit window, CALayer presentation, polled pointer input | **Window verified on screen** |
| `host/trampolines.s` | The three float-shaped `objc_msgSend` aliases | Works — this is the unlock |
| `host/metal.zag` | Metal compute: device, pipelines, buffers, dispatch, readback | Device + buffers verified |
| `render/metal/glass.metal` | The glass material as MSL | Compiles to a `Pipeline`; fix landed, unverified |
| `render/gpu_glass.zag` | Host side of the GPU path (`f32` bits, params, shader load) | Builds |
| `demo/centre.zag` | The UI, host-agnostic | Shared by both entry points |
| `demo/app.zag` | Offline PNG renderer | Works |
| `demo/live.zag` | The window app: live input, live frames | **Runs, verified** |
| `tools/build_host.sh` | Assembles the trampolines and links the live app | Works |
| `tools/embed_shader.py` | Embeds the `.metal` into `shader_src.zag` | Works |

Window verification output, from the app itself rather than assumed:

```
window status=0
  isVisible=1  windowNumber=8336  layerHasImage=1
```

## Gap 1 — no float-shaped `objc_msgSend` on the dynamic link path

`objc_msgSend_f64`, `_f64x2` and `_f64x4` are audited by the compiler but have no
symbol in libobjc, so linking failed:

```
znc macos-arm64 link: unresolved or ambiguous external symbol: _objc_msgSend_f64x4
```

**Closed** with `host/trampolines.s`: on arm64 the receiver, selector and float
arguments already arrive in x0/x1 and v0..v3, so each alias is one tail branch.
Link `host/trampolines.o` and AppKit geometry becomes callable — which is the
entire reason a window is possible.

## Gap 2 — `\x00` in a string literal is not a NUL

Zag string literals do not interpret `\x00`. `"NSObject\x00"` is therefore *not*
a C string, so `objc_getClass` and `sel_registerName` intern garbage and the
process aborts:

```
-[AGXG17GDevice %Ñú]: unrecognized selector sent to instance 0x15080be00
```

**Closed** by building every name with `cstr()` into a real terminated buffer.
`objc_getClass("NSObject")` returns `8521047768` this way and 0 from the literal.

## Two API/ABI traps worth writing down

**`NSWindow` has no plain `setFrame:`.** The documented setters are
`setFrame:display:`, `setContentSize:` and `setFrameOrigin:`. Guessing produced
`-[NSWindow setFrame:]: unrecognized selector` for a selector spelled correctly in
the source — a misleading error that cost real time. Check the SDK header
(`$SDK/System/Library/Frameworks/AppKit.framework/Headers/NSWindow.h`) first.

## Gap 3 — every typed element store uses an 8-byte stride

This is the deepest defect found in this wave and the one that made the first
GPU driver produce garbage. Measured directly:

```zag
let p: *i32 = mem as *i32;
p[0] = 7;  p[1] = 9;
// bytes actually written:  mem[0] = 7,  mem[4] = 0,  mem[8] = 9
```

A *typed* element **store** lands at an 8-byte stride no matter what the element
type is, while a typed **load** uses the natural stride. So:

| Access | Stride used | Verdict |
|---|---|---|
| `*u8` | 1 | correct |
| `*f64` | 8 (== sizeof) | correct by accident |
| `*i32` | 8 | **corrupt** |
| `*f32` | 8 | **corrupt** |

Consequences: any `*i32` or `*f32` buffer silently mismatches its own readback,
and any such buffer shared with the GPU is wrong on both sides. This is why
`buffer_write_i32` and `buffer_read_i32` in `host/metal.zag` move four bytes at a
time through a `*u8`, and why `render/gpu_glass.zag` writes its 33-lane parameter
block as bytes.

Everything the toolkit stores is therefore `*u8` or `*f64` only. That constraint
is real, it is enforced by these workarounds, and it should be lifted by fixing
the backend rather than by adding more of them.

## GPU status, precisely

Metal is reachable, but **only with full GPU access**. This app's command sandbox
blocks IOKit, and under it `MTLCreateSystemDefaultDevice()` returns nil:

```
sandboxed:       MTLCreateSystemDefaultDevice() -> 0
full access:     MTLCreateSystemDefaultDevice() -> 4865462784
```

Verified under full access: device, command queue, buffer allocate/write/read.
The glass pipeline reached `newLibraryWithSource:` but the fixture passed the
shader *without* its terminating NUL, so the guard rejected it before Metal ever
saw it. That fix is in (`tests/w4_metal.zag` now passes `[0..len+1]`) and needs
one run to confirm.

To run the GPU fixtures yourself:

```sh
SDK=$(xcrun --show-sdk-path)
ZNC=$HOME/Documents/zag/zag-poc/znc-macos-arm64
FLAGS="--target macos-arm64 --dynamic -F $SDK/System/Library/Frameworks -framework Metal -framework Foundation"
$ZNC tests/w4_metal.zag $FLAGS -o /tmp/w4_metal && /tmp/w4_metal
$ZNC tests/w4_gpu.zag   $FLAGS -o /tmp/w4_gpu   && /tmp/w4_gpu
```

## The number that matters

The live app currently runs at **~2.2 s per frame** (≈0.45 fps) at 1100x720. The
breakdown is not subtle: the CPU glass material is ~1 s for the 508x348 panel,
and the rest is the full-frame copy and `sRGB` pass. Everything else in the app —
typography, widgets, springs, hit testing — is milliseconds.

That is exactly what the GPU port is for, and it is why the MSL kernel exists.
Until it is verified end to end, the live window is *correct but not fast*: fine
for proving presentation works, not fine for daily use.

## What is still missing

- GPU glass verified end to end (needs one run with GPU access).
- Frame pacing is a spin on the monotonic clock: `nanosleep` and `usleep` are not
  on this toolchain's import allowlist, so the demo burns a core at idle. A real
  app needs a display link, which is the same float-send surface presentation now
  has.
- Keyboard input: not wired (mouse only). `+[NSEvent modifierFlags]` is the next
  step and takes no arguments, so it needs no new ABI surface.
