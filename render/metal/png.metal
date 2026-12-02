// render/metal/png.metal — the PNG byte stream, built on the GPU.
//
// render/png.zag already writes dependency-free PNGs: 8-bit RGB, filter 0, and
// a zlib stream made of DEFLATE *stored* blocks (no entropy coder). That is byte
// exact and needs no zlib — but it costs ~330 ms for a 1100x720 frame, because
// the CRC-32 is bit-wise over 2.4 M bytes and the Adler-32 walks them again,
// both one byte at a time on one core.
//
// These kernels do the per-byte work in parallel:
//
//   png_pack   — scatter the framebuffer's RGB into the stored-block stream
//   png_blocks — write the zlib header and each block's LEN/NLEN header
//   png_adler  — Adler-32 in two moments per block (S1, S·b), combined on the host
//   png_crc    — CRC-32 per block, combined on the host with zlib's crc32_combine
//
// The reductions are split rather than sequential because both checksums are
// linear: Adler-32 is fully described by sum(b) and sum(i·b) over a segment, and
// CRC-32 combines with crc32_combine. A few hundred block partials then fold on
// the host in microseconds.
//
// The output layout is identical to render/png.zag's, so the two encoders must
// produce byte-identical files (tests/w5_png.zag checks that).

#include <metal_stdlib>
using namespace metal;

// Absolute file offset of raw byte `raw`: the two zlib header bytes, then each
// 65535-byte block contributes five header bytes *before* its data, so the shift
// is 5*(block+1) — five for the current block plus five for each earlier one.
static inline uint map_off(uint raw, uint z0) {
    return z0 + 7u + raw + 5u * (raw / 65535u);
}

struct Pk {
    uint w;
    uint h;
    uint stride;   // 1 + w*3 (filter byte + row)
    uint z0;       // file offset of the zlib stream
};

kernel void png_pack(device uchar *dst [[buffer(0)]],
                     device const uchar *src [[buffer(1)]],
                     constant Pk &p [[buffer(2)]],
                     uint2 gid [[thread_position_in_grid]]) {
    uint x = gid.x;
    uint y = gid.y;
    if (x >= p.w || y >= p.h) return;
    uint rowraw = y * p.stride;
    uint raw = rowraw + 1u + x * 3u;
    uint si = (y * p.w + x) * 3u;
    dst[map_off(raw, p.z0)] = src[si];
    dst[map_off(raw + 1u, p.z0)] = src[si + 1u];
    dst[map_off(raw + 2u, p.z0)] = src[si + 2u];
    if (x == 0u) {
        dst[map_off(rowraw, p.z0)] = 0u;   // filter: none
    }
}

struct Zh {
    uint nblocks;
    uint raw_len;
    uint z0;
};

// The zlib header and the DEFLATE stored-block headers. Block b covers raw bytes
// [b*65535, …) and its five header bytes sit immediately before them.
kernel void png_blocks(device uchar *dst [[buffer(0)]],
                       constant Zh &p [[buffer(1)]],
                       uint gid [[thread_position_in_grid]]) {
    if (gid >= p.nblocks) return;
    uint start = gid * 65535u;
    uint remain = p.raw_len - start;
    uint n = remain < 65535u ? remain : 65535u;
    uint last = (start + n >= p.raw_len) ? 1u : 0u;
    uint off = p.z0 + 2u + start + 5u * gid;
    dst[off] = uchar(last);          // BFINAL | BTYPE=00
    dst[off + 1] = uchar(n & 255u);
    dst[off + 2] = uchar((n >> 8) & 255u);
    uint nl = (~n) & 65535u;
    dst[off + 3] = uchar(nl & 255u);
    dst[off + 4] = uchar((nl >> 8) & 255u);
    if (gid == 0u) {
        dst[p.z0] = 0x78u;
        dst[p.z0 + 1] = 0x01u;
    }
}

struct Ad {
    uint nblocks;
    uint raw_len;
    uint z0;
    uint chunk;
};

