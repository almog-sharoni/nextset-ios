#!/bin/sh
# Runs the tests in Docker and exports the outlines to Mockups/out/body.json.
root=$(cd "$(dirname "$0")/../../.." && pwd)
mkdir -p "$root/Packages/MotionKit/Mockups/out"
docker run --rm -v "$root":/w -v /home/user/.cache/swiftbuild/bodymap:/b -w /w/Packages/MotionKit \
  -e BODYMAP_EXPORT=/w/Packages/MotionKit/Mockups/out/body.json swift:6.2 swift test --scratch-path /b "$@"
