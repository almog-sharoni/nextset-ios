#!/usr/bin/env python3
"""Add (or change) a string in a String Catalog, with its Hebrew translation.

    scripts/l10n-add.py "Start workout" "התחל אימון" --comment "Today: button that starts the due workout"
    scripts/l10n-add.py "Step %lld of %lld" "שלב %1$lld מתוך %2$lld" --comment "Onboarding progress"
    scripts/l10n-add.py --widgets "Today" "היום" --comment "Widget title"
    scripts/l10n-add.py --remove "Delete set"

The key is the English text exactly as it is written in the Swift source. An interpolation becomes a
placeholder: "\\(count) sets" is the key "%lld sets" (Int), "%@" for a String, "%lf" for a Double; with
more than one placeholder the Hebrew text numbers them ("%1$lld", "%2$@").

The catalog is written the way the repository keeps it: keys sorted, two-space indentation, UTF-8, one
entry per key with a comment and a Hebrew value in state "translated". Using this script instead of
editing the JSON by hand keeps the file in one shape, so two engineers who add different strings get a
merge conflict only when their keys are neighbours.

Afterwards run `scripts/l10n-audit.py`: it tells whether every string in the sources is in the catalog.

Exit status: 0 = written (or nothing to do), 1 = refused (see the message), 2 = cannot run.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_CATALOG = "App/NextSet/Resources/Localizable.xcstrings"
WIDGETS_CATALOG = "App/NextSetWidgets/Localizable.xcstrings"
WORKOUT_CATALOG = "App/NextSet/Resources/Workout.xcstrings"

PLACEHOLDER = re.compile(r"%(?:\d+\$)?(lld|lf|@|d|f|ld|lu|llu)")


def placeholders(text: str) -> list[str]:
    """The format specifiers of a text, sorted: the key and its translation must agree on them."""
    return sorted(match.group(1) for match in PLACEHOLDER.finditer(text.replace("%%", "")))


def load(path: Path) -> dict:
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def dump(catalog: dict) -> str:
    catalog["strings"] = dict(sorted(catalog["strings"].items()))
    return json.dumps(catalog, indent=2, ensure_ascii=False) + "\n"


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("key", help="the English text, exactly as in the Swift source")
    parser.add_argument("hebrew", nargs="?", help="the Hebrew translation")
    parser.add_argument("--comment", default=None, help="where the string is shown (for translators)")
    parser.add_argument("--widgets", action="store_true", help=f"use {WIDGETS_CATALOG}")
    parser.add_argument("--workout", action="store_true", help=f"use {WORKOUT_CATALOG} (table: \"Workout\")")
    parser.add_argument("--catalog", default=None, help="another catalog, relative to the repository root")
    parser.add_argument("--remove", action="store_true", help="remove the key instead of adding it")
    parser.add_argument("--force", action="store_true", help="replace an existing translation")
    args = parser.parse_args(argv)

    relative = args.catalog or (WIDGETS_CATALOG if args.widgets else WORKOUT_CATALOG if args.workout else APP_CATALOG)
    path = ROOT / relative
    try:
        catalog = load(path)
    except (OSError, ValueError) as error:
        print(f"l10n-add: cannot read {relative}: {error}", file=sys.stderr)
        return 2
    strings = catalog.setdefault("strings", {})

    if args.remove:
        if args.key not in strings:
            print(f"l10n-add: \"{args.key}\" is not in {relative}; nothing to do")
            return 0
        del strings[args.key]
        path.write_text(dump(catalog), encoding="utf-8")
        print(f"l10n-add: removed \"{args.key}\" from {relative}")
        return 0

    if not args.hebrew or not args.hebrew.strip():
        print("l10n-add: the Hebrew translation is missing", file=sys.stderr)
        return 1
    if not args.key.strip():
        print("l10n-add: the key is empty", file=sys.stderr)
        return 1
    if placeholders(args.key) != placeholders(args.hebrew):
        print(
            f"l10n-add: the placeholders differ: key {placeholders(args.key)}, Hebrew {placeholders(args.hebrew)}",
            file=sys.stderr,
        )
        return 1

    existing = strings.get(args.key)
    if existing is not None:
        current = existing.get("localizations", {}).get("he", {}).get("stringUnit", {}).get("value")
        same_comment = args.comment is None or existing.get("comment") == args.comment
        if current == args.hebrew and same_comment:
            print(f"l10n-add: \"{args.key}\" is already in {relative}; nothing to do")
            return 0
        if current is not None and current != args.hebrew and not args.force:
            print(
                f"l10n-add: \"{args.key}\" already has the translation \"{current}\". "
                "One English text has one translation; pass --force to replace it for every use.",
                file=sys.stderr,
            )
            return 1

    entry = dict(existing or {})
    comment = args.comment if args.comment is not None else entry.get("comment")
    if not comment:
        print("l10n-add: a new string needs --comment (where is it shown?)", file=sys.stderr)
        return 1
    entry["comment"] = comment
    entry["localizations"] = dict(entry.get("localizations", {}))
    entry["localizations"]["he"] = {"stringUnit": {"state": "translated", "value": args.hebrew}}
    strings[args.key] = dict(sorted(entry.items()))
    path.write_text(dump(catalog), encoding="utf-8")
    print(f"l10n-add: {'changed' if existing is not None else 'added'} \"{args.key}\" in {relative}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
