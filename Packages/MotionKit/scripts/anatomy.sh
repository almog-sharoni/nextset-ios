#!/bin/sh
# Everything of the Anatomy look that is made from the designer's files, again:
#
#   scripts/anatomy.sh <folder of the look, with src/ and data/> [out folder]
#
# The out folder defaults to the fixtures of the tests. Writes the tables and pictures, the two bodies with the muscle
# bellies and the golden numbers of the JavaScript; run the tests next. Needs python3 with numpy and Pillow, node (with
# the look's own node_modules), and swift, or docker with the image swift:6.2.
set -eu
package=$(cd "$(dirname "$0")/.." && pwd)
look=$(cd "$1" && pwd)
mkdir -p "${2:-$package/Tests/BodyKitTests/Fixtures}"
out=$(cd "${2:-$package/Tests/BodyKitTests/Fixtures}" && pwd)

python3 -I "$package/scripts/anatomy-pack.py" "$look/data" "$out"

for who in man woman; do
    if command -v swift > /dev/null; then
        (cd "$package" && swift run -c release body-pack "$look/data/body-$who.json" "$out/anatomy-$who.nsbody" "$look/data/anatomy-$who.json")
    else
        repository=$(cd "$package/../.." && pwd)
        docker run --rm -v "$repository:/w" -v "$look:/look:ro" -v "$out:/out" \
            -v "${SWIFT_SCRATCH:-$HOME/.cache/swiftbuild/anatomy}:/b" -w /w/Packages/MotionKit swift:6.2 \
            swift run -c release --scratch-path /b body-pack "/look/data/body-$who.json" "/out/anatomy-$who.nsbody" "/look/data/anatomy-$who.json"
    fi
done

node "$package/scripts/anatomy-golden.mjs" "$look" "$out/anatomy-golden.bin"
node "$package/scripts/anatomy-crop-golden.mjs" "$look" "$out/anatomy-crop.json"
