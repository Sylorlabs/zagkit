// render/metal/glass.metal — the liquid-glass material as a Metal compute kernel.
//
// This is a transliteration of render/glass.zag. Every term is present, in the
// same order, with the same constants, so a numeric comparison against the CPU
// reference is a real check on the port rather than a spot check.
//
// Differences from the CPU version, deliberately:
//   * f32 everywhere (Metal has no f64 on Apple GPUs). The verification allows a
//     2-level tolerance on the 8-bit result and reports the worst pixel.
//   * `sqrt`, `exp`, `pow` are intrinsic here. core/math.zag implements them by
//     hand because Zag has no float intrinsics; on the GPU they are free.
//   * The backdrop is a buffer of f32 RGB, sampled bilinearly by hand. There is
//     no texture/sampler path on this toolchain's audited surface, and f32
//     rather than 8-bit keeps the CPU/GPU comparison about the *shader* instead
//     of about quantization.

#include <metal_stdlib>
using namespace metal;

// Field order is mirrored by `params_fill` in render/gpu_glass.zag. Changing one
// without the other produces silent garbage, so both carry this comment.
struct P {
    float w;          // backdrop width
    float h;          // backdrop height
    float ox;         // panel box origin x
    float oy;         // panel box origin y
    float ow;         // panel box width
    float oh;         // panel box height
    float bx;         // backdrop region origin x (frame space)
    float by;         // backdrop region origin y
    float cx;         // panel centre x
    float cy;         // panel centre y
    float hw;         // panel half width
    float hh;         // panel half height
    float expn;       // superellipse exponent
    float bevel;      // bevel width, px
    float thickness;  // slab thickness, px
    float ior;        // index of refraction
    float refr;       // refraction gain
    float dispersion; // chromatic split
    float absorb;     // Beer-Lambert coefficient
    float gain;       // transmission throughput
    float sheen;      // face gloss
    float rim;        // rim light gain
    float rimw;       // rim falloff width
    float spec;       // specular gain
    float rough;      // roughness
    float refl;       // reflection gain
    float inner_ao;   // inner contact shadow
    float edge_dark;  // edge darkening
    float lx;         // key light direction
    float ly;
    float lz;
    float fx;         // fill light direction
    float fy;
    float fz;
    float fill;       // fill light gain
};

static inline float sat(float v) { return clamp(v, 0.0f, 1.0f); }

static inline float smoother(float e0, float e1, float x) {
    float d = e1 - e0;
    if (d == 0.0f) return x < e0 ? 0.0f : 1.0f;
    float t = sat((x - e0) / d);
    return t * t * t * (t * (t * 6.0f - 15.0f) + 10.0f);
}

// C2 bevel profile and its slope (peak 1.875 at u = 0.5).
static inline float bevel_h(float u) {
    float t = sat(u);
    return t * t * t * (t * (t * 6.0f - 15.0f) + 10.0f);
}

static inline float bevel_slope(float u) {
    float t = sat(u);
    float o = 1.0f - t;
    return 30.0f * t * t * o * o;
}

// Superellipse: 1.0 exactly on the outline; first-order distance, bounded by
// the inradius so the interior never produces a degenerate value.
static inline float squircle_d(float cx, float cy, float hw, float hh, float n,
                               float px, float py, thread float2 &grad) {
    float ax = fabs(px - cx) / hw;
    float ay = fabs(py - cy) / hh;
    float an = pow(ax, n);
    float bn = pow(ay, n);
    float f = pow(an + bn, 1.0f / n);
    float ex = n * pow(ax, n - 1.0f) * sign(px - cx) / hw;
    float ey = n * pow(ay, n - 1.0f) * sign(py - cy) / hh;
    float g = sqrt(ex * ex + ey * ey);
    float inr = min(hw, hh);
    if (g < 1e-9f) {
        grad = float2(0.0f, 0.0f);
        return -inr;
    }
    grad = float2(ex / g, ey / g);
    return max((f - 1.0f) / g, -inr);
}

// The backdrop buffer holds only the material's sample region, not the whole
// frame, so sampling addresses are local. Keeping it local is what makes an
// upload of a panel cost a few hundred KB instead of the whole framebuffer.
static inline float3 texel(device const float *img, int x, int y, int w, int h) {
    int xx = clamp(x, 0, w - 1);
    int yy = clamp(y, 0, h - 1);
    int o = (yy * w + xx) * 3;
    return float3(img[o], img[o + 1], img[o + 2]);
}

