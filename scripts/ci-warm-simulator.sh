#!/usr/bin/env bash
# Boots the simulator of the UI tests and starts the built app in it once, before the tests do.
#
#   scripts/ci-warm-simulator.sh <NextSet.app>
#
# The first launch on a fresh simulator can take longer than the 60 seconds XCUITest waits: the first test of a
# job then failed twice with "Timed out while launching application via Xcode" (runs 53261439230 and 53264762078).
# The boot happens after the build, not beside it (docs/DECISIONS.md D-177): xcodebuild would boot now anyway.
#
# Never fails the job. macOS only.
set -u

app="${1:?usage: ci-warm-simulator.sh <NextSet.app>}"
name="$(printf '%s\n' "${DESTINATION:-}" | tr ',' '\n' | sed -n 's/^name=//p' | head -n 1)"
name="${name:-iPhone 17}"
began=$SECONDS
say() { echo "ci-warm-simulator: $* (after $((SECONDS - began)) s)"; }

# The last of the devices with this name: xcodebuild takes the newest system ("OS=latest").
device="$(xcrun simctl list devices available | grep -F -- "    $name (" | tail -n 1 | grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' | head -n 1)"
identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist" 2>/dev/null)"
if [ -z "$device" ] || [ -z "$identifier" ]; then
    say "no simulator \"$name\" or no app at $app; xcodebuild will say more"
    exit 0
fi

# simctl has no limit of its own; a command that hangs must not take the job with it.
limited() {
    local limit="$1"; shift
    "$@" & local child=$!
    ( sleep "$limit"; kill "$child" 2>/dev/null ) & local guard=$!
    wait "$child"; local result=$?
    kill "$guard" 2>/dev/null
    wait "$guard" 2>/dev/null
    return $result
}

limited 420 xcrun simctl bootstatus "$device" -b >/dev/null 2>&1 && say "booted $device" || say "the boot was not seen to end"
limited 120 xcrun simctl install "$device" "$app" && say "installed" || say "not installed"
for round in 1 2; do
    limited 180 xcrun simctl launch "$device" "$identifier" -uiTesting && say "launch $round" || say "launch $round failed"
    sleep 15
    limited 60 xcrun simctl terminate "$device" "$identifier" || true
done
say "done"
exit 0
