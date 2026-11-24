#!/bin/sh
# tools/build_gpu.sh — compile the GPU shaders and embed them.
#
#   ./tools/build_gpu.sh
#
# Two shader languages, two toolchains:
#   * Metal — `render/metal/glass.metal` is compiled at run time by Metal itself
#     (newLibraryWithSource:), so the only build step is embedding the source.
#     There is no `metal` compiler in the Command Line Tools here, so run-time
#     compilation is also the only way to check the shader.
#   * Vulkan — `render/vulkan/glass.comp` is GLSL and is compiled ahead of time
#     to SPIR-V with `glslc`, then embedded. glslc ships with shaderc, which is
#     installed here, and it validates the shader for real.
set -eu

GLSL="${GLSL:-$(command -v glslc || true)}"
OUT="${OUT:-$(pwd)/out/gpu}"
mkdir -p "$OUT"

echo "== embedding the Metal shader =="
python3 tools/embed_shader.py

echo "== compiling GLSL to SPIR-V =="
if [ -z "$GLSL" ]; then
    echo "glslc not found: skipping Vulkan shader (render/vulkan/glass_spv.zag left as is)"
else
    "$GLSL" -O -fshader-stage=compute render/vulkan/glass.comp -o "$OUT/glass.spv"
    python3 tools/embed_spv.py "$OUT/glass.spv" render/vulkan/glass_spv.zag
fi

echo "== done =="
