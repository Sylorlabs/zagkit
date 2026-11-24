#!/usr/bin/env python3
# Generates tests/fixtures/*.png (+ .rgba expected output) for t_png.zag.
# Pure stdlib; deterministic (fixed zlib level, fixed pixel patterns).
import zlib, struct, os

def chunk(ty, data):
    return struct.pack(">I", len(data)) + ty + data + struct.pack(">I", zlib.crc32(ty + data) & 0xFFFFFFFF)

def png(w, h, depth, color, raw_rows, plte=None, trns=None, inter=0, filters=None):
    sig = b"\x89PNG\r\n\x1a\n"
    ihdr = chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, depth, color, 0, 0, inter))
    out = sig + ihdr
    if plte is not None: out += chunk(b"PLTE", plte)
    if trns is not None: out += chunk(b"tRNS", trns)
    out += chunk(b"IDAT", zlib.compress(raw_rows, 9))
    out += chunk(b"IEND", b"")
    return out

def px(i, w):
    # deterministic colorful-ish pattern
    x, y = i % w, i // w
    return ((x * 37 + y * 11) & 255, (x * 13 + y * 53) & 255, (x * 71 + y * 29) & 255)

def rows_filtered(w, h, bpp, channels, gen, filt):
    """gen(x)->tuple of channel bytes; returns filtered scanline bytes"""
    prev = [0] * (w * bpp)
    out = bytearray()
    for y in range(h):
        row = []
        for x in range(w):
            row += list(gen(x, y))
        out.append(filt)
        for i, v in enumerate(row):
            a = row[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if filt == 0: r = v
            elif filt == 1: r = (v - a) & 255
            elif filt == 2: r = (v - b) & 255
            elif filt == 3: r = (v - (a + b) // 2) & 255
            else:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                r = (v - pr) & 255
            out.append(r)
        prev = row
    return bytes(out)

def expected_rgba(w, h, gen):
    return struct.pack(">II", w, h) + bytes(b for y in range(h) for x in range(w) for b in gen(x, y))

W, H = 11, 7
os.makedirs("tests/fixtures", exist_ok=True)
def save(name, data, rgba=None):
    open(f"tests/fixtures/{name}", "wb").write(data)
    if rgba is not None: open(f"tests/fixtures/{name}.rgba", "wb").write(rgba)

# --- color types ---
save("rgb.png", png(W, H, 8, 2, rows_filtered(W, H, 3, 3, lambda x,y: px(y*W+x, W), 0)),
     expected_rgba(W, H, lambda x,y: (*px(y*W+x, W), 255)))
save("rgba.png", png(W, H, 8, 6, rows_filtered(W, H, 4, 4, lambda x,y: (*px(y*W+x, W), (x*23+y*17)&255), 0)),
     expected_rgba(W, H, lambda x,y: (*px(y*W+x, W), (x*23+y*17)&255)))
save("gray.png", png(W, H, 8, 0, rows_filtered(W, H, 1, 1, lambda x,y: ((x*31+y*19)&255,), 0)),
     expected_rgba(W, H, lambda x,y: ((v:=(x*31+y*19)&255), v, v, 255)))
save("gray_alpha.png", png(W, H, 8, 4, rows_filtered(W, H, 2, 2, lambda x,y: ((x*31+y*19)&255, (x*7+y*43)&255), 0)),
     expected_rgba(W, H, lambda x,y: ((v:=(x*31+y*19)&255), v, v, (x*7+y*43)&255)))
pal = bytes(b for i in range(16) for b in (i*17 & 255, (255-i*13) & 255, i*29 & 255))
trns = bytes((255 - i*16) & 255 for i in range(16))
save("palette.png", png(W, H, 8, 3, rows_filtered(W, H, 1, 1, lambda x,y: ((x+y)%16,), 0), plte=pal, trns=trns),
     expected_rgba(W, H, lambda x,y: (lambda i: (pal[i*3], pal[i*3+1], pal[i*3+2], trns[i]))((x+y)%16)))
# palette without tRNS
save("palette_opaque.png", png(W, H, 8, 3, rows_filtered(W, H, 1, 1, lambda x,y: ((x+y)%16,), 0), plte=pal),
     expected_rgba(W, H, lambda x,y: (lambda i: (pal[i*3], pal[i*3+1], pal[i*3+2], 255))((x+y)%16)))

# --- one RGB file per filter ---
for f in range(5):
    save(f"filter{f}.png", png(W, H, 8, 2, rows_filtered(W, H, 3, 3, lambda x,y: px(y*W+x, W), f)),
         expected_rgba(W, H, lambda x,y: (*px(y*W+x, W), 255)))

# --- failures ---
good = png(W, H, 8, 2, rows_filtered(W, H, 3, 3, lambda x,y: px(y*W+x, W), 0))
bad = bytearray(good); bad[40] ^= 0xFF   # corrupt inside IDAT payload -> CRC fail
save("crc_bad.png", bytes(bad))
save("trunc.png", good[:len(good)//2])
save("interlaced.png", png(W, H, 8, 2, rows_filtered(W, H, 3, 3, lambda x,y: px(y*W+x, W), 0), inter=1))
save("depth16.png", png(W, H, 16, 2, rows_filtered(W, H, 6, 3, lambda x,y: (0,0,0,0,0,0), 0)))
save("badsig.png", b"not a png at all")

print("fixtures written:", len(os.listdir("tests/fixtures")))
