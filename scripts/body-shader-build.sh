#!/usr/bin/env bash
# Builds what runs the Metal source of the 3D bodies on Linux, without a Mac: `body-pack` (writes a picture as the app's drawing
# step gets it) and `check` (the text of the shaders as C++ on top of GLM, with a small rasteriser).
#
#   GLM=<folder of https://github.com/g-truc/glm> scripts/body-shader-build.sh <build folder>
#
# Used by scripts/body-shader-check.sh and scripts/anatomy-pictures.py. Needs docker and clang++.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tool="$root/Packages/MotionKit/Tools/shader-check"
mkdir -p "$1/out"
build="$(cd "$1" && pwd)"
run() { docker run --rm -v "$root:/w" -v "$build:/b" -w /w/Packages/MotionKit swift:6.2 "$@"; }
run swift build -q --scratch-path /b --product body-pack
run /b/debug/body-pack shader | sed -E 's/\.(xyz|xyw|xy|xz|yz|yzw|rgb|rg)\b/.\1()/g; s/#include <metal_stdlib>/#include "metal.h"/; s/([0-9])u\b/\1u/g' > "$build/out/shader.h"
clang++ -std=c++20 -O2 -w -fms-extensions -I "$tool" -I "$build/out" -I "${GLM:?the folder of GLM}" "$tool/main.cpp" -o "$build/out/check" -lpthread
