// render/metal/compose.metal — everything a frame needs once the framebuffer
// lives on the GPU.
//
// Until now the framebuffer was an f64 array on the host: every panel uploaded
// its backdrop, downloaded its result, and the CPU composited it pixel by pixel;
// text and widget fills were CPU loops; and the encode pass uploaded the whole
// frame again. This file is the other half of moving that across. The host only
// records *what* to draw (a command per primitive), and these kernels draw it
// into a linear f32 framebuffer that never leaves the GPU.
//
// The CPU keeps a complete path — the same primitives rasterize themselves when
// no GPU framebuffer is attached — so the two can be compared pixel for pixel,
// which is how this port was validated (`tests/w5_frame.zag`).
//
// PARAMETER BLOCKS ARE ALL FLOAT. The int/float mix in the material's block was
// a real bug once (fields read as zero); these follow the same discipline, with
// geometry passed as floats and converted here.

#include <metal_stdlib>
using namespace metal;

// ── shared helpers ─────────────────────────────────────────────────────────
//
// These are the MSL equivalents of core/math.zag's helpers. Where the CPU uses
// an approximation (`sqrt_fast`), the intrinsic here is exact, so the two paths
// agree to well under one 8-bit code but not to the last bit.

static inline float sat(float v) { return clamp(v, 0.0f, 1.0f); }

static inline float frac_f(float x) { return x - floor(x); }

static inline float smoothstep_f(float e0, float e1, float x) {
    float d = e1 - e0;
    if (d == 0.0f) { return x < e0 ? 0.0f : 1.0f; }
    float t = sat((x - e0) / d);
    return t * t * (3.0f - 2.0f * t);
}

// core/math.zag's hash2: an integer hash folded into [0,1).
static inline float hash2_f(int ix, int iy) {
    int h = ix * 374761393 + iy * 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    h = h ^ (h >> 16);
    uint m = uint(h) & 16777215u;
    return float(m) / 16777216.0f;
}

// render/sdf.zag's round_box, including the radius clamp draw.zag applies.
static inline float round_box(float cx, float cy, float hw, float hh, float r,
                              float px, float py) {
    float rr = clamp(r, 0.0f, min(hw, hh));
    float qx = fabs(px - cx) - (hw - rr);
    float qy = fabs(py - cy) - (hh - rr);
    float ox = max(qx, 0.0f);
    float oy = max(qy, 0.0f);
    return sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0.0f) - rr;
}

// Over-blend one pixel of a 3-lane linear framebuffer.
static inline void put_over(device float *dst, int i, float3 col, float a) {
    if (a <= 0.0f) { return; }
    float ia = 1.0f - a;
    dst[i] = dst[i] * ia + col.x * a;
    dst[i + 1] = dst[i + 1] * ia + col.y * a;
    dst[i + 2] = dst[i + 2] * ia + col.z * a;
}

// Additive blend (emissive: glows, grain, highlights).
static inline void put_add(device float *dst, int i, float3 col, float a) {
    if (a == 0.0f) { return; }
    dst[i] = dst[i] + col.x * a;
    dst[i + 1] = dst[i + 1] + col.y * a;
    dst[i + 2] = dst[i + 2] + col.z * a;
}

// Khronos PBR Neutral — identical to render/hdr.zag's `tonemap_color`.
static inline float3 tonemap(float3 c) {
    float startc = 0.76f;
    float desat_amt = 0.15f;
    float mn = min(c.x, min(c.y, c.z));
    float off = 0.04f;
    if (mn < 0.08f) { off = mn - 6.25f * mn * mn; }
    float3 c0 = c - float3(off);
    float peak = max(c0.x, max(c0.y, c0.z));
    if (peak < startc) { return c0; }
    float d = 1.0f - startc;
    float npk = 1.0f - d * d / (peak + d - startc);
    float3 s = c0 * (npk / peak);
    float desat = 1.0f - 1.0f / (desat_amt * (peak - npk) + 1.0f);
    return mix(s, float3(npk), desat);
}

