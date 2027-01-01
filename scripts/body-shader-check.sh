#!/usr/bin/env bash
# Runs the Metal source of the 3D bodies on Linux, without a Mac: compiles it as C++ on top of GLM, compares the points
# of the compute step with BodyKit's and draws one picture with a small rasteriser.
#
#   GLM=<folder of https://github.com/g-truc/glm> BUILD=<build folder> scripts/body-shader-check.sh <movement> <man|woman> <place 0...1> <angle|nan> <width> <height> <page rrggbb> <light|dark,19 colours> <out.ppm>
#
# It finds wrong formulas and wrong offsets. It does not prove that Metal takes the text: only a Mac does (Body3DTests).
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tool="$root/Packages/MotionKit/Tools/shader-check"
build="${BUILD:?a folder for the build}"
mkdir -p "$build/out"
run() { docker run --rm -v "$root:/w" -v "$build:/b" -w /w/Packages/MotionKit swift:6.2 "$@"; }
if [ -z "${KEEP:-}" ]; then
    run swift build -q --scratch-path /b --product body-pack
    run /b/debug/body-pack shader | sed -E 's/\.(xyz|xy|xz)\b/.\1()/g; s/#include <metal_stdlib>/#include "metal.h"/; s/([0-9])u\b/\1u/g' > "$build/out/shader.h"
    clang++ -std=c++20 -O2 -w -fms-extensions -I "$tool" -I "$build/out" -I "${GLM:?the folder of GLM}" "$tool/main.cpp" -o "$build/out/check" -lpthread
fi
name="scene-$$.bin"
run /b/debug/body-pack scene "$1" "$2" "$3" "$4" "$5" "$6" "$8" "/b/out/$name"
"$build/out/check" "$build/out/$name" "$9" "$5" "$6" "$7"
rm -f "$build/out/$name"
