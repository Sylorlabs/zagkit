#!/usr/bin/env python3
"""Embed a SPIR-V module into a Zag source file.

Vulkan consumes SPIR-V rather than shader text, and a demo binary should not need
a .spv file beside it, so the module is embedded as a hex string and decoded at
startup. Hex rather than an escaped byte string because Zag string literals do
not interpret `\\x` escapes.
"""
import sys, pathlib

def embed(spv_path, out_path):
    data = pathlib.Path(spv_path).read_bytes()
    hexs = ''.join('%02x' % b for b in data)
    lines = [hexs[i:i+120] for i in range(0, len(hexs), 120)]
    body = '\n'.join('    "%s" +' % l for l in lines[:-1])
    body += '\n    "%s";' % lines[-1]
    out = f'''// {out_path} — the glass kernel's SPIR-V, embedded.
//
// GENERATED from {spv_path} by tools/embed_spv.py (via tools/build_gpu.sh).
// Do not edit by hand: edit the GLSL and re-run the tool.

pub fn glass_spv_bytes() i32 {{ return {len(data)}; }}

fn hex_nibble(c: u8) u8 {{
    if (c >= 48 && c <= 57) {{ return c - 48; }}
    if (c >= 97 && c <= 102) {{ return c - 87; }}
    if (c >= 65 && c <= 70) {{ return c - 55; }}
    return 0;
}}

// Decode the SPIR-V module into `dst`, which must hold glass_spv_bytes() bytes.
pub fn glass_spv(dst: @borrows_mut *u8) void {{
    let s: []u8 = glass_spv_hex();
    let n: i32 = s.len;
    let i: i32 = 0;
    while (i * 2 + 1 < n) {{
        dst[i] = (hex_nibble(s[i * 2]) << 4) | hex_nibble(s[i * 2 + 1]);
        i = i + 1;
    }}
}}

fn glass_spv_hex() []u8 {{
    return
{body}
}}
'''
    pathlib.Path(out_path).write_text(out)
    print(f"{spv_path} -> {out_path} ({len(data)} bytes)")

if __name__ == "__main__":
    embed(sys.argv[1] if len(sys.argv) > 1 else "out/tmp/glass.spv",
          sys.argv[2] if len(sys.argv) > 2 else "render/vulkan/glass_spv.zag")
