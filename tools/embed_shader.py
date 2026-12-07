#!/usr/bin/env python3
"""Embed render/metal/*.metal into a Zag string-literal module.

The toolkit keeps its Metal shaders as real .metal files (readable, and
compilable by `xcrun metal` where the full Xcode toolchain is installed) and
embeds them at build time so the resulting binary needs no shader file on disk.
"""
import sys, pathlib

def embed_many(metal_paths, out_path):
    parts = []
    for path, fn_name in metal_paths:
        src = pathlib.Path(path).read_text()
        lit = src.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')
        parts.append((path, fn_name, lit, len(src)))
    header = f"""// {out_path} — the Metal shaders as embedded literals.\n//
// GENERATED from {', '.join(p for p, _ in metal_paths)} by tools/embed_shader.py.
// Do not edit by hand: edit the .metal files and re-run the tool.
//
// Embedded rather than loaded at run time because a demo binary should not
// depend on its working directory, and `_zag_read_file` returns a slice the
// edition-2027 ownership checker will not let a borrowed path reach.
"""
    body = ''
    for path, fn_name, lit, n in parts:
        body += f"""
pub fn {fn_name}() []u8 {{
    return "{lit}";
}}
"""
    pathlib.Path(out_path).write_text(header + body)
    for path, fn_name, _, n in parts:
        print(f"{path} -> {out_path} ({n} bytes)")

if __name__ == "__main__":
    embed_many([("render/metal/glass.metal", "glass_msl"),
                ("render/metal/blur.metal", "blur_msl"),
                ("render/metal/shadow.metal", "shadow_msl"),
                ("render/metal/encode.metal", "encode_msl"),
                ("render/metal/compose.metal", "compose_msl"),
                ("render/metal/png.metal", "png_msl"),
                ("render/metal/present.metal", "present_msl"),
                ("render/metal/image.metal", "image_msl"),
                ("render/metal/hist.metal", "hist_msl")],
               "render/metal/shader_src.zag")