static inline float srgb(float x) {
    if (x <= 0.0f) { return 0.0f; }
    if (x >= 1.0f) { return 1.0f; }
    if (x <= 0.0031308f) { return 12.92f * x; }
    return 1.055f * pow(x, 1.0f / 2.4f) - 0.055f;
}

// ── frame reset, region snapshot, compositing ─────────────────────────────

struct Geo {
    float w;
    float h;
};

// dst = src over the whole frame. Replaces the host-side `hdr.fb_copy`.
kernel void copy_px(device const float *src [[buffer(0)]],
                    device float *dst [[buffer(1)]],
                    constant Geo &g [[buffer(2)]],
                    uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(g.w) || y >= int(g.h)) return;
    int i = (y * int(g.w) + x) * 3;
    dst[i] = src[i];
    dst[i + 1] = src[i + 1];
    dst[i + 2] = src[i + 2];
}

// Zero the framebuffer. A baked background starts from nothing on both paths —
// the CPU reference starts from a cleared f64 framebuffer — so this is what makes
// the two comparable, and what a frame that does not copy `bg_g` needs.
kernel void clear_px(device float *fb [[buffer(0)]],
                     constant Geo &g [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(g.w) || y >= int(g.h)) return;
    int i = (y * int(g.w) + x) * 3;
    fb[i] = 0.0f;
    fb[i + 1] = 0.0f;
    fb[i + 2] = 0.0f;
}

// Copy a framebuffer region into a flat 3-lane buffer: the backdrop the material
// samples. Replaces `hdr.fb_snap` plus the host upload.
struct Snap {
    float ox;
    float oy;
    float bw;
    float bh;
    float fw;
};

kernel void snap_region(device const float *src [[buffer(0)]],
                        device float *dst [[buffer(1)]],
                        constant Snap &s [[buffer(2)]],
                        uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    int bw = int(s.bw);
    int bh = int(s.bh);
    if (x >= bw || y >= bh) return;
    int sx = int(s.ox) + x;
    int sy = int(s.oy) + y;
    if (sx < 0) { sx = 0; }
    if (sy < 0) { sy = 0; }
    if (sx >= int(s.fw)) { sx = int(s.fw) - 1; }
    int i = (y * bw + x) * 3;
    int si = (sy * int(s.fw) + sx) * 3;
    dst[i] = src[si];
    dst[i + 1] = src[si + 1];
    dst[i + 2] = src[si + 2];
}

// The material's output (rgb + coverage, four lanes) blended into the
// framebuffer at the panel's box origin.
struct Comp {
    float ox;
    float oy;
    float pw;
    float ph;
    float fw;
    float fh;
    float cx0;   // clip (device px); cx1 <= cx0 = none
    float cy0;
    float cx1;
    float cy1;
};

kernel void compose(device const float *src [[buffer(0)]],
                    device float *dst [[buffer(1)]],
                    constant Comp &c [[buffer(2)]],
                    uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(c.pw) || y >= int(c.ph)) return;
    int si = (y * int(c.pw) + x) * 4;
    float cov = src[si + 3];
    if (cov <= 0.002f) return;
    int px = int(c.ox) + x;
    int py = int(c.oy) + y;
    if (px < 0 || py < 0 || px >= int(c.fw) || py >= int(c.fh)) return;
    if (c.cx1 > c.cx0 && (float(px) < c.cx0 || float(py) < c.cy0 || float(px) >= c.cx1 || float(py) >= c.cy1)) return;
    int di = (py * int(c.fw) + px) * 3;
    put_over(dst, di, float3(src[si], src[si + 1], src[si + 2]), cov);
}

// The shadow's alpha buffer blended into the framebuffer as black.
struct SA {
    float ox;
    float oy;
    float bw;
    float bh;
    float fw;
    float fh;
    float cx0;   // clip (device px); cx1 <= cx0 = none
    float cy0;
    float cx1;
    float cy1;
};

