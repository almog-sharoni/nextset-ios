#!/bin/sh
# Tests + export + PNGs. Usage: run.sh <output dir>
d=$(cd "$(dirname "$0")" && pwd)
"$d/test.sh" 2>&1 | grep -E "error:|recorded|↳|Test run with"
export NODE_PATH=$(npm root -g)
node "$d/body.js" "$1" && node "$d/extras.js" "$1"
