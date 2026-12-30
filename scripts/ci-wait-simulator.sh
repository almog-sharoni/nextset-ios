#!/usr/bin/env bash
# Waits until the simulator the tests use is known to the system, then prints it.
#
#   scripts/ci-wait-simulator.sh ["<device name>"]
#
# Without an argument the name comes from $DESTINATION ("platform=iOS Simulator,name=iPhone 17,OS=latest"),
# the same variable the xcodebuild calls of ci.yml use; without that, "iPhone 17".
#
# On a fresh CI machine the simulator service sometimes needs a minute or two before it lists its
# devices. An xcodebuild call that comes too early fails at once with "Unable to find a device
# matching the provided destination specifier" (seen on main, run 52686161809). This asks for the
# list every 5 seconds, for at most 4 minutes; asking is also what starts the service.
#
# Never fails the job: when the device does not appear, a line says so and xcodebuild reports the
# real error. Nothing is booted (docs/DECISIONS.md D-177). macOS only.
set -u

name="${1:-}"
if [ -z "$name" ] && [ -n "${DESTINATION:-}" ]; then
    name="$(printf '%s\n' "$DESTINATION" | tr ',' '\n' | sed -n 's/^name=//p' | head -n 1)"
fi
name="${name:-iPhone 17}"
limit=240
waited=0

if ! command -v xcrun >/dev/null 2>&1; then
    echo "ci-wait-simulator: xcrun not found; nothing to wait for"
    exit 0
fi

while :; do
    # A line of the list: "    iPhone 17 (2842ADE0-…) (Shutdown)". The "(" keeps "iPhone 17 Pro" out.
    found="$(xcrun simctl list devices available 2>/dev/null | grep -F -- "    $name (" | head -n 1)"
    if [ -n "$found" ]; then
        echo "ci-wait-simulator: found after ${waited} s:$found"
        exit 0
    fi
    if [ "$waited" -ge "$limit" ]; then
        echo "ci-wait-simulator: no simulator named \"$name\" after ${limit} s; xcodebuild will say more"
        xcrun simctl list devices available 2>&1 | head -n 40
        exit 0
    fi
    sleep 5
    waited=$((waited + 5))
done