kernel void alpha_blend(device const float *a [[buffer(0)]],
                        device float *dst [[buffer(1)]],
                        constant SA &s [[buffer(2)]],
                        uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(s.bw) || y >= int(s.bh)) return;
    float v = a[y * int(s.bw) + x];
    if (v <= 0.002f) return;
    int px = int(s.ox) + x;
    int py = int(s.oy) + y;
    if (px < 0 || py < 0 || px >= int(s.fw) || py >= int(s.fh)) return;
    if (s.cx1 > s.cx0 && (float(px) < s.cx0 || float(py) < s.cy0 || float(px) >= s.cx1 || float(py) >= s.cy1)) return;
    int di = (py * int(s.fw) + px) * 3;
    put_over(dst, di, float3(0.0f), v);
}

// ── fills ──────────────────────────────────────────────────────────────────
//
// One kernel for every primitive render/draw.zag has, plus the three wallpaper
// patterns the Control Centre wallpaper (art/wallpaper.zag) draws. `kind` selects; the grid covers just the
// primitive's bounding box, whose origin is (ox, oy).
//
// The layout is mirrored by `render/cmds.zag` and `fill_params` in
// render/gpu_glass.zag. Kinds must match the constants there.
struct F {
    float kind;   // 0 box, 1 circle, 2 vgrad, 3 hgrad, 4 capsule,
                  // 5 glow, 6 glow_box, 7 rings, 8 bands, 9 grain, 10 stroke
    float ox;
    float oy;
    float fw;
    float fh;
    float x;
    float y;
    float w;
    float h;
    float r;
    float c0r;
    float c0g;
    float c0b;
    float c1r;
    float c1g;
    float c1b;
    float a;
    float p0;
    float p1;
};

kernel void fill(device float *fb [[buffer(0)]],
                 constant F &u [[buffer(1)]],
                 uint2 gid [[thread_position_in_grid]]) {
    int px = int(u.ox) + int(gid.x);
    int py = int(u.oy) + int(gid.y);
    if (px < 0 || py < 0 || px >= int(u.fw) || py >= int(u.fh)) return;
    int i = (py * int(u.fw) + px) * 3;
    float fx = float(px) + 0.5f;
    float fy = float(py) + 0.5f;
    int kind = int(u.kind);
    float3 col = float3(u.c0r, u.c0g, u.c0b);

    if (kind == 0) {
        float d = round_box(u.x + u.w * 0.5f, u.y + u.h * 0.5f,
                            u.w * 0.5f, u.h * 0.5f, u.r, fx, fy);
        put_over(fb, i, col, u.a * sat(0.5f - d));
    } else if (kind == 10) {
        // Rounded-box outline: the band |sdf| <= p0 / 2 (render/draw.zag stroke_box).
        float d = fabs(round_box(u.x + u.w * 0.5f, u.y + u.h * 0.5f,
                                 u.w * 0.5f, u.h * 0.5f, u.r, fx, fy)) - u.p0 * 0.5f;
        put_over(fb, i, col, u.a * sat(0.5f - d));
    } else if (kind == 1) {
        float d = length(float2(fx - u.x, fy - u.y)) - u.r;
        put_over(fb, i, col, u.a * sat(0.5f - d));
    } else if (kind == 2) {
        float ty = sat((fy - u.y) / u.h);
        float t = pow(ty, u.p0);
        float3 c = mix(col, float3(u.c1r, u.c1g, u.c1b), t);
        float d = round_box(u.x + u.w * 0.5f, u.y + u.h * 0.5f,
                            u.w * 0.5f, u.h * 0.5f, u.r, fx, fy);
        put_over(fb, i, c, u.a * sat(0.5f - d));
    } else if (kind == 3) {
        float t = sat((fx - u.x) / u.w);
        float3 c = mix(col, float3(u.c1r, u.c1g, u.c1b), t);
        float d = round_box(u.x + u.w * 0.5f, u.y + u.h * 0.5f,
                            u.w * 0.5f, u.h * 0.5f, u.r, fx, fy);
        put_over(fb, i, c, u.a * sat(0.5f - d));
    } else if (kind == 4) {
        // Capsule from (x, y) to (w, h) with radius r.
        float2 a = float2(u.x, u.y);
        float2 ab = float2(u.w, u.h) - a;
        float l2 = max(dot(ab, ab), 1e-9f);
        float t = sat(dot(float2(fx, fy) - a, ab) / l2);
        float2 q = float2(fx, fy) - (a + ab * t);
        float d = length(q) - u.r;
        put_over(fb, i, col, u.a * sat(0.5f - d));
    } else if (kind == 5) {
        float d = length(float2(fx - u.x, fy - u.y)) / u.r;
        if (d < 1.0f) {
            put_add(fb, i, col, u.a * pow(1.0f - d, u.p0));
        }
    } else if (kind == 6) {
        float sd = round_box(u.x + u.w * 0.5f, u.y + u.h * 0.5f,
                             u.w * 0.5f, u.h * 0.5f, u.r, fx, fy);
        float d = max(sd, 0.0f);
        float t = sat(1.0f - d / u.p0);
        put_add(fb, i, col, u.a * t * t * t);
    } else if (kind == 7) {
        // Concentric rings (the wallpaper motif).
        float2 q = float2(fx - u.x, fy - u.y);
        float d = sqrt(dot(q, q));
        if (d < u.r) {
            float band = frac_f(d / 20.0f);
            float on = smoothstep_f(0.30f, 0.36f, band) *
                       (1.0f - smoothstep_f(0.80f, 0.86f, band));
            float hue = frac_f(d / 240.0f);
            float3 c = float3(pow(0.14f, 2.2f) + pow(0.60f, 2.2f) * on * (0.4f + 0.6f * hue),
                              pow(0.30f, 2.2f) + on * pow(0.50f, 2.2f) * 0.7f,
                              pow(0.42f, 2.2f) + on * pow(0.58f, 2.2f) * (0.8f - 0.4f * hue));
            put_over(fb, i, c, 0.38f + 0.34f * on);
        }
    } else if (kind == 8) {
        // Soft diagonal bands.
        float t = (fx * 0.86f + fy * 0.5f) / 150.0f;
        float f = t - floor(t);
        float band = smoothstep_f(0.0f, 0.16f, f) * (1.0f - smoothstep_f(0.5f, 0.66f, f));
        float a = band * 0.04f;
        if (a > 0.001f) {
            put_over(fb, i, float3(pow(0.35f, 2.2f), pow(0.55f, 2.2f), pow(0.85f, 2.2f)), a);
        }
    } else if (kind == 9) {
        // Film grain, additive and centred on zero.
        float n = hash2_f(px, py) - 0.5f;
        float g = n * 0.0045f;
        put_add(fb, i, float3(g), 1.0f);
    }
}

