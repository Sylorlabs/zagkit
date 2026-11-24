# W3 — the liquid-glass renderer (Zagkit, pure Zag)

This is the renderer behind the "true liquid glass" direction. It is a
physically motivated material evaluated per pixel, not a blur filter with a
white border.

## What is here

| File | What it does |
|---|---|
| `core/math.zag` | Numeric kernel: sqrt, exp, log, pow, sin/cos, smoothstep/smootherstep, value noise, Fresnel. Zag has no float intrinsics, so this is the whole libm. |
| `render/hdr.zag` | Linear-light f64 framebuffer in one arena, backdrop snapshot + separable blur, Khronos PBR-Neutral tone map, sRGB out. |
| `render/png.zag` | Dependency-free PNG writer (stored deflate, CRC-32, Adler-32). |
| `render/sdf.zag` | Superellipse (squircle) field, exact rounded-box field, C2 bevel height profile. |
| `render/draw.zag` | Anti-aliased fills, glows, capsules, gradients. |
| `render/glass.zag` | The material: refraction, dispersion, Beer-Lambert absorption, Fresnel, environment reflection, bevel lighting, face sheen, rim light, shadow. |
| `demo/liquid.zag` | Renders `hero` and `compare` (glass vs the CSS recipe). |
| `tests/w3_math.zag` | Fixture: numeric kernel (sqrt, exp/log, pow, trig, noise, Fresnel). |
| `tests/w3_glass.zag` | Fixture: physical invariants of the material. |

## Why it is not "fake glass"

Every term below is one a blur-and-border implementation does not have, and the
glass fixture checks each of them:

1. Refraction bends the backdrop through a C2 bevel, so straight lines curve.
2. Dispersion splits red and blue displacement at the bevel.
3. Fresnel reflection, concentrated at grazing angles, with an analytic dark-room
   environment in linear HDR.
4. Beer-Lambert absorption: thicker glass is darker, and tinted.
5. Coverage is analytic and anti-aliased; the shadow reaches exactly zero.

## Run it

    znc demo/liquid.zag --no-zagd --no-analyze -o /tmp/liquid
    /tmp/liquid hero    /tmp/hero.png
    /tmp/liquid compare /tmp/compare.png
    znc tests/w3_glass.zag --no-zagd --no-analyze -o /tmp/w3_glass && /tmp/w3_glass
    ./tests/run_w3_glass.sh          # the whole gate: both fixtures + both shots

![hero](hero.jpg)

![compare](compare.jpg)

## Honest limits

- CPU only, single-threaded. A 1440x900 hero frame takes roughly 8-12 s here.
  That is a physically based material per pixel, not a GPU filter. The GPU path
  (Metal, `render/metal.zag`) is the W2 item 10 work and is not started.
- No text. The content in the demo is bars and shapes; a glyph atlas is W2 item 7.
- No layout engine integration yet. Panels are placed by coordinates.
- The superellipse distance is a first-order field: exact on the outline, not
  far from it. Shadows and hit tests use the exact rounded-box field for that reason.
- The compiler defect found along the way (see below) forced f64 storage
  everywhere; it is worth a bug report upstream.

## Compiler notes found during this work (edition 2027, zag-poc)

- `*f32` element access is mis-scaled: `p[i] = 5.0` on a `*f32` writes a full
  f64 at byte offset `i*8`, so it silently corrupts whatever follows and then the
  allocator reports "corrupt allocator free list". Every buffer here is `*f64`:

      struct/alloc a 64-byte `*u8`, view it as `*f32`, write `f[4]`
      -> the 5.0 lands at byte 32 (not 16)

- `exp2_d`'s exponent must be clamped *before* the `i32` cast; a degenerate
  distance can hand it -1e9 and the cast wraps.
- Extreme float literals are rejected (`1.797e308`, `1e30`), so an "infinity"
  constant has to be built by multiplication.
- A user function call may not appear as an argument to another user call
  (E0204). Fixtures use one call per statement.
- A `@resource` field declared `@owned` must be assigned in the constructor.
- `_zag_write_file` needs an explicit `@borrows` re-declaration in edition 2027.
