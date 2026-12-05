// render/metal/shadow.metal — a soft analytic drop shadow, one pass.
//
// Term for term the CPU shadow (render/glass.zag `shadow_alpha`):
//   * two lobes (ambient, contact) falling off polynomially from the OFFSET
//     shape — the contact lobe at 40% of the offset — and full strength inside
//     it, through a C1 soft clamp, so an offset shadow has no unshadowed slab
//     under the panel and no crease where the plateau meets the falloff;
//   * masked by the complement of the CASTING shape's anti-aliased coverage
//     (the panel's real outline: rounded box, squircle or smooth union);
//   * a merged pair's lobes measured from the merged outline, not a capsule;
//   * `scrim` = 1 drops the mask: the content scrim (glass.legible_scrim).

#include <metal_stdlib>
using namespace metal;

// Field order mirrored by `shadow_params_fill` in render/gpu_glass.zag.
struct S {
    int   bx;         // shadow box origin x
    int   by;         // shadow box origin y
    int   bw;         // shadow box width
    int   bh;         // shadow box height
    float cx;         // casting shape centre x (no offset)
    float cy;         // casting shape centre y
    float hw;         // shape half width
    float hh;         // shape half height
    float rr;         // shadow corner radius (single shape)
    float amb_r;      // ambient falloff distance
    float amb_a;      // ambient opacity
    float con_r;      // contact falloff distance
    float con_a;      // contact opacity
    float dx;         // offset x
    float dy;         // offset y
    float radius;     // the panel's corner radius (0 = squircle)
    float expn;       // squircle exponent
    float uk;         // smooth-union radius (0 = single shape)
    float ax;         // shape A rect (union)
    float ay;
    float aw;
    float ah;
    float ubx;        // capsule B rect (union)
    float uby;
    float ubw;
    float ubh;
    float scrim;      // 1 = content scrim: no casting-shape mask
};

static inline float sat(float v) { return clamp(v, 0.0f, 1.0f); }

// Exact rounded-box distance, matching render/sdf.zag's round_box (radius
// clamped to the half extent).
static inline float round_box(float cx, float cy, float hw, float hh, float r0,
                              float px, float py) {
    float rr = clamp(r0, 0.0f, min(hw, hh));
    float qx = fabs(px - cx) - (hw - rr);
    float qy = fabs(py - cy) - (hh - rr);
    float ox = max(qx, 0.0f);
    float oy = max(qy, 0.0f);
    return sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0.0f) - rr;
}

static inline float squircle(float cx, float cy, float hw, float hh, float n,
                             float px, float py) {
    float ax = fabs(px - cx) / hw;
    float ay = fabs(py - cy) / hh;
    float f = pow(pow(ax, n) + pow(ay, n), 1.0f / n);
    float ex = n * pow(ax, n - 1.0f) / hw;
    float ey = n * pow(ay, n - 1.0f) / hh;
    float g = sqrt(ex * ex + ey * ey);
    float inr = min(hw, hh);
    if (g < 1e-9f) return -inr;
    return max((f - 1.0f) / g, -inr);
}

static inline float union_d(constant S &s, float px, float py) {
    float da = round_box(s.ax + s.aw * 0.5f, s.ay + s.ah * 0.5f,
                         s.aw * 0.5f, s.ah * 0.5f, s.radius, px, py);
    float bhw = s.ubw * 0.5f;
    float bhh = s.ubh * 0.5f;
    float db = round_box(s.ubx + bhw, s.uby + bhh, bhw, bhh, min(bhw, bhh), px, py);
    float k = s.uk;
    float hm = sat(0.5f + 0.5f * (db - da) / k);
    return mix(db, da, hm) - k * hm * (1.0f - hm);
}

// The panel's own outline (render/glass.zag `outline`, distance only).
static inline float cast_d(constant S &s, float px, float py) {
    if (s.uk > 0.0f) return union_d(s, px, py);
    if (s.radius > 0.0f) return round_box(s.cx, s.cy, s.hw, s.hh, s.radius, px, py);
    return squircle(s.cx, s.cy, s.hw, s.hh, s.expn, px, py);
}

// render/glass.zag `shadow_dist`.
static inline float lobe_d(constant S &s, float px, float py, float ox, float oy) {
    if (s.uk > 0.0f) return union_d(s, px - ox, py - oy);
    return round_box(s.cx + ox, s.cy + oy, s.hw, s.hh, s.rr, px, py);
}

static inline float soft_pos(float d, float w) {
    if (d >= w) return d;
    if (d <= -w) return 0.0f;
    float t = d + w;
    return t * t / (4.0f * w);
}

kernel void shadow(device float *out [[buffer(0)]],
                   constant S &s [[buffer(1)]],
                   uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= s.bw || y >= s.bh) return;
    float px = float(s.bx + x) + 0.5f;
    float py = float(s.by + y) + 0.5f;
    int i = y * s.bw + x;
    float mask = s.scrim > 0.5f ? 1.0f : sat(0.5f + cast_d(s, px, py));
    if (mask <= 0.0f) {
        out[i] = 0.0f;
        return;
    }
    float da = soft_pos(lobe_d(s, px, py, s.dx, s.dy), s.amb_r * 0.25f);
    float dc = soft_pos(lobe_d(s, px, py, s.dx * 0.4f, s.dy * 0.4f), s.con_r * 0.5f);
    float ta = sat(1.0f - da / (s.amb_r * 1.9f));
    float tc = sat(1.0f - dc / (s.con_r * 1.1f));
    float amb = s.amb_a * ta * ta * ta * ta;
    float con = s.con_a * tc * tc * tc;
    out[i] = sat(amb + con) * mask;
}
