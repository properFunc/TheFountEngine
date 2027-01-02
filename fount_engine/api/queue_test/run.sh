#!/bin/sh
set -eu
cd "$(dirname "$0")/../../.."
dir=fount_engine/api/queue_test
out=$(mktemp -d)
trap 'rm -f "$out"/*.comp "$out"/*.vert "$out"/*.frag; rmdir "$out"' EXIT
for shader in pose.frag sprite.frag tint.comp tile.vert tile.frag panel.vert instanced.vert scoped.vert scoped.frag matte.frag gloss.frag; do
    glslangValidator -V "$dir/$shader" -o "$out/$shader"
    spirv-val "$out/$shader"
done
glslangValidator -V -DRGBA "$dir/sprite.frag" -o "$out/color.frag"
spirv-val "$out/color.frag"
glslangValidator -V -DSTABLE_UV "$dir/sprite.frag" -o "$out/stable_sprite.frag"
spirv-val "$out/stable_sprite.frag"
glslangValidator -V -DSTABLE_UV -DRGBA "$dir/sprite.frag" -o "$out/stable_color.frag"
spirv-val "$out/stable_color.frag"
glslangValidator -V -DGLOSS "$dir/scoped.frag" -o "$out/scoped_gloss.frag"
spirv-val "$out/scoped_gloss.frag"
glslangValidator -V fount_engine/shaders/pose2.vert -o "$out/pose2.vert"
spirv-val "$out/pose2.vert"
glslangValidator -V -DFITTED fount_engine/shaders/pose2.vert -o "$out/fitted.vert"
spirv-val "$out/fitted.vert"
glslangValidator -V -DSPRITE_TABLE fount_engine/shaders/pose2.vert -o "$out/table.vert"
spirv-val "$out/table.vert"
for variant in quad fitted table; do
    flags=-DSTABLE_UV
    if [ "$variant" = fitted ]; then flags="$flags -DFITTED"; fi
    if [ "$variant" = table ]; then flags="$flags -DSPRITE_TABLE"; fi
    glslangValidator -V $flags fount_engine/shaders/pose2.vert -o "$out/stable_$variant.vert"
    spirv-val "$out/stable_$variant.vert"
done
glslangValidator -V "$dir/cpu_uv.vert" -o "$out/cpu_uv.vert"
spirv-val "$out/cpu_uv.vert"
for variant in no_sample cpu_uv; do
    flag=$(echo "$variant" | tr 'a-z' 'A-Z')
    glslangValidator -V "-D$flag" "$dir/probe.frag" -o "$out/$variant.frag"
    spirv-val "$out/$variant.frag"
done
odin test fount_sdl/pipeline -collection:fount="$PWD" -define:SHADER_DIR="$out" "$@"
odin test "$dir" -define:ODIN_TEST_THREADS=1 -collection:fount="$PWD" -define:SHADER_DIR="$out" "$@"