// ── text ───────────────────────────────────────────────────────────────────
//
// One dispatch per run of glyphs: the grid covers the run's bounding box and each
// pixel walks the run's glyphs, sampling coverage from the atlas blob. Each glyph
// is eight floats:
//
//   dx, dy, gw, gh, sx, sy, atlas_byte_offset, (unused)
//
// The atlas offset lets the three text sizes share one binding. Glyphs are
// visited in order, which is the order the CPU blit draws them.
struct G {
    float ox;
    float oy;
    float fw;
    float fh;
    float a;
    float cr;
    float cg;
    float cb;
    float offset;    // first glyph in the list
    float count;     // glyphs in this run
    float atlas_w;
    float atlas_h;
    float clx0;      // clip rectangle, device pixels
    float cly0;
    float clx1;
    float cly1;
};

kernel void glyph(device float *fb [[buffer(0)]],
                  device const float *list [[buffer(1)]],
                  constant G &g [[buffer(2)]],
                  device const uchar *atlas [[buffer(3)]],
                  uint2 gid [[thread_position_in_grid]]) {
    int px = int(g.ox) + int(gid.x);
    int py = int(g.oy) + int(gid.y);
    if (px < 0 || py < 0 || px >= int(g.fw) || py >= int(g.fh)) return;
    float fx = float(px) + 0.5f;
    float fy = float(py) + 0.5f;
    int i = (py * int(g.fw) + px) * 3;
    int aw = int(g.atlas_w);
    int ah = int(g.atlas_h);
    float3 col = float3(g.cr, g.cg, g.cb);
    // Fractional overlap of this pixel with the clip rectangle (antialiased edge).
    float clip = clamp(min(float(px) + 1.0f, g.clx1) - max(float(px), g.clx0), 0.0f, 1.0f)
               * clamp(min(float(py) + 1.0f, g.cly1) - max(float(py), g.cly0), 0.0f, 1.0f);
    if (clip <= 0.0f) return;

    int first = int(g.offset);
    int n = int(g.count);
    int k = 0;
    while (k < n) {
        int b = (first + k) * 8;
        float dx = list[b + 0];
        float dy = list[b + 1];
        float gw = list[b + 2];
        float gh = list[b + 3];
        float sx = list[b + 4];
        float sy = list[b + 5];
        int at = int(list[b + 6]);
        if (fx >= dx && fx < dx + gw && fy >= dy && fy < dy + gh) {
            int cx = int(fx - dx);
            int cy = int(fy - dy);
            int ty = int(sy) + cy;
            int tx = int(sx) + cx;
            if (tx >= 0 && ty >= 0 && tx < aw && ty < ah) {
                float cov = float(atlas[at + ty * aw + tx]) / 255.0f;
                put_over(fb, i, col, g.a * cov * clip);
            }
        }
        k = k + 1;
    }
}

