#!/usr/bin/env bash
# Starts booting the simulator that the tests will use, and returns at once.
#
#   scripts/ci-boot-simulator.sh ["<device name>"]        default: iPhone 17
#
# On a fresh CI machine the first boot of a simulator takes minutes; xcodebuild waits for it before
# the first test. Started here, as the first step of a job, the boot runs while XcodeGen is installed
# and the app is built. The newest iOS runtime that has a device of that name is used, which is what
# the destination "name=<device name>,OS=latest" picks.
#
# Never fails the job: when the device is not found or cannot be booted, a line says so and the tests
# boot the simulator themselves, as before. macOS only.
set -u

name="${1:-iPhone 17}"

if ! command -v xcrun >/dev/null 2>&1; then
    echo "ci-boot-simulator: xcrun not found; nothing booted"
    exit 0
fi

udid="$(xcrun simctl list devices available -j 2>/dev/null | python3 -c '
import json, re, sys
name = sys.argv[1]
try:
    devices = json.load(sys.stdin).get("devices", {})
except Exception:
    sys.exit(0)
best = None
for runtime, entries in devices.items():
    found = re.search(r"SimRuntime\.iOS-([\d-]+)$", runtime)
    if not found:
        continue
    version = tuple(int(part) for part in found.group(1).split("-") if part)
    for entry in entries:
        if entry.get("name") == name and entry.get("isAvailable", True):
            if best is None or version > best[0]:
                best = (version, entry.get("udid", ""))
if best:
    print(best[1])
' "$name")"

if [ -z "$udid" ]; then
    echo "ci-boot-simulator: no available simulator named \"$name\"; the tests will boot one"
    exit 0
fi

echo "ci-boot-simulator: booting \"$name\" ($udid) in the background"
# "simctl boot" returns when the boot has been started; the system finishes it on its own.
if ! xcrun simctl boot "$udid" 2>&1; then
    echo "ci-boot-simulator: the boot could not be started; the tests will boot the simulator"
fi
exit 0