// Adler-32 partials for one block: sum(b) and sum(local i · b).
kernel void png_adler(device const uchar *src [[buffer(0)]],
                      device ulong *parts [[buffer(1)]],
                      constant Ad &p [[buffer(2)]],
                      uint gid [[thread_position_in_grid]]) {
    if (gid >= p.nblocks) return;
    uint start = gid * p.chunk;
    if (start >= p.raw_len) return;
    uint n = p.raw_len - start;
    if (n > p.chunk) n = p.chunk;
    // The raw→file offset shift is advanced rather than recomputed: `map_off`
    // carries a division, and one division per byte in a 2.4 MB walk showed up
    // as milliseconds on its own.
    uint blk = start / 65535u;
    uint inblk = start - blk * 65535u;
    uint off = p.z0 + 7u + start + 5u * blk;
    ulong s1 = 0;
    ulong s2 = 0;
    uint i = 0;
    while (i < n) {
        if (inblk == 65535u) { inblk = 0u; off = off + 5u; }
        uint b = uint(src[off]);
        s1 = s1 + ulong(b);
        s2 = s2 + ulong(b) * ulong(i);
        off = off + 1u;
        inblk = inblk + 1u;
        i = i + 1;
    }
    parts[gid * 2u] = s1;
    parts[gid * 2u + 1u] = s2;
}

// ── CRC-32, in parallel across blocks ──────────────────────────────────────
//
// The reflected CRC register is LINEAR over GF(2): running a byte string S from
// a starting register r gives  M_n(r) ^ R(S),  where R(S) is the register after
// S starting from zero and M_n advances a register over n zero bits. That
// identity is what makes a parallel CRC exact: each block computes only R(its
// own bytes) — table-driven, in one thread per block — and one thread folds the
// partials with M_n for the block length, which every block shares.
//
// M_n is "multiply by x^n modulo the (non-reflected) polynomial", so it lives in
// a single 32-bit field element rather than a 32x32 matrix. The first version of
// this fold used the matrix form (zlib's crc32_combine shape) and measured 10 ms
// of a 20 ms PNG: 32-element arrays in thread-local memory on one GPU lane. The
// field form is the same operator in one register.
//
// Before that, this was one thread walking all 2.4 MB bit by bit: exact, and 187
// ms of a 193 ms PNG.
//
// The reflected register r corresponds to the non-reflected one rev32(r); the
// two forms are checked against each other in tests/w5_png.zag, which compares
// whole files byte for byte against render/png.zag's independent bitwise CRC.

// One zero bit through the reflected register (poly 0xEDB88320).
static inline uint crc_bit_step(uint x) {
    return (x >> 1) ^ ((x & 1u) != 0u ? 0xEDB88320u : 0u);
}

// a * b modulo 0x04C11DB7, over GF(2).
static inline uint gf_mul(uint a, uint b) {
    uint r = 0u;
    for (uint i = 0; i < 32u; i++) {
        if ((a & 1u) != 0u) { r = r ^ b; }
        a = a >> 1u;
        b = (b << 1u) ^ (((b & 0x80000000u) != 0u) ? 0x04C11DB7u : 0u);
    }
    return r;
}

// x^n modulo 0x04C11DB7, by square and multiply.
static inline uint gf_x_pow(uint n) {
    uint z = 1u;
    uint base = 2u;
    uint k = n;
    while (k != 0u) {
        if ((k & 1u) != 0u) { z = gf_mul(z, base); }
        k = k >> 1u;
        if (k != 0u) { base = gf_mul(base, base); }
    }
    return z;
}

static inline uint rev32(uint x) {
    uint v = x;
    v = ((v & 0x55555555u) << 1u) | ((v >> 1u) & 0x55555555u);
    v = ((v & 0x33333333u) << 2u) | ((v >> 2u) & 0x33333333u);
    v = ((v & 0x0F0F0F0Fu) << 4u) | ((v >> 4u) & 0x0F0F0F0Fu);
    v = ((v & 0x00FF00FFu) << 8u) | ((v >> 8u) & 0x00FF00FFu);
    return (v << 16u) | (v >> 16u);
}

// Advance a reflected register over `bits` zero bits.
static inline uint crc_advance(uint reg, uint bits) {
    if (bits == 0u) { return reg; }
    return rev32(gf_mul(rev32(reg), gf_x_pow(bits)));
}

