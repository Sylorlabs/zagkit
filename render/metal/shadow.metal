// render/metal/shadow.metal — a soft analytic drop shadow, one pass.
//
// The CPU shadow (render/glass.zag's `shadow`) walks the disc per pixel of its
// bounding box; for the hero panel that is ~290k pixels and about 230 ms, the
// largest single CPU term in the frame. It is the same pure per-pixel function
// as the material, so it belongs here.
//
// It matches the CPU version term for term: an exact rounded-box distance (a
// shadow must reach zero at its own reach, and the squircle's near-field
// approximation saturates when far outside), plus an ambient and a contact
// falloff. Any difference here would show as a different shadow, not a smoother
// one.

#include <metal_stdlib>
using namespace metal;

struct S {
    int   bx;         // shadow box origin x
    int   by;         // shadow box origin y
    int   bw;         // shadow box width
    int   bh;         // shadow box height
    float cx;         // shape centre x (offset applied)
    float cy;         // shape centre y (offset applied)
    float hw;         // shape half width
    float hh;         // shape half height
    float rr;         // corner radius
    float amb_r;      // ambient falloff distance
    float amb_a;      // ambient opacity
    float con_r;      // contact falloff distance
    float con_a;      // contact opacity
};

static inline float sat(float v) { return clamp(v, 0.0f, 1.0f); }

// Exact rounded-box distance, matching render/sdf.zag's round_box.
static inline float round_box(float cx, float cy, float hw, float hh, float rr,
                              float px, float py) {
    float qx = fabs(px - cx) - (hw - rr);
    float qy = fabs(py - cy) - (hh - rr);
    float ox = max(qx, 0.0f);
    float oy = max(qy, 0.0f);
    return sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0.0f) - rr;
}

kernel void shadow(device float *out [[buffer(0)]],
                   constant S &s [[buffer(1)]],
                   uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= s.bw || y >= s.bh) return;
    float px = float(s.bx + x) + 0.5f;
    float py = float(s.by + y) + 0.5f;
    float d = round_box(s.cx, s.cy, s.hw, s.hh, s.rr, px, py);
    int i = y * s.bw + x;
    if (d <= 0.0f) {
        // Inside the shape: the panel paints over this, and a shadow here would
        // be refracted by the glass. Left at zero exactly as the CPU does.
        out[i] = 0.0f;
        return;
    }
    float ta = sat(1.0f - d / (s.amb_r * 1.9f));
    float tc = sat(1.0f - d / (s.con_r * 1.1f));
    float amb = s.amb_a * ta * ta * ta * ta;
    float con = s.con_a * tc * tc * tc;
    out[i] = sat(amb + con);
}
