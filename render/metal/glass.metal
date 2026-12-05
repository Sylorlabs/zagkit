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
    float bx_bg;      // backdrop region origin x (frame space)
    float by_bg;      // backdrop region origin y
    float cx;         // panel centre x
    float cy;         // panel centre y
    float hw;         // panel half width
    float hh;         // panel half height
    float radius;     // corner radius, px (0 keeps the superellipse)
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
    float tr;         // absorption tint (was hard-coded here; now the Glass's)
    float tg;
    float tb;
    float vib;        // vibrancy: saturation of the transmission
    float adapt;      // adaptive contrast
    float glow;       // inner glow gain
    float mx;         // pointer position, frame px
    float my;
    float pglow;      // pointer light amount
    float uk;         // smooth-union radius (0 = single shape)
    float ax;         // shape A rect (union mode)
    float ay;
    float aw;
    float ah;
    float bx;         // capsule B rect (union mode)
    float by;
    float bw;
    float bh;
    float legib;      // legibility (backdrop-adaptive dimming), 0..1
    float milk;       // light-appearance frost, 0..1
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

// Exact rounded-box distance and its unit gradient, matching render/sdf.zag's
// `round_box`. Corners become absolute with this: a superellipse's roundness
// scales with the box, so a 508x348 panel with exponent 4.5 has a 90-pixel corner
// and reads as a blob rather than as a window.
static inline float round_box_d(float cx, float cy, float hw, float hh, float rr,
                                float px, float py, thread float2 &grad) {
    float r = clamp(rr, 0.0f, min(hw, hh));
    float qx = fabs(px - cx) - (hw - r);
    float qy = fabs(py - cy) - (hh - r);
    float mx = max(qx, 0.0f);
    float my = max(qy, 0.0f);
    float outside = sqrt(mx * mx + my * my);
    float inside = min(max(qx, qy), 0.0f);
    float dist = outside + inside - r;
    if (outside > 0.0f) {
        float gx = mx * sign(px - cx);
        float gy = my * sign(py - cy);
        float gl = sqrt(gx * gx + gy * gy);
        if (gl > 1e-9f) {
            grad = float2(gx / gl, gy / gl);
        } else {
            grad = float2(sign(px - cx) * sign(mx), sign(py - cy) * sign(my));
        }
        return dist;
    }
    if (qx > qy) {
        grad = float2(sign(px - cx), 0.0f);
    } else {
        grad = float2(0.0f, sign(py - cy));
    }
    return dist;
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

// The outline: smooth union of A and capsule B, a rounded box (with the
// gradient direction taken from a box rounded by at least the bevel, so a tight
// corner does not crease the lens), or the superellipse. Mirrors `outline` in
// render/glass.zag.
static inline float outline(constant P &p, float px, float py, thread float2 &grad) {
    if (p.uk > 0.0f) {
        float2 ga, gb;
        float da = round_box_d(p.ax + p.aw * 0.5f, p.ay + p.ah * 0.5f,
                               p.aw * 0.5f, p.ah * 0.5f, p.radius, px, py, ga);
        float bhw = p.bw * 0.5f;
        float bhh = p.bh * 0.5f;
        float db = round_box_d(p.bx + bhw, p.by + bhh, bhw, bhh, min(bhw, bhh), px, py, gb);
        float k = p.uk;
        float hm = sat(0.5f + 0.5f * (db - da) / k);
        float d = mix(db, da, hm) - k * hm * (1.0f - hm);
        // Exact gradient of the smooth union, NOT normalised (see glass.zag).
        grad = mix(gb, ga, hm);
        return d;
    }
    if (p.radius > 0.0f) {
        float d = round_box_d(p.cx, p.cy, p.hw, p.hh, p.radius, px, py, grad);
        float rg = min(max(p.radius, p.bevel), min(p.hw, p.hh));
        if (rg > p.radius) {
            float2 g2;
            float _d = round_box_d(p.cx, p.cy, p.hw, p.hh, rg, px, py, g2);
            (void)_d;
            grad = g2;
        }
        return d;
    }
    return squircle_d(p.cx, p.cy, p.hw, p.hh, p.expn, px, py, grad);
}

kernel void glass(device const float *backdrop [[buffer(0)]],
                  device float *out [[buffer(1)]],
                  constant P &p [[buffer(2)]],
                  uint2 gid [[thread_position_in_grid]]) {
    int ow = int(p.ow);
    int oh = int(p.oh);
    int gx = int(gid.x);
    int gy = int(gid.y);
    if (gx >= ow || gy >= oh) return;
    int i = gy * ow + gx;

    float px = p.ox + float(gx) + 0.5f;
    float py = p.oy + float(gy) + 0.5f;

    float2 grad;
    float sd = outline(p, px, py, grad);
    float cov = sat(0.5f - sd);
    int o = i * 4;
    if (cov <= 0.0f) {
        out[o] = 0.0f;
        out[o + 1] = 0.0f;
        out[o + 2] = 0.0f;
        out[o + 3] = 0.0f;
        return;
    }

    // ── bevel and slab, clamped to what the shape can hold ──
    float small = min(p.hw, p.hh);
    if (p.uk > 0.0f) small = min(min(p.aw, p.ah), min(p.bw, p.bh)) * 0.5f;
    float bev = max(min(p.bevel, small * 0.85f), 0.5f);
    float thick = p.thickness * bev / max(p.bevel, 0.5f);

    float depth = min(-sd, bev * 8.0f);
    float u = sat(depth / bev);
    // Convex circular fillet: dh/du = q / sqrt(1-q^2).
    float q = 1.0f - u;
    float base = max(1.0f - q * q, 0.0001f);
    float dh = q / sqrt(base);
    float slope = thick * dh / bev;

    float nsx = slope * grad.x;
    float nsy = slope * grad.y;
    float inv = 1.0f / sqrt(nsx * nsx + nsy * nsy + 1.0f);
    float nx = nsx * inv;
    float ny = nsy * inv;
    float nz = inv;

    // ── refraction (Snell) ──
    float eta = 1.0f / p.ior;
    float kk = max(1.0f - eta * eta * (1.0f - nz * nz), 0.0f);
    float tk = sqrt(kk) - eta * nz;
    float tlat = tk * sqrt(nx * nx + ny * ny);
    float tz = eta + tk * nz;
    float tanr = tlat / max(tz, 0.05f);
    (void)tanr;
    // ── the lens: D * (1-u)^3 (1 + 1.5u), C2 into the face (see glass.zag) ──
    float lens_raw = thick * p.refr * 0.42f;
    float lens_cap = bev * 0.50f;
    float lr = lens_raw / lens_cap;
    float lens_d = lens_raw / sqrt(1.0f + lr * lr);
    float fu = q * q * q * (1.0f + 1.5f * u);
    float disp = lens_d * fu;
    float ox = -grad.x * disp;
    float oy = -grad.y * disp;
    float ds = p.dispersion;
    float lx = px - p.bx_bg;
    float ly = py - p.by_bg;
    int bw = int(p.w);
    int bh = int(p.h);
    float3 cr = sample_bg(backdrop, lx + ox * (1.0f - ds), ly + oy * (1.0f - ds), bw, bh);
    float3 cg = sample_bg(backdrop, lx + ox, ly + oy, bw, bh);
    float3 cb = sample_bg(backdrop, lx + ox * (1.0f + ds), ly + oy * (1.0f + ds), bw, bh);
    float sr = cr.r;
    float sg = cg.g;
    float sb = cb.b;

    // ── light-backdrop edge ──
    float lum0 = 0.2126f * sr + 0.7152f * sg + 0.0722f * sb;
    float light = smoothstep(0.25f, 0.80f, lum0) * p.adapt;
    float lband = exp(-depth / (bev * 0.45f));
    float lt = (depth - p.rimw * 1.6f) / (p.rimw * 1.1f);
    float lline = exp(-lt * lt);
    // The ring only over genuinely bright backdrops (see glass.zag).
    // Fades on the edges turned away from the key light (see glass.zag).
    float rl2 = sqrt(p.lx * p.lx + p.ly * p.ly);
    float rface = rl2 > 1e-6f ? (grad.x * p.lx + grad.y * p.ly) / rl2 : 0.0f;
    float rfar = smoothstep(0.15f, 0.80f, sat(-rface));
    float lring = smoothstep(0.50f, 0.92f, lum0) * p.adapt * (1.0f - 0.85f * rfar);
    float lshade = 1.0f - light * 0.25f * lband - lring * 0.50f * lline;

    // ── vibrancy + adaptive contrast ──
    float lum = 0.2126f * sr + 0.7152f * sg + 0.0722f * sb;
    sr = max(lum + (sr - lum) * p.vib, 0.0f);
    sg = max(lum + (sg - lum) * p.vib, 0.0f);
    sb = max(lum + (sb - lum) * p.vib, 0.0f);
    float lift = p.adapt * 0.045f * (1.0f - smoothstep(0.0f, 0.30f, lum));
    float dimf = 1.0f - p.adapt * 0.14f * smoothstep(0.30f, 1.0f, lum);
    sr = sr * dimf + lift;
    sg = sg * dimf + lift;
    sb = sb * dimf + lift * 1.04f;

    // ── legibility ──
    if (p.legib > 0.0f) {
        float lum2 = 0.2126f * sr + 0.7152f * sg + 0.0722f * sb;
        float q2 = lum2 / 0.16f;
        float kl = 1.0f / sqrt(1.0f + q2 * q2);
        float sl = 1.0f - sat(p.legib) * (1.0f - kl);
        float lum3 = lum2 * sl;
        float ch = 1.0f + 0.7f * (1.0f - sl);
        sr = max(lum3 + (sr * sl - lum3) * ch, 0.0f);
        sg = max(lum3 + (sg * sl - lum3) * ch, 0.0f);
        sb = max(lum3 + (sb * sl - lum3) * ch, 0.0f);
    }

    // ── milk: the light-appearance frost (see glass.zag) ──
    if (p.milk > 0.0f) {
        float mk = sat(p.milk);
        float lm = 0.2126f * sr + 0.7152f * sg + 0.0722f * sb;
        float keep = 1.0f - 0.45f * mk;
        sr = lm + (sr - lm) * keep;
        sg = lm + (sg - lm) * keep;
        sb = lm + (sb - lm) * keep;
        float thin = 1.0f - 0.40f * exp(-depth / (bev * 0.50f));
        float va = 0.72f * mk * thin;
        sr = sr * (1.0f - va) + va * 0.86f;
        sg = sg * (1.0f - va) + va * 0.88f;
        sb = sb * (1.0f - va) + va * 0.92f;
    }

    // ── absorption ──
    float sin_i = sat(sqrt(nx * nx + ny * ny));
    float sin_t = sin_i * eta;
    float cos_t = sqrt(sat(1.0f - sin_t * sin_t));
    float path = thick / max(cos_t, 0.25f);
    float od = p.absorb * path;
    float3 tr = float3(exp(-od * (1.0f - p.tr * 0.92f)),
                       exp(-od * (1.0f - p.tg * 0.92f)),
                       exp(-od * (1.0f - p.tb * 0.92f)));

    // ── face sheen ──
    float sxp = px - p.cx;
    float syp = py - p.cy;
    float along = sxp * 0.82f + syp * 0.57f;
    float span = p.hw * 0.84f + p.hh * 0.84f;
    float streak = 1.0f - sat(fabs(along / span));
    float sface = p.sheen * streak * streak * streak;

    float ao = 1.0f - p.inner_ao * exp(-depth / (bev * 0.55f));
    float dark = 1.0f - p.edge_dark * exp(-depth / (bev * 0.30f));
    float3 trans = float3(sr, sg, sb) * tr * (ao * dark * lshade * p.gain);

    // ── Fresnel reflection ──
    float fr = fresnel_dielectric(nz, p.ior);
    float fres = fr * fr;
    float3 R = float3(2.0f * nx * nz, 2.0f * ny * nz, 2.0f * nz * nz - 1.0f);
    float3 e = env(R, float3(p.lx, p.ly, p.lz));
    float3 refl = float3(e.r * fres * p.refl * 0.88f,
                         e.g * fres * p.refl * 0.96f,
                         e.b * fres * p.refl * 1.06f);

    // ── specular: key + fill, held at their flat-face value ──
    // Capped, the broad lobes stopped peaking mid-bevel (the milky band), but
    // each still dimmed its own far side (fill -> top, key -> bottom): a rim ->
    // groove -> face "tray lip". They are the face's gloss everywhere (see
    // glass.zag); the rim and the lens draw the edge.
    float rr = max(p.rough, 0.02f);
    int expo = int(2.0f / (rr * rr) - 2.0f);
    if (expo < 2) expo = 2;
    float3 H = normalize(float3(p.lx, p.ly, p.lz + 1.0f));
    float3 HF = normalize(float3(p.fx, p.fy, p.fz + 1.0f));
    float sk0 = p.spec * pow(sat(H.z), float(expo)) * smoothstep(0.0f, 0.35f, sat(p.lz));
    float sf0 = p.spec * p.fill * pow(sat(HF.z), float(expo / 3));
    float lit = sk0 + sf0;

    // ── pointer light ──
    float pg = 0.0f;
    if (p.pglow > 0.0f) {
        float pr = small * 1.6f + 24.0f;
        float pdx = px - p.mx;
        float pdy = py - p.my;
        pg = p.pglow * exp(-(pdx * pdx + pdy * pdy) / (pr * pr));
    }

    // ── two-sided specular rim + inner glow ──
    float l2 = sqrt(p.lx * p.lx + p.ly * p.ly);
    float2 ln = l2 > 1e-6f ? float2(p.lx, p.ly) / l2 : float2(0.0f);
    float facing = grad.x * ln.x + grad.y * ln.y;
    float fpos = sat(facing);
    float fneg = sat(-facing);
    float key_side = fpos * fpos * fpos;
    float far_side = fneg * fneg * fneg * 0.55f;
    float rim_fall = exp(-depth / p.rimw);
    float rim_term = p.rim * rim_fall * (0.16f + key_side + far_side) * (1.0f + 2.0f * pg)
                   * (1.0f - 0.35f * light);
    float glow_fall = exp(-depth / (bev * 0.42f));
    float glow_term = p.glow * glow_fall * (0.30f + 0.70f * fpos + 0.35f * fneg) * (1.0f + pg)
                    * (1.0f - 0.50f * light);
    float face_pg = pg * 0.10f * (1.0f - 0.65f * sat(p.legib));

    float add = rim_term + glow_term + face_pg;
    float3 col = trans + refl + float3(lit * 0.94f, lit * 0.98f, lit * 1.04f)
               + float3(add, add, add * 1.03f)
               + float3(sface, sface * 1.02f, sface * 1.06f);
    // Output stays LINEAR (the framebuffer tone maps at present time).
    out[o] = col.x;
    out[o + 1] = col.y;
    out[o + 2] = col.z;
    out[o + 3] = cov;
}
