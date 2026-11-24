// render/metal/blur.metal — separable box blur, one axis per dispatch.
//
// This deliberately matches render/hdr.zag's `fb_blur`: three passes of a
// normalised box of radius r = round(sigma * 0.5), with edge clamping. A true
// Gaussian looked almost right but differed by ~7% on the worst pixel at panel
// edges, which the A/B fixture caught. Matching the reference exactly means the
// two paths are interchangeable rather than merely similar.
//
// Run it three times per axis, alternating src/dst (or ping-pong buffers).

#include <metal_stdlib>
using namespace metal;

// Field order mirrored by `blur_params_fill` in render/gpu_glass.zag.
struct B {
    int w;       // width
    int h;       // height
    float sigma; // sigma (unused by the box; kept for the shared param block)
    int dir;     // 0 horizontal, 1 vertical
    int radius;  // box radius in pixels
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

    float3 sum = float3(0.0f);
    for (int i = -b.radius; i <= b.radius; i = i + 1) {
        int sx = x;
        int sy = y;
        if (b.dir == 0) { sx = x + i; } else { sy = y + i; }
        sum = sum + px(src, sx, sy, b.w, b.h);
    }
    float inv = 1.0f / float(2 * b.radius + 1);
    int o = (y * b.w + x) * 3;
    dst[o] = sum.x * inv;
    dst[o + 1] = sum.y * inv;
    dst[o + 2] = sum.z * inv;
}
