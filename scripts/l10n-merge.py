#!/usr/bin/env python3
"""Three-way merge driver for String Catalogs (*.xcstrings).

    python3 scripts/l10n-merge.py <ancestor> <ours> <theirs>      (git passes %O %A %B)
    python3 scripts/l10n-merge.py --self-test

Git calls it instead of its line merge for every file with the attribute `merge=xcstrings`
(.gitattributes). Two branches that both add strings merge without a conflict: the keys are united.
The result is written to <ours> in the format scripts/l10n-add.py writes (keys sorted, two-space
indentation, UTF-8, one trailing line break), so a merge never reorders or reformats the catalog.

What is merged, value by value (a key, its comment, its translation in one language, ...):
  - changed on one side only             -> that side's value (an added key is added, a removed key is removed)
  - changed on both sides, same result   -> that result
  - changed on both sides, differently   -> CONFLICT: our value is kept in the file, the path and both
                                            values are printed, and the exit status is 1
After a conflict the file is still a valid catalog. Decide which text is right, set it with
`scripts/l10n-add.py "<key>" "<Hebrew>" --force`, then `git add` the catalog and continue the merge.

Once per clone (worktrees share it):
    git config merge.xcstrings.name "String Catalog three-way merge"
    git config merge.xcstrings.driver "python3 scripts/l10n-merge.py %O %A %B"
Without this configuration git falls back to its line merge, which is what happened before.

Exit status: 0 merged cleanly, 1 merged with conflicts, 2 a file is not a readable catalog (git then
reports a conflict and leaves <ours> untouched).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

MISSING = object()


def load(path: str) -> dict:
    """A catalog as a dictionary. An empty or absent file (a catalog added on both sides) is empty."""
    file = Path(path)
    if not file.exists():
        return {}
    text = file.read_text(encoding="utf-8")
    if not text.strip():
        return {}
    catalog = json.loads(text)
    if not isinstance(catalog, dict):
        raise ValueError(f"{path}: the top level is not an object")
    return catalog


def dump(catalog: dict) -> str:
    """The text of a catalog, byte for byte as scripts/l10n-add.py writes it."""
    if isinstance(catalog.get("strings"), dict):
        catalog["strings"] = dict(sorted(catalog["strings"].items()))
    return json.dumps(catalog, indent=2, ensure_ascii=False) + "\n"


def show(value) -> str:
    if value is MISSING:
        return "(removed)"
    return json.dumps(value, ensure_ascii=False, sort_keys=True)


def merge(base, ours, theirs, path: tuple, conflicts: list):
    """The three-way merge of one value. `MISSING` stands for "not there"."""
    if ours is MISSING and theirs is MISSING:
        return MISSING
    if ours is not MISSING and theirs is not MISSING and ours == theirs:
        return ours
    if base is not MISSING and theirs is not MISSING and base == theirs:
        return ours
    if base is not MISSING and ours is not MISSING and base == ours:
        return theirs
    if theirs is MISSING and base is MISSING:
        return ours
    if ours is MISSING and base is MISSING:
        return theirs
    if isinstance(ours, dict) and isinstance(theirs, dict):
        base_dict = base if isinstance(base, dict) else {}
        # Our order first, then what only they have; "strings" is sorted again when written.
        keys = list(ours) + [key for key in theirs if key not in ours]
        result = {}
        for key in keys:
            merged = merge(
                base_dict.get(key, MISSING), ours.get(key, MISSING), theirs.get(key, MISSING),
                path + (key,), conflicts,
            )
            if merged is not MISSING:
                result[key] = merged
        # An entry of "strings" is kept with sorted fields, like l10n-add.py writes it.
        if len(path) == 2 and path[0] == "strings":
            result = dict(sorted(result.items()))
        return result
    conflicts.append((path, ours, theirs))
    return ours


def describe(path: tuple) -> str:
    """`strings / "Start workout" / localizations / he / stringUnit / value`, readable in a terminal."""
    parts = []
    for index, part in enumerate(path):
        parts.append(json.dumps(part, ensure_ascii=False) if index == 1 and path[0] == "strings" else str(part))
    return " / ".join(parts)


def merge_files(base_path: str, ours_path: str, theirs_path: str) -> int:
    try:
        base, ours, theirs = load(base_path), load(ours_path), load(theirs_path)
    except (OSError, ValueError) as problem:
        print(f"l10n-merge: cannot read a catalog: {problem}", file=sys.stderr)
        return 2
    conflicts: list = []
    merged = merge(base, ours, theirs, (), conflicts)
    if merged is MISSING:
        merged = {}
    Path(ours_path).write_text(dump(merged), encoding="utf-8")
    if not conflicts:
        return 0
    print(f"l10n-merge: {len(conflicts)} conflict(s) in a String Catalog; our value was kept:", file=sys.stderr)
    for path, mine, theirs_value in conflicts:
        print(f"  {describe(path)}", file=sys.stderr)
        print(f"    ours:   {show(mine)}", file=sys.stderr)
        print(f"    theirs: {show(theirs_value)}", file=sys.stderr)
    print('l10n-merge: fix each with  scripts/l10n-add.py "<key>" "<Hebrew>" --force  then  git add <catalog>',
          file=sys.stderr)
    return 1


# ----------------------------------------------------------------------------------------------------
# Self-test
# ----------------------------------------------------------------------------------------------------

def entry(hebrew: str, comment: str = "Test") -> dict:
    return {"comment": comment, "localizations": {"he": {"stringUnit": {"state": "translated", "value": hebrew}}}}


def catalog(strings: dict) -> dict:
    return {"sourceLanguage": "en", "strings": dict(strings), "version": "1.0"}


def self_test() -> int:
    import tempfile

    failures = []

    def check(name: str, condition: bool) -> None:
        if not condition:
            failures.append(name)

    def run(base: dict, ours: dict, theirs: dict) -> tuple[int, dict, str]:
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for name, content in (("base", base), ("ours", ours), ("theirs", theirs)):
                path = Path(folder) / name
                path.write_text(dump(json.loads(json.dumps(content))), encoding="utf-8")
                paths.append(str(path))
            stderr, sys.stderr = sys.stderr, open(Path(folder) / "stderr", "w", encoding="utf-8")
            try:
                status = merge_files(*paths)
            finally:
                sys.stderr.close()
                sys.stderr = stderr
            text = Path(paths[1]).read_text(encoding="utf-8")
            return status, json.loads(text), text

    base = catalog({"Cancel": entry("ביטול"), "Save": entry("שמירה")})

    # Both sides add different keys: united, sorted, no conflict.
    ours = catalog({**base["strings"], "Zebra": entry("זברה"), "Add set": entry("הוספת סט")})
    theirs = catalog({**base["strings"], "Finish": entry("סיום"), "%lld sets": entry("%lld סטים")})
    status, merged, text = run(base, ours, theirs)
    check("union: status", status == 0)
    check("union: keys", list(merged["strings"]) == sorted(["Cancel", "Save", "Zebra", "Add set", "Finish", "%lld sets"]))
    check("union: format", text == dump(merged) and text.endswith("}\n") and not text.endswith("\n\n"))
    check("union: Hebrew is not escaped", "הוספת סט" in text)

    # Both sides add the same key with the same translation.
    same = catalog({**base["strings"], "Done": entry("סיום")})
    status, merged, _ = run(base, same, same)
    check("same addition: status", status == 0)
    check("same addition: key", merged["strings"]["Done"] == entry("סיום"))

    # Both sides add the same key with different translations: conflict, ours kept, file valid.
    ours = catalog({**base["strings"], "Done": entry("סיום")})
    theirs = catalog({**base["strings"], "Done": entry("בוצע"), "Other": entry("אחר")})
    status, merged, _ = run(base, ours, theirs)
    check("different translations: status", status == 1)
    check("different translations: ours kept", merged["strings"]["Done"] == entry("סיום"))
    check("different translations: the rest is merged", merged["strings"]["Other"] == entry("אחר"))

    # Same key, same translation, different comments: only the comment conflicts.
    ours = catalog({**base["strings"], "Done": entry("סיום", "Button A")})
    theirs = catalog({**base["strings"], "Done": entry("סיום", "Button B")})
    status, merged, _ = run(base, ours, theirs)
    check("different comments: status", status == 1)
    check("different comments: ours kept", merged["strings"]["Done"]["comment"] == "Button A")

    # One side changes a translation, the other leaves it: the change wins.
    theirs = catalog({"Cancel": entry("בטל"), "Save": entry("שמירה")})
    status, merged, _ = run(base, base, theirs)
    check("one-sided change: status", status == 0)
    check("one-sided change: value", merged["strings"]["Cancel"] == entry("בטל"))

    # One side removes a key, the other adds one: both happen.
    ours = catalog({"Save": entry("שמירה")})
    theirs = catalog({**base["strings"], "New": entry("חדש")})
    status, merged, _ = run(base, ours, theirs)
    check("removal and addition: status", status == 0)
    check("removal and addition: keys", list(merged["strings"]) == ["New", "Save"])

    # One side removes a key, the other changes it: conflict.
    theirs = catalog({"Cancel": entry("בטל"), "Save": entry("שמירה")})
    status, merged, _ = run(base, ours, theirs)
    check("removal against change: status", status == 1)
    check("removal against change: ours kept", "Cancel" not in merged["strings"])

    # Each side changes a different language of the same key: merged.
    ours = json.loads(json.dumps(base))
    ours["strings"]["Save"]["localizations"]["fr"] = {"stringUnit": {"state": "translated", "value": "Enregistrer"}}
    theirs = json.loads(json.dumps(base))
    theirs["strings"]["Save"]["localizations"]["he"]["stringUnit"]["value"] = "שמור"
    status, merged, _ = run(base, ours, theirs)
    check("two languages: status", status == 0)
    check("two languages: both", merged["strings"]["Save"]["localizations"]["fr"]["stringUnit"]["value"] == "Enregistrer"
          and merged["strings"]["Save"]["localizations"]["he"]["stringUnit"]["value"] == "שמור")

    # A file that is not JSON: status 2, ours untouched.
    with tempfile.TemporaryDirectory() as folder:
        paths = [str(Path(folder) / name) for name in ("base", "ours", "theirs")]
        Path(paths[0]).write_text(dump(base), encoding="utf-8")
        Path(paths[1]).write_text("<<<<<<< not json\n", encoding="utf-8")
        Path(paths[2]).write_text(dump(base), encoding="utf-8")
        stderr, sys.stderr = sys.stderr, open(Path(folder) / "stderr", "w", encoding="utf-8")
        try:
            status = merge_files(*paths)
        finally:
            sys.stderr.close()
            sys.stderr = stderr
        check("unreadable: status", status == 2)
        check("unreadable: untouched", Path(paths[1]).read_text(encoding="utf-8") == "<<<<<<< not json\n")

    # The catalogs of the repository are written exactly as this script writes them, and merging a
    # catalog with itself changes nothing.
    root = Path(__file__).resolve().parent.parent
    for found in sorted(root.glob("App/**/*.xcstrings")):
        original = found.read_text(encoding="utf-8")
        check(f"byte-stable: {found.relative_to(root)}", dump(json.loads(original)) == original)
        conflicts: list = []
        again = merge(json.loads(original), json.loads(original), json.loads(original), (), conflicts)
        check(f"identity: {found.relative_to(root)}", dump(again) == original and not conflicts)

    if failures:
        for failure in failures:
            print(f"l10n-merge self-test FAILED: {failure}", file=sys.stderr)
        return 1
    print("l10n-merge self-test: ok")
    return 0


def main(argv: list[str]) -> int:
    if argv == ["--self-test"]:
        return self_test()
    if len(argv) < 3 or argv[0].startswith("-"):
        print(__doc__, file=sys.stderr)
        return 2
    return merge_files(argv[0], argv[1], argv[2])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
