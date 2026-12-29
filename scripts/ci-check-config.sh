#!/usr/bin/env bash
# Checks, without building, that the generated project resolves its identifiers, that the iCloud switch
# selects the right entitlements file, and that Config/Local.xcconfig overrides the shared values the way
# docs/INSTALL.md promises. Takes about half a minute. macOS only (needs xcodebuild).
#
#   scripts/ci-check-config.sh
#
# Run it after `xcodegen generate`. Exit status: 0 = all good, 1 = a setting has an unexpected value.
set -u

failed=0
work="$(mktemp -d)"
local_config="Config/Local.xcconfig"
made_local_config=0
cleanup() {
    [ "$made_local_config" -eq 1 ] && rm -f "$local_config"
    rm -rf "$work"
}
trap cleanup EXIT

# Writes the build settings of a target to a file: dump <file> <target> [<SETTING=value> ...]
dump() {
    local file="$1" target="$2"
    shift 2
    xcodebuild -project NextSet.xcodeproj -target "$target" -configuration Debug -showBuildSettings "$@" \
        > "$file" 2>/dev/null
}

# Prints the value of one build setting from a dump: value <file> <NAME>
value() {
    awk -v name="$2" '$1 == name && $2 == "=" { sub(/^[^=]*= ?/, ""); print; exit }' "$1"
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

# --- The shared configuration ---------------------------------------------------------------------
dump "$work/app" NextSet
dump "$work/widgets" NextSetWidgets
dump "$work/icloud" NextSet ICLOUD_ENABLED=YES

prefix="$(value "$work/app" BUNDLE_ID_PREFIX)"
expect "PRODUCT_BUNDLE_IDENTIFIER" "$(value "$work/app" PRODUCT_BUNDLE_IDENTIFIER)" "$prefix.nextset"
expect "PRODUCT_BUNDLE_IDENTIFIER of the widget extension" \
    "$(value "$work/widgets" PRODUCT_BUNDLE_IDENTIFIER)" "$prefix.nextset.widgets"
expect "APP_GROUP_ID" "$(value "$work/app" APP_GROUP_ID)" "group.$prefix.nextset"
expect "ICLOUD_CONTAINER_ID" "$(value "$work/app" ICLOUD_CONTAINER_ID)" "iCloud.$prefix.nextset"
expect "CODE_SIGN_ENTITLEMENTS with ICLOUD_ENABLED=$(value "$work/app" ICLOUD_ENABLED)" \
    "$(value "$work/app" CODE_SIGN_ENTITLEMENTS)" "Config/NextSet.entitlements"
expect "CODE_SIGN_ENTITLEMENTS with ICLOUD_ENABLED=YES" \
    "$(value "$work/icloud" CODE_SIGN_ENTITLEMENTS)" "Config/NextSet-iCloud.entitlements"
expect "CODE_SIGN_ENTITLEMENTS of the widget extension" \
    "$(value "$work/widgets" CODE_SIGN_ENTITLEMENTS)" "Config/NextSetWidgets.entitlements"
expect "SWIFT_VERSION" "$(value "$work/app" SWIFT_VERSION)" "6.0"
expect "SWIFT_STRICT_CONCURRENCY" "$(value "$work/app" SWIFT_STRICT_CONCURRENCY)" "complete"
expect "IPHONEOS_DEPLOYMENT_TARGET" "$(value "$work/app" IPHONEOS_DEPLOYMENT_TARGET)" "26.0"
expect "TARGETED_DEVICE_FAMILY" "$(value "$work/app" TARGETED_DEVICE_FAMILY)" "1"

# --- Personal overrides in Config/Local.xcconfig ----------------------------------------------------
# Only where no such file exists (CI): a developer's own file is never touched.
if [ -e "$local_config" ]; then
    echo "ok: $local_config exists; the override check is skipped so that the file stays untouched"
else
    made_local_config=1
    printf 'BUNDLE_ID_PREFIX = org.example.override\nDEVELOPMENT_TEAM = ABCDE12345\nICLOUD_ENABLED = YES\n' > "$local_config"
    dump "$work/local" NextSet
    dump "$work/local-widgets" NextSetWidgets
    rm -f "$local_config"
    made_local_config=0
    expect "Local.xcconfig: PRODUCT_BUNDLE_IDENTIFIER" \
        "$(value "$work/local" PRODUCT_BUNDLE_IDENTIFIER)" "org.example.override.nextset"
    expect "Local.xcconfig: PRODUCT_BUNDLE_IDENTIFIER of the widget extension" \
        "$(value "$work/local-widgets" PRODUCT_BUNDLE_IDENTIFIER)" "org.example.override.nextset.widgets"
    expect "Local.xcconfig: APP_GROUP_ID" "$(value "$work/local" APP_GROUP_ID)" "group.org.example.override.nextset"
    expect "Local.xcconfig: DEVELOPMENT_TEAM" "$(value "$work/local" DEVELOPMENT_TEAM)" "ABCDE12345"
    expect "Local.xcconfig: DEVELOPMENT_TEAM of the widget extension" \
        "$(value "$work/local-widgets" DEVELOPMENT_TEAM)" "ABCDE12345"
    expect "Local.xcconfig: CODE_SIGN_ENTITLEMENTS" \
        "$(value "$work/local" CODE_SIGN_ENTITLEMENTS)" "Config/NextSet-iCloud.entitlements"
fi

exit "$failed"
