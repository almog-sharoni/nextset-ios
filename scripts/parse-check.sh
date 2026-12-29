#!/usr/bin/env bash
# Quick syntax check without Xcode, for the code that cannot be compiled on Linux.
#
#   scripts/parse-check.sh [<file or folder> ...]
#
# With no arguments it checks everything that only CI can compile:
#   - every Swift file under App/, Tests/ and Packages/LiftData   (swiftc -parse, in Docker image swift:6.2)
#   - every String Catalog (*.xcstrings) and asset catalog Contents.json   (valid JSON, catalog shape)
#   - every Info.plist / entitlements file under Config/   (valid property list)
# With arguments it checks only those files and folders.
#
# `swiftc -parse` finds syntax errors only (unbalanced braces, bad literals, misplaced keywords). It does
# not resolve imports or types, so a clean result does not mean that CI will compile the code.
#
# Exit status: 0 = clean, 1 = problems found, 2 = cannot run (no Docker and no local swiftc).
# Environment: SWIFT_IMAGE (default swift:6.2).
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
image="${SWIFT_IMAGE:-swift:6.2}"
cd "$root" || exit 2

if [ "$#" -gt 0 ]; then
    targets=("$@")
else
    targets=()
    for candidate in App Tests Packages/LiftData Config; do
        [ -e "$candidate" ] && targets+=("$candidate")
    done
fi

# Paths relative to the repository root, so that they are the same inside the container.
relative_targets=()
for target in "${targets[@]}"; do
    if [ ! -e "$target" ]; then
        echo "parse-check: no such file or folder: $target" >&2
        exit 2
    fi
    absolute="$(cd "$(dirname "$target")" && pwd)/$(basename "$target")"
    case "$absolute" in
        "$root"/*) relative_targets+=("${absolute#"$root"/}") ;;
        "$root") relative_targets+=(".") ;;
        *) echo "parse-check: $target is outside the repository" >&2; exit 2 ;;
    esac
done

failed=0

# --- Swift ---------------------------------------------------------------------------------------
swift_list="$(mktemp)"
trap 'rm -f "$swift_list"' EXIT
find "${relative_targets[@]}" -type f -name '*.swift' \
    -not -path '*/.build/*' -not -path '*/DerivedData/*' -not -path '*/build/*' | LC_ALL=C sort > "$swift_list"
swift_count="$(wc -l < "$swift_list" | tr -d ' ')"

if [ "$swift_count" -gt 0 ]; then
    echo "parse-check: swiftc -parse on $swift_count Swift file(s)"
    if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
        # The file list is read inside the container; names may contain spaces, one per line.
        docker run --rm -i -v "$root":/w:ro -w /w "$image" \
            bash -c 'files=(); while IFS= read -r f; do files+=("$f"); done; swiftc -parse "${files[@]}"' < "$swift_list"
        swift_status=$?
    elif command -v swiftc >/dev/null 2>&1; then
        files=()
        while IFS= read -r f; do files+=("$f"); done < "$swift_list"
        swiftc -parse "${files[@]}"
        swift_status=$?
    else
        echo "parse-check: neither a running Docker daemon nor a local swiftc was found" >&2
        exit 2
    fi
    if [ "$swift_status" -ne 0 ]; then
        echo "parse-check: Swift syntax errors found"
        failed=1
    fi
else
    echo "parse-check: no Swift files to check"
fi

# --- JSON resources and property lists -----------------------------------------------------------
if command -v python3 >/dev/null 2>&1; then
    python3 - "${relative_targets[@]}" <<'PY' || failed=1
import json, os, plistlib, sys

problems = []
checked = 0

def walk(target):
    if os.path.isfile(target):
        yield target
        return
    for folder, dirs, files in os.walk(target):
        dirs[:] = [d for d in dirs if d not in (".build", "DerivedData", "build")]
        for name in files:
            yield os.path.join(folder, name)

def check_catalog(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError("top level is not an object")
    if data.get("version") != "1.0":
        raise ValueError('"version" must be "1.0"')
    source = data.get("sourceLanguage")
    if not isinstance(source, str) or not source:
        raise ValueError('"sourceLanguage" is missing')
    strings = data.get("strings")
    if not isinstance(strings, dict):
        raise ValueError('"strings" must be an object')
    for key, entry in strings.items():
        if not isinstance(entry, dict):
            raise ValueError(f"entry {key!r} is not an object")
        localizations = entry.get("localizations", {})
        if not isinstance(localizations, dict):
            raise ValueError(f"entry {key!r}: \"localizations\" is not an object")
        for language, localization in localizations.items():
            if not isinstance(localization, dict) or not (
                "stringUnit" in localization or "variations" in localization or "substitutions" in localization
            ):
                raise ValueError(f"entry {key!r}, language {language!r}: no stringUnit or variations")
            unit = localization.get("stringUnit")
            if unit is not None and not isinstance(unit.get("value"), str):
                raise ValueError(f"entry {key!r}, language {language!r}: stringUnit has no text value")

for target in sys.argv[1:]:
    for path in walk(target):
        name = os.path.basename(path)
        try:
            if name.endswith(".xcstrings"):
                check_catalog(path)
            elif name == "Contents.json" or name.endswith(".json"):
                with open(path, encoding="utf-8") as f:
                    json.load(f)
            elif name.endswith((".plist", ".entitlements")):
                with open(path, "rb") as f:
                    plistlib.load(f)
            else:
                continue
            checked += 1
        except Exception as error:  # noqa: BLE001 - report every kind of problem
            problems.append(f"{path}: error: {error}")

print(f"parse-check: {checked} JSON / property list file(s) checked")
for problem in problems:
    print(problem)
sys.exit(1 if problems else 0)
PY
else
    echo "parse-check: python3 not found; JSON and property list files were not checked"
fi

if [ "$failed" -ne 0 ]; then
    echo "parse-check: FAILED"
    exit 1
fi
echo "parse-check: OK"
exit 0
