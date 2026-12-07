// render/metal/hist.metal — luminance histograms of text boxes, on the encoded frame.
//
// The window host measures how legible a text run is on the composited frame:
// the contrast of its ink against its backdrop, read from the percentiles of the
// luminance histogram of the run's cap band (zk/audit.zag `box_contrast_p`).
// Reading the frame back and walking the band on the host costs several
// milliseconds (the readback of the whole frame, then ~10 ns per pixel); here
// each box is one threadgroup that encodes its own pixels exactly as the encode
// kernel does (tone map, sRGB, the same dither), takes the encoded bytes'
// linear luminance and counts them into the same 512 bins:
//
//     bin = floor(sqrt(saturate(0.2126 r + 0.7152 g + 0.0722 b)) * 511 + 0.5)
//
// with r, g, b the sRGB-decoded bytes. Pixels outside the frame count in bin 0
// (what the host's `lum_at` returns there). The host does the percentiles.
//
// The encode functions are copies of render/metal/compose.metal's (a library of
// its own, so a mistake here can only disable this kernel): keep them in step.
// The luminance is float where the host's is double, so a pixel within ~1e-7 of
// a bin edge can land one bin over; the host path (zk/audit.zag, from the bytes)
// remains the reference and the fallback.

#include <metal_stdlib>
using namespace metal;

struct EG {
    float w;
    float h;
};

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

static inline uint enc_q(float s, int x, int y, int c) {
    float q = floor(s * 255.0f + 0.5f + enc_dither(x, y, c));
    return uint(clamp(q, 0.0f, 255.0f));
}

// sRGB byte to linear light (the audit's `dec`).
static inline float lin_byte(uint b) {
    float c = float(b) / 255.0f;
    if (c <= 0.04045f) { return c / 12.92f; }
    return pow((c + 0.055f) / 1.055f, 2.4f);
}

// One threadgroup (256 threads) per box. boxes: x0 y0 x1 y1 as int, per box;
// out: 512 uint bins per box.
kernel void text_hist(device const float *fb [[buffer(0)]],
                      device uint *out [[buffer(1)]],
                      constant EG &e [[buffer(2)]],
                      device const int *boxes [[buffer(3)]],
                      uint2 tgp [[threadgroup_position_in_grid]],
                      uint2 tix [[thread_position_in_threadgroup]]) {
    threadgroup atomic_uint h[512];
    uint t = tix.x;
    for (uint i = t; i < 512u; i += 256u) {
        atomic_store_explicit(&h[i], 0u, memory_order_relaxed);
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);
    int b = int(tgp.x) * 4;
    int x0 = boxes[b];
    int y0 = boxes[b + 1];
    int x1 = boxes[b + 2];
    int y1 = boxes[b + 3];
    int bw = x1 - x0;
    int bh = y1 - y0;
    int n = 0;
    if (bw > 0 && bh > 0) { n = bw * bh; }
    int fw = int(e.w);
    int fh = int(e.h);
    for (int p = int(t); p < n; p += 256) {
        int row = p / bw;
        int y = y0 + row;
        int x = x0 + (p - row * bw);
        int bi = 0;
        if (x >= 0 && y >= 0 && x < fw && y < fh) {
            int s = (y * fw + x) * 3;
            float3 m = tonemap(float3(fb[s], fb[s + 1], fb[s + 2]));
            float lr = lin_byte(enc_q(srgb(m.x), x, y, 0));
            float lg = lin_byte(enc_q(srgb(m.y), x, y, 1));
            float lb = lin_byte(enc_q(srgb(m.z), x, y, 2));
            float l = clamp(0.2126f * lr + 0.7152f * lg + 0.0722f * lb, 0.0f, 1.0f);
            bi = int(sqrt(l) * 511.0f + 0.5f);
        }
        atomic_fetch_add_explicit(&h[bi], 1u, memory_order_relaxed);
    }
    threadgroup_barrier(mem_flags::mem_threadgroup);
    for (uint i = t; i < 512u; i += 256u) {
        out[tgp.x * 512u + i] = atomic_load_explicit(&h[i], memory_order_relaxed);
    }
}
