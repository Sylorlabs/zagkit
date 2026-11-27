// render/metal/encode.metal — tone map + sRGB encode, on the GPU.
//
// The last per-pixel CPU pass in the frame: read the linear HDR framebuffer,
// apply the PBR-Neutral tone map, encode to sRGB, pack RGB8. 167 ms on the CPU
// for 1100x720; here it is one dispatch plus a 2.4 MB download.
//
// The framebuffer is f64 on the host. MSL has no double on Apple GPUs, so each
// value crosses as its two 32-bit halves and is reconstructed as f32 in here —
// 29 significant bits of mantissa are dropped, which is far below one 8-bit
// code after tone mapping and sRGB encoding.

#include <metal_stdlib>
using namespace metal;

struct E {
    int w;
    int h;
};

static inline float from_f64_bits(uint lo, uint hi) {
    uint sign = (hi >> 31) & 1u;
    uint e64 = (hi >> 20) & 0x7FFu;
    if (e64 == 0u) { return sign == 1u ? -0.0f : 0.0f; }
    int e32 = int(e64) - 1023 + 127;
    if (e32 <= 0) { return sign == 1u ? -0.0f : 0.0f; }
    if (e32 >= 255) { e32 = 254; }
    uint mant = ((hi & 0xFFFFFu) << 3) | ((lo >> 29) & 0x7u);
    return as_type<float>((sign << 31) | (uint(e32) << 23) | mant);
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

kernel void encode(device const uint *src [[buffer(0)]],
                   device uchar *dst [[buffer(1)]],
                   constant E &e [[buffer(2)]],
                   uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= e.w || y >= e.h) return;
    int i = y * e.w + x;
    // Each pixel is three f64 = six u32 words.
    int b = i * 6;
    float3 c = float3(from_f64_bits(src[b + 0], src[b + 1]),
                      from_f64_bits(src[b + 2], src[b + 3]),
                      from_f64_bits(src[b + 4], src[b + 5]));
    float3 m = tonemap(c);
    uint r = uint(clamp(srgb(m.x) * 255.0f + 0.5f, 0.0f, 255.0f));
    uint g = uint(clamp(srgb(m.y) * 255.0f + 0.5f, 0.0f, 255.0f));
    uint bl = uint(clamp(srgb(m.z) * 255.0f + 0.5f, 0.0f, 255.0f));
    // RGB8 out, not RGBA8: the caller wants three bytes per pixel, and writing
    // them here means the host downloads the result with one copy instead of
    // unpacking 792000 pixels one at a time.
    int o = i * 3;
    dst[o] = uchar(r);
    dst[o + 1] = uchar(g);
    dst[o + 2] = uchar(bl);
}
