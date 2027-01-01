#!/usr/bin/env bash
# Exports the attachments of a test result (screenshots, text) into a folder, with readable file names.
#
#   scripts/ci-export-attachments.sh <path to .xcresult> <output folder>
#
# A screenshot attached in a UI test with the name "tabs-he" becomes <output folder>/tabs-he.png.
# The raw export and its manifest.json stay in <output folder>/raw. macOS only (needs xcresulttool).
#
# Every exported file is also printed to the job log between marker lines (images as base64), because
# the job log can be read from machines that cannot download artifacts. scripts/ci-screenshots.sh turns
# the log back into files. Set CI_PRINT_ATTACHMENTS=0 to switch the printing off.
#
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
skipped = 0
for test in manifest if isinstance(manifest, list) else []:
    for attachment in test.get("attachments", []):
        exported = attachment.get("exportedFileName")
        if not exported or not os.path.exists(os.path.join(raw, exported)):
            continue
        name = attachment.get("suggestedHumanReadableName") or exported
        # XCTest saves one "Debug description for …" text per poll of a waiting query: hundreds of files
        # that repeat what the failure message says. They stay in the raw export only.
        if name.startswith("Debug description for"):
            skipped += 1
            continue
        # Names that XCTest invents (Debug description for `"tab.today" Button`) contain characters that
        # artifact storage and shells reject; keep letters of any script, digits, dot, hyphen, underscore.
        name = re.sub(r"[^\w.\-]+", "_", suffix.sub("", name)).strip("_") or exported
        if "." not in name and "." in exported:
            name += os.path.splitext(exported)[1]
        base, ext = os.path.splitext(name)
        n = used.get(name, 0)
        used[name] = n + 1
        target = name if n == 0 else f"{base}-{n + 1}{ext}"
        shutil.copyfile(os.path.join(raw, exported), os.path.join(out, target))
        count += 1
        print(f"{target}  <-  {test.get('testIdentifier', '?')}")
print(f"{count} attachment(s) exported to {out}" + (f"; {skipped} automatic debug description(s) left out" if skipped else ""))
PY

if [ "${CI_PRINT_ATTACHMENTS:-1}" != "0" ]; then
    python3 - "$out" <<'PY'
import base64, os, subprocess, sys, tempfile

out = sys.argv[1]
budget = 8 * 1024 * 1024        # bytes of files printed per job, before encoding
big = 400 * 1024                # larger images are printed as a reduced JPEG
text_ext = {".txt", ".log", ".json", ".xml", ".plist", ".csv", ".ips"}
image_ext = {".png", ".jpg", ".jpeg", ".heic", ".gif"}

def reduced(path):
    """A JPEG of at most 1600 points on the long side, or None when sips cannot make one."""
    target = os.path.join(tempfile.mkdtemp(), "reduced.jpg")
    done = subprocess.run(["sips", "-Z", "1600", "-s", "format", "jpeg", "-s", "formatOptions", "70",
                           path, "--out", target], capture_output=True)
    return target if done.returncode == 0 and os.path.exists(target) else None

names = sorted(n for n in os.listdir(out) if os.path.isfile(os.path.join(out, n)))
for name in names:
    path = os.path.join(out, name)
    base, ext = os.path.splitext(name)
    ext = ext.lower()
    if ext in text_ext:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
        print(f"::group::attachment {name}")
        print(f"<<<<< ATTACHMENT {name} text")
        for line in lines[:4000]:
            print("| " + line)
        print(">>>>> END ATTACHMENT")
        print("::endgroup::")
        continue
    if ext not in image_ext:
        print(f"attachment {name}: not printed (type {ext or 'unknown'})")
        continue
    printed_name = name
    if os.path.getsize(path) > big or ext == ".heic":
        smaller = reduced(path)
        if smaller:
            path, printed_name = smaller, base + ".jpg"
    size = os.path.getsize(path)
    if size > budget:
        print(f"attachment {name}: not printed (log budget used up); it is in the artifact")
        continue
    budget -= size
    with open(path, "rb") as f:
        encoded = base64.encodebytes(f.read()).decode("ascii")
    print(f"::group::attachment {printed_name} ({size} bytes)")
    print(f"<<<<< ATTACHMENT {printed_name} base64")
    sys.stdout.write(encoded)
    print(">>>>> END ATTACHMENT")
    print("::endgroup::")
sys.stdout.flush()
PY
fi
exit 0