// ── frame encode ───────────────────────────────────────────────────────────

// Dither for the final 8-bit encode. Triangular PDF spanning (-0.5, 0.5) code
// units, hashed from the pixel coordinate and channel with integer arithmetic
// only, so render/hdr.zag's `enc_dither` reproduces it bit for bit. The span is
// kept inside half a code on purpose: a value that is exactly representable
// (flat UI colour, black, white) still rounds to itself, and only the shallow
// gradients that would otherwise contour into bands get noise.
static inline float enc_dither(int x, int y, int c) {
    uint v = uint(x) * 374761393u + uint(y) * 668265263u + uint(c) * 2246822519u + 1013904223u;
    v = (v ^ (v >> 13)) * 1274126177u;
    v = v ^ (v >> 16);
    v = (v ^ (v >> 15)) * 2654435761u;
    v = v ^ (v >> 13);
    int a = int(v & 0xFFFFu);
    int b = int((v >> 16) & 0xFFFFu);
    return float(a + b - 65535) / 131072.0f;
}

static inline uchar enc_q(float s, int x, int y, int c) {
    float q = floor(s * 255.0f + 0.5f + enc_dither(x, y, c));
    return uchar(uint(clamp(q, 0.0f, 255.0f)));
}

struct EG {
    float w;
    float h;
};

// Tone map and sRGB-encode the GPU framebuffer straight to RGB8. This is the
// GPU-side twin of render/metal/encode.metal, which reads the f64 host buffer;
// this one reads the f32 framebuffer where it already lives.
// The same encode, straight to the RGBA8 a bitmap context wants. The window host
// used to expand RGB to RGBA pixel by pixel before presenting — 792k iterations a
// frame — and this is the kernel that took that over.
kernel void encode_fbg_rgba(device const float *fb [[buffer(0)]],
                            device uchar *dst [[buffer(1)]],
                            constant EG &e [[buffer(2)]],
                            uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(e.w) || y >= int(e.h)) return;
    int i = y * int(e.w) + x;
    int s = i * 3;
    float3 m = tonemap(float3(fb[s], fb[s + 1], fb[s + 2]));
    int o = i * 4;
    dst[o] = enc_q(srgb(m.x), x, y, 0);
    dst[o + 1] = enc_q(srgb(m.y), x, y, 1);
    dst[o + 2] = enc_q(srgb(m.z), x, y, 2);
    dst[o + 3] = 255u;
}

kernel void encode_fbg(device const float *fb [[buffer(0)]],
                       device uchar *dst [[buffer(1)]],
                       constant EG &e [[buffer(2)]],
                       uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(e.w) || y >= int(e.h)) return;
    int i = y * int(e.w) + x;
    int s = i * 3;
    float3 m = tonemap(float3(fb[s], fb[s + 1], fb[s + 2]));
    int o = i * 3;
    dst[o] = enc_q(srgb(m.x), x, y, 0);
    dst[o + 1] = enc_q(srgb(m.y), x, y, 1);
    dst[o + 2] = enc_q(srgb(m.z), x, y, 2);
}
