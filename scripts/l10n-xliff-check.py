#!/usr/bin/env python3
"""Checks an Xcode localization export for strings that have no translation.

    scripts/l10n-xliff-check.py <export folder, .xcloc or .xliff> [--language he] [--list]

`xcodebuild -exportLocalizations` compiles the project and writes, per language, an XLIFF file with
every string the compiler found in the sources, merged with the String Catalogs. A string that is used
in the code but is not in a catalog, or is in a catalog without a translation, appears there without a
<target>. This script lists those strings.

The check is the compiler's own view; scripts/l10n-audit.py is the quick approximation that runs on
Linux without Xcode. scripts/ci-l10n-export.sh runs the export and this script in CI.

Exit status: 0 = every string has a translation, 1 = strings without a translation,
2 = no XLIFF file found or it cannot be read.
"""

from __future__ import annotations

import argparse
import os
import sys
import xml.etree.ElementTree as ET

NAMESPACE = "urn:oasis:names:tc:xliff:document:1.2"

# <target state="…"> values that do not count as translated.
UNTRANSLATED_STATES = {"new", "needs-translation"}


def find_xliff_files(path: str, language: str) -> list[str]:
    """The XLIFF files of `language` below `path` (a file, an .xcloc or a folder of them)."""
    if os.path.isfile(path):
        return [path]
    found = []
    for folder, _, files in os.walk(path):
        for name in files:
            if name == f"{language}.xliff":
                found.append(os.path.join(folder, name))
    return sorted(found)


def text_of(element: ET.Element | None) -> str:
    """All text inside an element, including text inside inline tags."""
    return "" if element is None else "".join(element.itertext())


def check_file(path: str, language: str) -> tuple[list[tuple[str, str, str]], dict[str, int], int]:
    """Reads one XLIFF file.

    Returns the strings without a translation as (catalog, key, source text), the number of strings
    per catalog, and the number of translations marked as needing review.
    """
    root = ET.parse(path).getroot()
    missing: list[tuple[str, str, str]] = []
    totals: dict[str, int] = {}
    needs_review = 0
    for file_element in root.iter(f"{{{NAMESPACE}}}file"):
        original = file_element.get("original", "?")
        if file_element.get("target-language", language) != language:
            continue
        for unit in file_element.iter(f"{{{NAMESPACE}}}trans-unit"):
            if unit.get("translate") == "no":
                continue
            totals[original] = totals.get(original, 0) + 1
            key = unit.get("id", "?")
            source = text_of(unit.find(f"{{{NAMESPACE}}}source"))
            target = unit.find(f"{{{NAMESPACE}}}target")
            state = "" if target is None else target.get("state", "")
            if target is None or not text_of(target).strip() or state in UNTRANSLATED_STATES:
                missing.append((original, key, source))
            elif state.startswith("needs-review"):
                needs_review += 1
    return missing, totals, needs_review


def self_test() -> int:
    """Checks the reader against a small XLIFF document."""
    import tempfile

    document = f"""<?xml version="1.0" encoding="UTF-8"?>
<xliff xmlns="{NAMESPACE}" version="1.2">
  <file original="App/Localizable.xcstrings" source-language="en" target-language="he" datatype="plaintext">
    <body>
      <trans-unit id="Today" xml:space="preserve"><source>Today</source><target state="translated">היום</target></trans-unit>
      <trans-unit id="New" xml:space="preserve"><source>New</source></trans-unit>
      <trans-unit id="Empty" xml:space="preserve"><source>Empty</source><target state="translated"></target></trans-unit>
      <trans-unit id="State" xml:space="preserve"><source>State</source><target state="new">State</target></trans-unit>
      <trans-unit id="Review" xml:space="preserve"><source>Review</source><target state="needs-review-l10n">בדיקה</target></trans-unit>
      <trans-unit id="Skip" translate="no" xml:space="preserve"><source>Skip</source></trans-unit>
    </body>
  </file>
</xliff>
"""
    with tempfile.TemporaryDirectory() as folder:
        os.makedirs(os.path.join(folder, "he.xcloc", "Localized Contents"))
        path = os.path.join(folder, "he.xcloc", "Localized Contents", "he.xliff")
        with open(path, "w", encoding="utf-8") as handle:
            handle.write(document)
        files = find_xliff_files(folder, "he")
        missing, totals, needs_review = check_file(files[0], "he")
    ok = (
        len(files) == 1
        and [key for _, key, _ in missing] == ["New", "Empty", "State"]
        and totals == {"App/Localizable.xcstrings": 5}
        and needs_review == 1
    )
    print("self-test: passed" if ok else f"self-test: FAILED {missing} {totals} {needs_review}")
    return 0 if ok else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("path", nargs="?", help="export folder, .xcloc or .xliff")
    parser.add_argument("--language", default="he", help="language to check (default: he)")
    parser.add_argument("--list", action="store_true", help="also print the number of strings per catalog")
    parser.add_argument("--self-test", action="store_true", help="check this script against a sample")
    arguments = parser.parse_args()

    if arguments.self_test:
        return self_test()
    if not arguments.path:
        parser.error("path is required")

    files = find_xliff_files(arguments.path, arguments.language)
    if not files:
        print(f"l10n-xliff-check: no {arguments.language}.xliff below {arguments.path}", file=sys.stderr)
        return 2

    all_missing: list[tuple[str, str, str]] = []
    all_totals: dict[str, int] = {}
    review = 0
    for path in files:
        try:
            missing, totals, needs_review = check_file(path, arguments.language)
        except ET.ParseError as error:
            print(f"l10n-xliff-check: {path}: {error}", file=sys.stderr)
            return 2
        all_missing += missing
        review += needs_review
        for original, count in totals.items():
            all_totals[original] = all_totals.get(original, 0) + count

    if arguments.list or all_missing:
        for original in sorted(all_totals):
            print(f"{original}: {all_totals[original]} strings")
    for original, key, source in all_missing:
        shown = source if source == key else f"{key} ({source})"
        print(f"error: {original}: no {arguments.language} translation for: {shown!r}")
    total = sum(all_totals.values())
    print(
        f"l10n-xliff-check: {total} strings in {len(all_totals)} catalog(s), "
        f"{len(all_missing)} without a {arguments.language} translation, {review} marked for review"
    )
    return 1 if all_missing else 0


if __name__ == "__main__":
    sys.exit(main())
