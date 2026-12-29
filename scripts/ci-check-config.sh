#!/usr/bin/env bash
# Checks, without building, that the generated project resolves its identifiers and that the iCloud
# switch selects the right entitlements file. Takes a few seconds. macOS only (needs xcodebuild).
#
#   scripts/ci-check-config.sh
#
# Run it after `xcodegen generate`. Exit status: 0 = all good, 1 = a setting has an unexpected value.
set -u

failed=0

# Prints the value of one build setting of the NextSet target, with extra settings given on the command line.
setting() {
    local name="$1"
    shift
    xcodebuild -project NextSet.xcodeproj -target NextSet -configuration Debug -showBuildSettings "$@" 2>/dev/null \
        | awk -v name="$name" '$1 == name && $2 == "=" { sub(/^[^=]*= ?/, ""); print; exit }'
}

expect() {
    local what="$1" actual="$2" expected="$3"
    if [ "$actual" = "$expected" ]; then
        echo "ok: $what = $actual"
    else
        echo "error: $what is '$actual', expected '$expected'"
        failed=1
    fi
}

prefix="$(setting BUNDLE_ID_PREFIX)"
expect "PRODUCT_BUNDLE_IDENTIFIER" "$(setting PRODUCT_BUNDLE_IDENTIFIER)" "$prefix.nextset"
expect "APP_GROUP_ID" "$(setting APP_GROUP_ID)" "group.$prefix.nextset"
expect "ICLOUD_CONTAINER_ID" "$(setting ICLOUD_CONTAINER_ID)" "iCloud.$prefix.nextset"
expect "CODE_SIGN_ENTITLEMENTS with ICLOUD_ENABLED=NO" \
    "$(setting CODE_SIGN_ENTITLEMENTS ICLOUD_ENABLED=NO)" "Config/NextSet.entitlements"
expect "CODE_SIGN_ENTITLEMENTS with ICLOUD_ENABLED=YES" \
    "$(setting CODE_SIGN_ENTITLEMENTS ICLOUD_ENABLED=YES)" "Config/NextSet-iCloud.entitlements"
expect "SWIFT_VERSION" "$(setting SWIFT_VERSION)" "6.0"
expect "IPHONEOS_DEPLOYMENT_TARGET" "$(setting IPHONEOS_DEPLOYMENT_TARGET)" "26.0"
expect "TARGETED_DEVICE_FAMILY" "$(setting TARGETED_DEVICE_FAMILY)" "1"

exit "$failed"