static inline float3 sample_bg(device const float *img, float x, float y, int w, int h) {
    float fx = x - 0.5f;
    float fy = y - 0.5f;
    int ix = int(floor(fx));
    int iy = int(floor(fy));
    float tx = fx - float(ix);
    float ty = fy - float(iy);
    float3 c00 = texel(img, ix,     iy,     w, h);
    float3 c10 = texel(img, ix + 1, iy,     w, h);
    float3 c01 = texel(img, ix,     iy + 1, w, h);
    float3 c11 = texel(img, ix + 1, iy + 1, w, h);
    return mix(mix(c00, c10, tx), mix(c01, c11, tx), ty);
}

// Analytic studio: dark room, one softbox high up, a hard horizon, a key glint.
static inline float3 env(float3 r, float3 L) {
    float up = sat(r.y * 0.5f + 0.5f);
    float box = smoother(0.76f, 0.86f, up) * (1.0f - smoother(0.97f, 1.0f, up));
    float horizon = exp(-fabs(r.y - 0.06f) * 46.0f);
    float bl = box * 0.85f;
    float3 base = float3(0.0035f + bl * 0.80f + horizon * 0.30f,
                         0.0040f + bl * 0.85f + horizon * 0.33f,
                         0.0065f + bl * 1.00f + horizon * 0.38f);
    float d = max(dot(r, L), 0.0f);
    float k = 3.2f * pow(d, 32.0f) + 22.0f * pow(d, 160.0f);
    return base + float3(k);
}

static inline float fresnel_dielectric(float cosi, float n) {
    float c = sat(fabs(cosi));
    float s2 = (1.0f - c * c) / (n * n);
    if (s2 >= 1.0f) return 1.0f;
    float ct = sqrt(1.0f - s2);
    float rsn = c - n * ct, rsd = c + n * ct;
    float rpn = n * c - ct, rpd = n * c + ct;
    float rs = (rsn / rsd) * (rsn / rsd);
    float rp = (rpn / rpd) * (rpn / rpd);
    return sat(0.5f * (rs + rp));
}

// Khronos PBR-Neutral tone map.
static inline float3 tonemap(float3 c) {
    float startc = 0.76f;
    float desat_amt = 0.15f;
    float mn = min(c.x, min(c.y, c.z));
    float off = 0.04f;
    if (mn < 0.08f) off = mn - 6.25f * mn * mn;
    float3 c0 = c - float3(off);
    float peak = max(c0.x, max(c0.y, c0.z));
    if (peak < startc) return c0;
    float d = 1.0f - startc;
    float npk = 1.0f - d * d / (peak + d - startc);
    float3 s = c0 * (npk / peak);
    float desat = 1.0f - 1.0f / (desat_amt * (peak - npk) + 1.0f);
    return mix(s, float3(npk), desat);
}

static inline float srgb(float x) {
    if (x <= 0.0f) return 0.0f;
    if (x >= 1.0f) return 1.0f;
    if (x <= 0.0031308f) return 12.92f * x;
    return 1.055f * pow(x, 1.0f / 2.4f) - 0.055f;
}

