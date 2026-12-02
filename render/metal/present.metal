// render/metal/present.metal — encode the GPU framebuffer straight into a
// drawable's texture.
//
// This is the window's last pass. `encode_fbg_rgba` (compose.metal) writes the
// same bytes into a buffer that the host then copied and wrapped in a CGImage;
// this one writes the CAMetalLayer drawable itself, so a frame never leaves the
// GPU.
//
// It is NOT a standalone library. The host compiles it appended to compose.metal
// (render/present.zag does the concatenation), so `tonemap`, `srgb` and `EG` are
// the very same definitions the buffer encode uses, and anything the encode
// gains — the dither, `enc_q` — has one home.

#include <metal_stdlib>
using namespace metal;

// Linear framebuffer pixel -> the 8-bit code the drawable stores. This is the
// same `enc_q` (dither included) the buffer encode uses, so the window shows the
// bytes the PNG and the CPU path hold. The texture is BGRA8Unorm, so code/255
// converts back to exactly that code and the write only swaps channel order.
static inline float3 present_encode(float3 lin, int x, int y) {
    float3 m = tonemap(lin);
    return float3(float(enc_q(srgb(m.x), x, y, 0)),
                  float(enc_q(srgb(m.y), x, y, 1)),
                  float(enc_q(srgb(m.z), x, y, 2))) / 255.0f;
}

kernel void present_fbg(device const float *fb [[buffer(0)]],
                        constant EG &e [[buffer(2)]],
                        texture2d<float, access::write> dst [[texture(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
    int x = int(gid.x);
    int y = int(gid.y);
    if (x >= int(e.w) || y >= int(e.h)) return;
    int s = (y * int(e.w) + x) * 3;
    float3 c = present_encode(float3(fb[s], fb[s + 1], fb[s + 2]), x, y);
    dst.write(float4(c, 1.0f), uint2(gid.x, gid.y));
}
