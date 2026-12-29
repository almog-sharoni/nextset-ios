#!/usr/bin/env bash
# Starts booting the simulator that the tests will use, in the background, so that it boots while the
# project builds. A cold boot on a CI runner takes minutes.
#
#   scripts/ci-boot-simulator.sh [<device name>]        default: iPhone 17
#
# Picks the device with that name in the newest installed iOS runtime, which is the device that the
# xcodebuild destination "platform=iOS Simulator,name=<device name>,OS=latest" resolves to.
# This is an optimisation only: the script never fails the job, and xcodebuild boots the simulator
# itself when this did not work. macOS only.
set -u

device="${1:-iPhone 17}"
log_dir="${CI_LOG_DIR:-$(pwd)/build/logs}"
mkdir -p "$log_dir"

udid="$(xcrun simctl list devices available -j 2>/dev/null | python3 -c '
import json, re, sys
wanted = sys.argv[1]
try:
    devices = json.load(sys.stdin).get("devices", {})
except Exception:
    sys.exit(0)
best = None
for runtime, entries in devices.items():
    found = re.search(r"SimRuntime\.iOS-(\d+(?:-\d+)*)$", runtime)
    if not found:
        continue
    version = tuple(int(part) for part in found.group(1).split("-"))
    for entry in entries:
        if entry.get("name") == wanted and entry.get("isAvailable", True):
            if best is None or version > best[0]:
                best = (version, entry.get("udid", ""))
if best:
    print(".".join(str(part) for part in best[0]), best[1])
' "$device")"

if [ -z "$udid" ]; then
    echo "No available simulator named \"$device\"; xcodebuild will choose and boot one itself."
    exit 0
fi

version="${udid%% *}"
udid="${udid##* }"
echo "Booting $device (iOS $version, $udid) in the background; log: $log_dir/simulator-boot.log"
nohup bash -c "xcrun simctl boot '$udid'; xcrun simctl bootstatus '$udid'" \
    > "$log_dir/simulator-boot.log" 2>&1 < /dev/null &
disown || true
exit 0