// Fold the Adler-32 partials and write the four bytes into the stream. Doing it
// here rather than on the host is what lets the whole PNG be one dispatch
// session: the CRC that follows covers those bytes.
struct Af {
    uint nblocks;
    uint chunk;
    uint raw_len;
    uint at;       // file offset of the Adler-32
};

kernel void png_adlerfold(device const ulong *parts [[buffer(0)]],
                          device uchar *dst [[buffer(1)]],
                          constant Af &p [[buffer(2)]],
                          uint gid [[thread_position_in_grid]]) {
    if (gid != 0u) return;
    ulong s1 = 0;
    ulong s2 = 0;
    uint i = 0;
    while (i < p.nblocks) {
        ulong start = ulong(i) * ulong(p.chunk);
        ulong a = parts[i * 2u];
        ulong b = parts[i * 2u + 1u];
        s1 = s1 + a;
        s2 = s2 + start * a + b;
        i = i + 1u;
    }
    ulong n = ulong(p.raw_len);
    ulong a_fin = (1ul + s1) % 65521ul;
    ulong b_fin = (n + n * s1 - s2) % 65521ul;
    uint adler = uint((b_fin << 16u) | a_fin);
    dst[p.at] = uchar((adler >> 24u) & 255u);
    dst[p.at + 1u] = uchar((adler >> 16u) & 255u);
    dst[p.at + 2u] = uchar((adler >> 8u) & 255u);
    dst[p.at + 3u] = uchar(adler & 255u);
}

struct Cb {
    uint from;     // first file offset of the whole range
    uint to;       // exclusive end of the range
    uint chunk;    // bytes per block
};

// R(block): the register after this block's bytes, starting from zero.
//
// The 256-entry table arrives in a buffer rather than being rebuilt per thread:
// in thread-local memory it is device-memory traffic on every byte, which
// measured slower than the bitwise loop it was meant to replace.
kernel void png_crcblock(device const uchar *src [[buffer(0)]],
                         device ulong *parts [[buffer(1)]],
                         constant Cb &p [[buffer(2)]],
                         device const uint *tab [[buffer(3)]],
                         uint gid [[thread_position_in_grid]]) {
    uint start = p.from + gid * p.chunk;
    if (start >= p.to) return;
    uint n = p.to - start;
    if (n > p.chunk) n = p.chunk;
    uint r = 0u;
    uint i = 0u;
    while (i < n) {
        r = (r >> 8u) ^ tab[(r ^ uint(src[start + i])) & 255u];
        i = i + 1u;
    }
    parts[gid] = ulong(r);
}

struct Cf {
    uint nblocks;
    uint chunk;
    uint total;    // bytes in the whole range
    uint at;       // file offset of the CRC
};

// Fold the block partials into the finished CRC-32, one thread: zlib's shape,
// initial register all ones, final inversion applied here.
kernel void png_crcfold(device ulong *parts [[buffer(0)]],
                        device uchar *dst [[buffer(1)]],
                        constant Cf &p [[buffer(2)]],
                        uint gid [[thread_position_in_grid]]) {
    if (gid != 0u) return;
    uint chunk_bits = p.chunk * 8u;
    uint zc = gf_x_pow(chunk_bits);
    uint acc = uint(parts[0]);
    uint i = 1u;
    while (i < p.nblocks) {
        uint len_i = p.total - i * p.chunk;
        if (len_i >= p.chunk) {
            // Every block but the last is `chunk` long, so its operator is shared.
            acc = rev32(gf_mul(rev32(acc), zc)) ^ uint(parts[i]);
        } else {
            acc = crc_advance(acc, len_i * 8u) ^ uint(parts[i]);
        }
        i = i + 1u;
    }
    uint reg = crc_advance(0xFFFFFFFFu, p.total * 8u) ^ acc;
    uint crc = reg ^ 0xFFFFFFFFu;
    dst[p.at] = uchar((crc >> 24u) & 255u);
    dst[p.at + 1u] = uchar((crc >> 16u) & 255u);
    dst[p.at + 2u] = uchar((crc >> 8u) & 255u);
    dst[p.at + 3u] = uchar(crc & 255u);
}