kernel void glass(device const float *backdrop [[buffer(0)]],
                  device float *out [[buffer(1)]],
                  constant P &p [[buffer(2)]],
                  uint2 gid [[thread_position_in_grid]]) {
    // Dispatched in 8x8 tile groups, so the position in the grid is the pixel
    // coordinate and the tail tiles are clipped below.
    int ow = int(p.ow);
    int oh = int(p.oh);
    int gx = int(gid.x);
    int gy = int(gid.y);
    if (gx >= ow || gy >= oh) return;
    int i = gy * ow + gx;

    float px = p.ox + float(gx) + 0.5f;
    float py = p.oy + float(gy) + 0.5f;

    float2 grad;
    float sd = squircle_d(p.cx, p.cy, p.hw, p.hh, p.expn, px, py, grad);
    float cov = sat(0.5f - sd);
    int o = i * 4;
    if (cov <= 0.0f) {
        out[o] = 0.0f;
        out[o + 1] = 0.0f;
        out[o + 2] = 0.0f;
        out[o + 3] = 0.0f;
        return;
    }

    float depth = min(-sd, p.bevel * 8.0f);
    float u = depth / p.bevel;
    float slope = p.thickness * bevel_slope(u) / p.bevel;

    float inv = 1.0f / sqrt(slope * slope + 1.0f);
    float nx = slope * grad.x * inv;
    float ny = slope * grad.y * inv;
    float nz = inv;

    // ── refraction ──
    float disp = p.thickness * slope * p.refr * 0.42f;
    float ox = grad.x * disp;
    float oy = grad.y * disp;
    float ds = p.dispersion * sat(slope * 0.55f);
    float lx = px - p.bx;
    float ly = py - p.by;
    int bw = int(p.w);
    int bh = int(p.h);
    float3 cr = sample_bg(backdrop, lx + ox * (1.0f - ds), ly + oy * (1.0f - ds), bw, bh);
    float3 cg = sample_bg(backdrop, lx + ox, ly + oy, bw, bh);
    float3 cb = sample_bg(backdrop, lx + ox * (1.0f + ds), ly + oy * (1.0f + ds), bw, bh);
    float3 sampled = float3(cr.r, cg.g, cb.b);

    // ── absorption ──
    float sin_i = sat(slope / sqrt(slope * slope + 1.0f));
    float sin_t = sin_i / p.ior;
    float cos_t = sqrt(sat(1.0f - sin_t * sin_t));
    float path = p.thickness / max(cos_t, 0.25f);
    float od = p.absorb * path;
    float3 tr = float3(exp(-od * (1.0f - 0.86f * 0.92f)),
                       exp(-od * (1.0f - 0.94f * 0.92f)),
                       exp(-od * (1.0f - 1.00f * 0.92f)));

    float ao = 1.0f - p.inner_ao * exp(-depth / (p.bevel * 0.55f));
    float dark = 1.0f - p.edge_dark * exp(-pow(depth / (p.bevel * 0.22f), 2.0f));
    float3 trans = sampled * tr * (ao * dark * p.gain);

    // ── Fresnel reflection ──
    float fr = fresnel_dielectric(nz, p.ior);
    float fres = fr * fr;
    float3 R = float3(2.0f * nx * nz, 2.0f * ny * nz, 2.0f * nz * nz - 1.0f);
    float3 e = env(R, float3(p.lx, p.ly, p.lz));
    float3 refl = float3(e.r * fres * p.refl * 0.88f,
                         e.g * fres * p.refl * 0.96f,
                         e.b * fres * p.refl * 1.06f);

    // ── specular: key + fill ──
    float rr = max(p.rough, 0.02f);
    int expo = int(2.0f / (rr * rr) - 2.0f);
    if (expo < 2) expo = 2;
    float3 H = normalize(float3(p.lx, p.ly, p.lz + 1.0f));
    float ndh = sat(dot(float3(nx, ny, nz), H));
    float ndl = sat(nx * p.lx + ny * p.ly + nz * p.lz);
    float sk = p.spec * pow(ndh, float(expo)) * smoother(0.0f, 0.35f, ndl);
    float3 HF = normalize(float3(p.fx, p.fy, p.fz + 1.0f));
    float ndhf = sat(dot(float3(nx, ny, nz), HF));
    float sf = p.spec * p.fill * pow(ndhf, float(expo / 3));
    float lit = sk + sf;

    // ── rim + sheen ──
    float rim_fall = exp(-depth / p.rimw);
    float facing = sat(0.5f + 0.5f * (grad.x * p.lx + grad.y * p.ly));
    float rim_term = p.rim * rim_fall * (0.06f + 0.94f * facing) * (0.30f + fres);
    float sheen_fall = exp(-depth / (p.rimw * 7.0f));
    float sheen = p.rim * 0.16f * sheen_fall * facing * facing;

    float sxp = px - p.cx;
    float syp = py - p.cy;
    float along = sxp * 0.82f + syp * 0.57f;
    float span = p.hw * 0.84f + p.hh * 0.84f;
    float streak = 1.0f - sat(fabs(along / span));
    float sface = p.sheen * streak * streak * streak;

    float3 col = trans + refl + float3(lit * 0.94f, lit * 0.98f, lit * 1.04f)
               + float3(rim_term + sheen)
               + float3(sface, sface * 1.02f, sface * 1.06f);
    // Output stays LINEAR. The framebuffer is linear light and applies its own
    // tone map and sRGB encode at present time; tone mapping here and
    // linearising again on composite loses energy and the panel comes out dim.
    out[o] = col.x;
    out[o + 1] = col.y;
    out[o + 2] = col.z;
    out[o + 3] = cov;
}
