#!/usr/bin/env bash
# Lets Xcode extract every localizable string from the compiled sources and fails when one of them has
# no Hebrew translation in a String Catalog. macOS only (needs xcodebuild and the generated project).
#
#   scripts/ci-l10n-export.sh [<output folder>]        default: build/l10n
#
# `xcodebuild -exportLocalizations` compiles the targets with string extraction switched on
# (SWIFT_EMIT_LOC_STRINGS) and writes <output folder>/he.xcloc. scripts/l10n-xliff-check.py then reads
# the XLIFF inside it: a string the compiler found that is missing from the catalog, or has no Hebrew
# there, has no <target>.
#
# This is the exact check; scripts/l10n-audit.py is the approximation that runs on Linux in seconds.
#
# Exit status: 0 = every string is translated, 1 = strings without a translation,
# 2 = the export itself failed.
set -u

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="${1:-build/l10n}"
rm -rf "$out"
mkdir -p "$out"

log_dir="${CI_LOG_DIR:-build/logs}"
log="$log_dir/l10n-export.log"
mkdir -p "$log_dir"

echo "+ xcodebuild -exportLocalizations -exportLanguage he   (full output: $log)"
if ! xcodebuild -exportLocalizations \
    -project NextSet.xcodeproj \
    -localizationPath "$out" \
    -exportLanguage he \
    -skipPackagePluginValidation \
    -skipMacroValidation \
    CODE_SIGNING_ALLOWED=NO > "$log" 2>&1; then
    grep -E "(error|warning): " "$log" | sort -u | head -n 60
    echo "--- last lines of $log ---"
    tail -n 40 "$log"
    echo "error: xcodebuild -exportLocalizations failed"
    exit 2
fi
tail -n 3 "$log"

python3 "$here/l10n-xliff-check.py" "$out" --language he --list
