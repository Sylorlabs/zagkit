// render/metal/blur.metal — separable Gaussian blur, one axis per dispatch.
//
// This matches render/hdr.zag's `fb_blur` term for term: sigma = blur / 2,
// taps out to `radius` = ceil(3 sigma), edge clamping, and weights built by the
// same incremental recurrence w(i) = a^(i*i), a = exp(-1 / (2 sigma^2)),
// normalised by their own sum. Two dispatches (horizontal, then vertical) make
// the whole blur; the old three-pass integer box is gone.
//
// Why not the linear-sampling trick (pairs of taps folded into one bilinear
// fetch)? It halves fetches only through a texture sampler; this backdrop is a
// plain buffer sampled by hand, where a bilinear tap is still two loads.

#include <metal_stdlib>
using namespace metal;

// Field order mirrored by `blur_params_fill` in render/gpu_glass.zag.
struct B {
    int w;       // width of the image this dispatch WRITES
    int h;       // height
    float sigma; // Gaussian sigma, pixels (modes 0 and 1)
    int dir;     // 0 horizontal, 1 vertical, 2 box downsample, 3 bilinear upsample
    int radius;  // taps each side: ceil(3 sigma) (modes 0 and 1)
    int sw;      // source width (modes 2 and 3)
    int sh;      // source height
    int f;       // downsample factor (modes 2 and 3)
};

static inline float3 px(device const float *img, int x, int y, int w, int h) {
    int xx = clamp(x, 0, w - 1);
    int yy = clamp(y, 0, h - 1);
    int o = (yy * w + xx) * 3;
    return float3(img[o], img[o + 1], img[o + 2]);
}

kernel void blur(device const float *src [[buffer(0)]],
                 device float *dst [[buffer(1)]],
                 constant B &b [[buffer(2)]],
                 uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= b.w || y >= b.h) return;
    int o = (y * b.w + x) * 3;

    // Reduced-resolution blur (render/hdr.zag `blur_down` / `blur_up`, same
    // order of operations): a box mean of an f x f block, and a bilinear
    // upsample with pixel centres aligned.
    if (b.dir == 2) {
        float3 s = float3(0.0f);
        for (int j = 0; j < b.f; j = j + 1) {
            for (int i = 0; i < b.f; i = i + 1) {
                s = s + px(src, x * b.f + i, y * b.f + j, b.sw, b.sh);
            }
        }
        s = s * (1.0f / float(b.f * b.f));
        dst[o] = s.x;
        dst[o + 1] = s.y;
        dst[o + 2] = s.z;
        return;
    }
    if (b.dir == 3) {
        float rf = 1.0f / float(b.f);
        float u = (float(x) + 0.5f) * rf - 0.5f;
        float v = (float(y) + 0.5f) * rf - 0.5f;
        int x0 = int(floor(u));
        int y0 = int(floor(v));
        float tx = u - float(x0);
        float ty = v - float(y0);
        float3 c00 = px(src, x0, y0, b.sw, b.sh);
        float3 c10 = px(src, x0 + 1, y0, b.sw, b.sh);
        float3 c01 = px(src, x0, y0 + 1, b.sw, b.sh);
        float3 c11 = px(src, x0 + 1, y0 + 1, b.sw, b.sh);
        float3 a0 = c00 + (c10 - c00) * tx;
        float3 a1 = c01 + (c11 - c01) * tx;
        float3 r = a0 + (a1 - a0) * ty;
        dst[o] = r.x;
        dst[o + 1] = r.y;
        dst[o + 2] = r.z;
        return;
    }

    float a = exp(-0.5f / (b.sigma * b.sigma));
    float w = 1.0f;
    float g = a;
    float wsum = 1.0f;
    float3 sum = px(src, x, y, b.w, b.h);
    int dx = b.dir == 0 ? 1 : 0;
    int dy = 1 - dx;
    for (int i = 1; i <= b.radius; i = i + 1) {
        w = w * g;
        g = g * a * a;
        float3 l = px(src, x - i * dx, y - i * dy, b.w, b.h);
        float3 r = px(src, x + i * dx, y + i * dy, b.w, b.h);
        sum = sum + w * (l + r);
        wsum = wsum + 2.0f * w;
    }
    float inv = 1.0f / wsum;
    dst[o] = sum.x * inv;
    dst[o + 1] = sum.y * inv;
    dst[o + 2] = sum.z * inv;
}
