// render/metal/image.metal — draw a pre-sized image texture into the linear
// f32 framebuffer.
//
// The texture is exactly the box it fills, one texel per device pixel, so this
// kernel never filters: it fetches a texel, scales it by the rounded-box
// coverage (the same distance-field edge render/draw.zag's fill_box uses),
// and composites it source-over in premultiplied linear light:
//
//     dst = dst * (1 - a) + c
//
// A texel is four little-endian 16-bit unorm lanes (r, g, b, a), colour already
// premultiplied and linear (render/image.zag does the sRGB decode, premultiply
// and resample on the CPU once per size). A tinted draw replaces the colour
// with `tint * a`, which is how a monochrome mark takes the text colour.
//
// The parameter block is all float, like every other kernel here. Texel
// offsets are below 2^24 so they survive the float. The layout is mirrored by
// `image_params` in render/image_gpu.zag.

#include <metal_stdlib>
using namespace metal;

struct IP {
    float ox;     // dispatch origin (device px)
    float oy;
    float bw;     // dispatch size (the box clipped to the frame and the clip rect)
    float bh;
    float fw;     // frame size
    float fh;
    float x;      // box (device px); x, y are whole pixels
    float y;
    float w;
    float h;
    float r;      // corner radius (device px)
    float tr;     // tint colour (linear)
    float tg;
    float tb;
    float tmix;   // 0 image colours, 1 tint * alpha
    float a;      // draw alpha
    float off;    // first texel in the blob
    float tw;     // texture size (== w, h)
    float th;
};

kernel void image(device float *fb [[buffer(0)]],
                  constant IP &p [[buffer(1)]],
                  device const ushort *tex [[buffer(2)]],
                  uint2 gid [[thread_position_in_grid]]) {
    if (int(gid.x) >= int(p.bw) || int(gid.y) >= int(p.bh)) return;
    int px = int(p.ox) + int(gid.x);
    int py = int(p.oy) + int(gid.y);
    if (px < 0 || py < 0 || px >= int(p.fw) || py >= int(p.fh)) return;
    int tx = px - int(p.x);
    int ty = py - int(p.y);
    int tw = int(p.tw);
    int th = int(p.th);
    if (tx < 0 || ty < 0 || tx >= tw || ty >= th) return;

    // Rounded-box coverage, as render/draw.zag sdf_box.
    float hw = p.w * 0.5f;
    float hh = p.h * 0.5f;
    float rr = clamp(p.r, 0.0f, min(hw, hh));
    float qx = fabs(float(px) + 0.5f - (p.x + hw)) - (hw - rr);
    float qy = fabs(float(py) + 0.5f - (p.y + hh)) - (hh - rr);
    float ox = max(qx, 0.0f);
    float oy = max(qy, 0.0f);
    float sd = sqrt(ox * ox + oy * oy) + min(max(qx, qy), 0.0f) - rr;
    float cov = clamp(0.5f - sd, 0.0f, 1.0f);
    if (cov <= 0.0f) return;

    uint t = (uint(p.off) + uint(ty * tw + tx)) * 4u;
    float4 c = float4(float(tex[t]), float(tex[t + 1]), float(tex[t + 2]), float(tex[t + 3])) / 65535.0f;
    float k = cov * p.a;
    float3 col = mix(c.xyz, float3(p.tr, p.tg, p.tb) * c.w, p.tmix) * k;
    float al = c.w * k;
    int i = (py * int(p.fw) + px) * 3;
    float ia = 1.0f - al;
    fb[i] = fb[i] * ia + col.x;
    fb[i + 1] = fb[i + 1] * ia + col.y;
    fb[i + 2] = fb[i + 2] * ia + col.z;
}
