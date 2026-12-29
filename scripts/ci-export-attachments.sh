#!/usr/bin/env bash
# Exports the attachments of a test result (screenshots, text) into a folder, with readable file names.
#
#   scripts/ci-export-attachments.sh <path to .xcresult> <output folder>
#
# A screenshot attached in a UI test with the name "tabs-he" becomes <output folder>/tabs-he.png.
# The raw export and its manifest.json stay in <output folder>/raw. macOS only (needs xcresulttool).
# Never fails the job: a missing result bundle is reported and the script exits 0.
set -u

if [ "$#" -ne 2 ]; then
    echo "usage: $0 <path to .xcresult> <output folder>" >&2
    exit 0
fi

result="$1"
out="$2"
mkdir -p "$out/raw"

if [ ! -d "$result" ]; then
    echo "No result bundle at $result; nothing to export."
    exit 0
fi

if ! xcrun xcresulttool export attachments --path "$result" --output-path "$out/raw"; then
    echo "xcresulttool could not export the attachments of $result"
    exit 0
fi

python3 - "$out" <<'PY'
import json, os, re, shutil, sys

out = sys.argv[1]
raw = os.path.join(out, "raw")
manifest_path = os.path.join(raw, "manifest.json")
if not os.path.exists(manifest_path):
    print("No manifest.json in the export; the raw files are in", raw)
    sys.exit(0)

with open(manifest_path, encoding="utf-8") as f:
    manifest = json.load(f)

# "tabs-he_0_6F9619FF-8B86-D011-B42D-00C04FC964FF.png" -> "tabs-he.png"
suffix = re.compile(r"_\d+_[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}(?=\.[^.]+$|$)")
used = {}
count = 0
for test in manifest if isinstance(manifest, list) else []:
    for attachment in test.get("attachments", []):
        exported = attachment.get("exportedFileName")
        if not exported or not os.path.exists(os.path.join(raw, exported)):
            continue
        name = attachment.get("suggestedHumanReadableName") or exported
        name = suffix.sub("", name).replace("/", "-").strip() or exported
        if "." not in name and "." in exported:
            name += os.path.splitext(exported)[1]
        base, ext = os.path.splitext(name)
        n = used.get(name, 0)
        used[name] = n + 1
        target = name if n == 0 else f"{base}-{n + 1}{ext}"
        shutil.copyfile(os.path.join(raw, exported), os.path.join(out, target))
        count += 1
        print(f"{target}  <-  {test.get('testIdentifier', '?')}")
print(f"{count} attachment(s) exported to {out}")
PY
exit 0
