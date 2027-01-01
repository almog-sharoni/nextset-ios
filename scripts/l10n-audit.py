#!/usr/bin/env python3
"""Localization audit without Xcode: do the String Catalogs cover the strings in the Swift sources?

    scripts/l10n-audit.py                 # audit every target (see TARGETS below)
    scripts/l10n-audit.py --list          # also print every localizable literal that was found
    scripts/l10n-audit.py --strict        # unused catalog keys are errors too
    scripts/l10n-audit.py --self-test     # run the built-in tests of the Swift scanner

What it checks, per target (a set of source folders and one Localizable.xcstrings):

  error    a localizable string literal in the sources has no key in the catalog
  error    a catalog key has no Hebrew translation (missing, empty, or not in state "translated")
  error    a String(localized:) without `bundle:`: it would ignore the language chosen inside the app
  warning  a catalog key is not used by any literal in the sources (an error with --strict)

and for every InfoPlist.xcstrings: every key has English and Hebrew.

Exit status: 0 = clean (warnings allowed), 1 = errors, 2 = cannot run (bad arguments, unreadable file).

What counts as a localizable literal. Xcode extracts a string literal when its type is LocalizedStringKey or
LocalizedStringResource, or when it is passed to String(localized:). Without a compiler this script
recognises, by name:

  - the first, unlabelled argument of SwiftUI views and modifiers that take a localized title
    (Text, Label, Button, Toggle, Picker, Section, .navigationTitle, .accessibilityLabel, ...: FIRST_ARGUMENT);
  - labelled arguments that are always localized (String(localized:), .accessibilityAction(named:), ...: LABELLED);
  - arguments of the project's own functions and initializers whose parameter is declared as
    LocalizedStringResource or LocalizedStringKey, and of memberwise initializers of types with such stored
    properties (found by reading the declarations in the same sources: PrimaryButton("Start workout"),
    EmptyState(title: "No plan yet"), ...);
  - a literal assigned to, or returned from, a declaration with one of these types
    (let title: LocalizedStringResource = "...", var title: LocalizedStringResource { "..." }).

Text(verbatim:) and every other labelled argument is not localized. A line that contains the comment
`l10n:ignore` is skipped. A literal followed by `table: "Name"` belongs to the catalog of that name ("tables" in
TARGETS). Interpolations are matched against the catalog's placeholders: the literal
"Step \\(n) of \\(count)" matches the key "Step %lld of %lld".

The macOS CI job runs the compiler's own extraction as a second check (D-265 in docs/DECISIONS.md), so a
literal this script does not recognise is still caught there.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Every target: the folders whose Swift files are compiled into it and its String Catalog.
TARGETS = [
    {
        "name": "NextSet",
        "sources": ["App/NextSet", "App/Shared"],
        "catalog": "App/NextSet/Resources/Localizable.xcstrings",
        # Strings with `table: "Workout"`.
        "tables": {"Workout": "App/NextSet/Resources/Workout.xcstrings"},
    },
    {
        "name": "NextSetWidgets",
        "sources": ["App/NextSetWidgets", "App/Shared"],
        "catalog": "App/NextSetWidgets/Localizable.xcstrings",
    },
]

# Catalogs of Info.plist strings: every key needs English and Hebrew.
INFO_PLIST_CATALOGS = [
    "App/NextSet/Resources/InfoPlist.xcstrings",
    "App/NextSetWidgets/InfoPlist.xcstrings",
]

REQUIRED_LANGUAGE = "he"

# Types whose string literals Xcode extracts.
LOCALIZED_TYPES = {"LocalizedStringResource", "LocalizedStringKey"}

# Callees whose first, unlabelled argument is a localized title.
FIRST_ARGUMENT = {
    # SwiftUI views
    "Text", "Label", "Button", "Toggle", "Picker", "Section", "NavigationLink", "LabeledContent", "Link",
    "Menu", "DisclosureGroup", "TextField", "SecureField", "Stepper", "DatePicker", "MultiDatePicker",
    "ColorPicker", "ProgressView", "GroupBox", "ShareLink", "ContentUnavailableView", "Tab", "ControlGroup",
    # SwiftUI modifiers
    "navigationTitle", "navigationSubtitle", "navigationBarTitle", "accessibilityLabel", "accessibilityHint",
    "accessibilityValue", "alert", "confirmationDialog", "help", "badge",
    # Foundation, App Intents, WidgetKit
    "LocalizedStringResource", "LocalizedStringKey", "IntentDescription", "IntentDialog",
    "configurationDisplayName", "description",
}

# (callee, label) pairs that are localized. The callee "*" means any callee.
LABELLED = {
    ("*", "localized"),
    ("searchable", "prompt"),
    ("accessibilityAction", "named"),
    ("Parameter", "title"),
    ("Parameter", "description"),
    ("AppShortcut", "shortTitle"),
    ("TypeDisplayRepresentation", "name"),
    ("DisplayRepresentation", "title"),
    ("DisplayRepresentation", "subtitle"),
}

IGNORE_MARKER = "l10n:ignore"

# One printf-style placeholder of a catalog key, as produced by a Swift interpolation.
PLACEHOLDER = r"%(?:\d+\$)?(?:@|lld|llu|ld|lu|d|u|lf|f|\.\d+l?f|arg)"


# --------------------------------------------------------------------------------------------------------
# Swift scanner
# --------------------------------------------------------------------------------------------------------


@dataclass
class Literal:
    """A string literal: its text pieces and the number of interpolations between them."""

    pieces: list[str]  # len(pieces) == interpolations + 1
    line: int

    @property
    def interpolations(self) -> int:
        return len(self.pieces) - 1

    def pattern(self) -> re.Pattern[str]:
        """A regular expression that matches the catalog keys this literal can have."""
        escaped = [re.escape(piece.replace("%", "%%")) for piece in self.pieces]
        return re.compile(PLACEHOLDER.join(escaped), re.DOTALL)

    def display(self) -> str:
        return "%…".join(self.pieces) if self.interpolations else self.pieces[0]


@dataclass
class Candidate:
    """A literal together with where it stands."""

    literal: Literal
    path: str
    callee: str | None = None  # the function or type being called; None outside a call
    label: str | None = None  # the argument label; None for an unlabelled argument
    index: int = 0  # position of the argument in the call
    table: str | None = None  # the text of a `table:` argument after it; None: Localizable
    typed: bool = False  # assigned to or returned from a declaration with a localized type


@dataclass
class Frame:
    kind: str  # "(", "[" or "{"
    callee: str | None = None
    declaration: bool = False  # the parameter list of a func or init
    index: int = 0
    label: str | None = None
    tokens: list[str] = field(default_factory=list)  # tokens of the current argument
    literals: list[Candidate] = field(default_factory=list)  # for "(": the literals among the arguments so far
    type_name: str | None = None  # for "{": the type whose body this is
    returns_localized: bool = False  # for "{": a body that returns a localized type


class ScanError(Exception):
    pass


class SwiftScanner:
    """Reads one Swift file and collects string literals with their call context, and the parameters of
    the file's own functions and initializers that have a localized type."""

    IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
    TYPE_KEYWORDS = {"struct", "class", "enum", "actor", "extension", "protocol"}

    def __init__(self, text: str, path: str):
        self.text = text
        self.path = path
        self.pos = 0
        self.line = 1
        self.candidates: list[Candidate] = []
        # callee -> set of labels (str) and positions (int) of parameters with a localized type
        self.declared: dict[str, set] = {}
        self.ignored_lines: set[int] = set()

    # -- low-level reading --

    def _advance(self, count: int = 1) -> None:
        chunk = self.text[self.pos:self.pos + count]
        self.line += chunk.count("\n")
        self.pos += count

    def _skip_line_comment(self) -> None:
        end = self.text.find("\n", self.pos)
        end = len(self.text) if end == -1 else end
        if IGNORE_MARKER in self.text[self.pos:end]:
            self.ignored_lines.add(self.line)
        self._advance(end - self.pos)

    def _skip_block_comment(self) -> None:
        depth = 0
        while self.pos < len(self.text):
            two = self.text[self.pos:self.pos + 2]
            if two == "/*":
                depth += 1
                self._advance(2)
            elif two == "*/":
                depth -= 1
                self._advance(2)
                if depth == 0:
                    return
            else:
                self._advance()
        raise ScanError(f"{self.path}: unterminated block comment")

    def _read_string(self) -> Literal:
        """Reads a string literal starting at self.pos (at `"`, `\"\"\"` or `#"`)."""
        start_line = self.line
        hashes = 0
        while self.text[self.pos + hashes] == "#":
            hashes += 1
        self._advance(hashes)
        multiline = self.text.startswith('"""', self.pos)
        quote = '"""' if multiline else '"'
        self._advance(len(quote))
        closing = quote + "#" * hashes
        escape = "\\" + "#" * hashes
        pieces: list[str] = [""]
        while True:
            if self.pos >= len(self.text):
                raise ScanError(f"{self.path}:{start_line}: unterminated string literal")
            if self.text.startswith(closing, self.pos):
                self._advance(len(closing))
                break
            if self.text.startswith(escape, self.pos):
                self._advance(len(escape))
                char = self.text[self.pos]
                if char == "(":
                    self._skip_interpolation()
                    pieces.append("")
                elif char == "u" and self.text[self.pos + 1] == "{":
                    end = self.text.index("}", self.pos)
                    pieces[-1] += chr(int(self.text[self.pos + 2:end], 16))
                    self._advance(end + 1 - self.pos)
                elif char == "\n" and multiline:
                    self._advance()  # line continuation
                else:
                    pieces[-1] += {"n": "\n", "t": "\t", "r": "\r", "0": "\0"}.get(char, char)
                    self._advance()
                continue
            if self.text[self.pos] == "\n" and not multiline:
                raise ScanError(f"{self.path}:{start_line}: unterminated string literal")
            pieces[-1] += self.text[self.pos]
            self._advance()
        if multiline:
            pieces = self._strip_multiline_indentation(pieces)
        return Literal(pieces=pieces, line=start_line)

    @staticmethod
    def _strip_multiline_indentation(pieces: list[str]) -> list[str]:
        """Removes the first newline, the last line and its indentation from a multi-line literal."""
        marker = "\x00"
        joined = marker.join(pieces)
        lines = joined.split("\n")
        indentation = lines[-1] if lines[-1].strip() == "" else ""
        body = lines[1:-1]
        stripped = [line[len(indentation):] if line.startswith(indentation) else line for line in body]
        return "\n".join(stripped).split(marker)

    def _skip_interpolation(self) -> None:
        """Skips `( ... )` of an interpolation, including nested parentheses and strings."""
        depth = 0
        while self.pos < len(self.text):
            char = self.text[self.pos]
            if char == '"' or (char == "#" and self.text[self.pos + 1:self.pos + 2] in ('"', "#")):
                self._read_string()
                continue
            if char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
                if depth == 0:
                    self._advance()
                    return
            self._advance()
        raise ScanError(f"{self.path}: unterminated interpolation")

    # -- scanning --

    def scan(self) -> None:
        stack: list[Frame] = [Frame(kind="{")]
        history: list[str] = []  # the significant tokens read so far (identifiers and punctuation)
        pending_type: str | None = None  # name after struct/class/enum/extension, waiting for its "{"
        pending_literal: Candidate | None = None  # a literal waiting for the token after it
        text = self.text

        def note(token: str) -> None:
            history.append(token)
            if len(history) > 64:
                del history[:32]
            top = stack[-1]
            if top.kind == "(":
                top.tokens.append(token)

        def enclosing_type() -> str | None:
            for frame in reversed(stack):
                if frame.kind == "{" and frame.type_name:
                    return frame.type_name
            return None

        def in_localized_body() -> bool:
            for frame in reversed(stack):
                if frame.kind == "{":
                    return frame.returns_localized
            return False

        def finish_parameter(frame: Frame) -> None:
            """Records a parameter of a declaration when its type is localized."""
            tokens = frame.tokens
            if not frame.declaration or frame.callee is None or ":" not in tokens:
                return
            colon = tokens.index(":")
            names = [token for token in tokens[:colon] if self.IDENT.fullmatch(token)]
            type_tokens = tokens[colon + 1:]
            if "=" in type_tokens:
                type_tokens = type_tokens[:type_tokens.index("=")]
            type_names = [t for t in type_tokens if self.IDENT.fullmatch(t) and t not in ("escaping", "autoclosure")]
            if not names or len(type_names) != 1 or type_names[0] not in LOCALIZED_TYPES:
                return
            key: object = frame.index if names[0] == "_" else names[0]
            self.declared.setdefault(frame.callee, set()).add(key)

        def settle(next_token: str) -> None:
            """Decides about the literal that stands before `next_token`."""
            nonlocal pending_literal
            candidate, pending_literal = pending_literal, None
            if candidate is None:
                return
            if candidate.callee is not None or candidate.label is not None:
                if next_token in (",", ")"):
                    self.candidates.append(candidate)
            elif candidate.typed and next_token not in (".", "+", "(", "["):
                self.candidates.append(candidate)

        while self.pos < len(text):
            char = text[self.pos]
            two = text[self.pos:self.pos + 2]
            if char in " \t\r\n":
                self._advance()
                continue
            if two == "//":
                self._skip_line_comment()
                continue
            if two == "/*":
                self._skip_block_comment()
                continue
            if char == '"' or (char == "#" and re.match(r'#+"', text[self.pos:self.pos + 8])):
                settle('"')
                literal = self._read_string()
                top = stack[-1]
                previous = history[-1] if history else ""
                candidate = Candidate(literal=literal, path=self.path)
                if top.kind == "(" and not top.declaration and not top.tokens:
                    candidate.callee, candidate.label, candidate.index = top.callee, top.label, top.index
                    if top.label == "table":
                        for earlier in top.literals:
                            earlier.table = literal.pieces[0]
                    top.literals.append(candidate)
                    pending_literal = candidate
                elif top.kind == "(" and top.declaration:
                    pass  # a default value in a declaration: checked where the function is called
                elif top.kind == "{":
                    before = history[-3:]
                    typed_assignment = (
                        previous == "="
                        and len(before) >= 2
                        and (before[-2] in LOCALIZED_TYPES or (before[-2] == "?" and len(before) == 3
                                                               and before[-3] in LOCALIZED_TYPES))
                    )
                    typed_return = in_localized_body() and previous in ("{", ":", "return", "?", "}")
                    if typed_assignment or typed_return:
                        candidate.typed = True
                        pending_literal = candidate
                note('"')
                continue
            match = self.IDENT.match(text, self.pos)
            if match:
                token = match.group(0)
                settle(token)
                if history and history[-1] in self.TYPE_KEYWORDS and stack[-1].kind == "{":
                    pending_type = token
                if (
                    token in LOCALIZED_TYPES
                    and stack[-1].kind == "{"
                    and stack[-1].type_name is not None
                    and len(history) >= 3
                    and history[-1] == ":"
                    and history[-3] in ("let", "var")
                ):
                    # A stored property: a parameter of the type's memberwise initializer.
                    self.declared.setdefault(stack[-1].type_name, set()).add(history[-2])
                note(token)
                self._advance(len(token))
                continue
            # punctuation
            if two == "->":
                settle("->")
                note("->")
                self._advance(2)
                continue
            settle(char)
            top = stack[-1]
            if char == "(":
                previous = history[-1] if history else ""
                before = history[-2] if len(history) > 1 else ""
                frame = Frame(kind="(")
                if previous == "init" or (previous in ("?", "!") and before == "init"):
                    if before == "." or (len(history) > 2 and history[-3] == "." and previous in ("?", "!")):
                        frame.callee = None  # a call like `self.init(` or `.init(`
                    else:
                        frame.callee, frame.declaration = enclosing_type(), True
                elif self.IDENT.fullmatch(previous or ""):
                    frame.callee = previous
                    frame.declaration = before == "func"
                elif previous == ">" and before and self.IDENT.fullmatch(before):
                    pass  # generic call or declaration: not tracked
                note("(")
                stack.append(frame)
                self._advance()
                continue
            if char == "[":
                note("[")
                stack.append(Frame(kind="["))
                self._advance()
                continue
            if char == "{":
                frame = Frame(kind="{")
                if pending_type is not None:
                    frame.type_name, pending_type = pending_type, None
                previous = history[-1] if history else ""
                before = history[-2] if len(history) > 1 else ""
                if previous in LOCALIZED_TYPES or (previous == "?" and before in LOCALIZED_TYPES):
                    frame.returns_localized = True
                elif previous in (")", "in") or frame.type_name is not None:
                    frame.returns_localized = False
                else:
                    frame.returns_localized = in_localized_body()
                note("{")
                stack.append(frame)
                self._advance()
                continue
            if char in ")]}":
                opener = {")": "(", "]": "[", "}": "{"}[char]
                if len(stack) > 1 and stack[-1].kind == opener:
                    closed = stack.pop()
                    if closed.kind == "(":
                        finish_parameter(closed)
                note(char)
                self._advance()
                continue
            if char == "," and top.kind == "(":
                finish_parameter(top)
                top.index += 1
                top.label = None
                top.tokens = []
                history.append(",")
                self._advance()
                continue
            if char == ":" and top.kind == "(" and not top.declaration:
                if len(top.tokens) == 1 and self.IDENT.fullmatch(top.tokens[0]):
                    top.label = top.tokens[0]
                    top.tokens = []
                    history.append(":")
                    self._advance()
                    continue
            note(char)
            self._advance()
        settle("")


# --------------------------------------------------------------------------------------------------------
# Audit
# --------------------------------------------------------------------------------------------------------


def is_localized(candidate: Candidate, declared: dict[str, set]) -> bool:
    if candidate.typed:
        return True
    callee, label = candidate.callee, candidate.label
    if label is not None:
        if ("*", label) in LABELLED or (callee, label) in LABELLED:
            return True
        return callee is not None and label in declared.get(callee, ())
    if callee is None:
        return False
    if candidate.index == 0 and callee in FIRST_ARGUMENT:
        return True
    return candidate.index in declared.get(callee, ())


def swift_files(folders: list[str]) -> list[Path]:
    files: list[Path] = []
    for folder in folders:
        base = ROOT / folder
        if base.is_dir():
            files.extend(sorted(base.rglob("*.swift")))
    return files


def scan_sources(folders: list[str]) -> tuple[list[Candidate], dict[str, set]]:
    candidates: list[Candidate] = []
    declared: dict[str, set] = {}
    for path in swift_files(folders):
        relative = str(path.relative_to(ROOT))
        scanner = SwiftScanner(path.read_text(encoding="utf-8"), relative)
        scanner.scan()
        for callee, keys in scanner.declared.items():
            declared.setdefault(callee, set()).update(keys)
        candidates.extend(c for c in scanner.candidates if c.literal.line not in scanner.ignored_lines)
    return candidates, declared


def string_units(localization: dict) -> list[dict]:
    """Every stringUnit of one language of a catalog entry, through plural and device variations."""
    units: list[dict] = []
    if "stringUnit" in localization:
        units.append(localization["stringUnit"])
    for variation in localization.get("variations", {}).values():
        for case in variation.values():
            units.extend(string_units(case))
    for substitution in localization.get("substitutions", {}).values():
        units.extend(string_units(substitution))
    return units


def translation_problem(entry: dict, language: str) -> str | None:
    """Why `entry` has no usable translation in `language`; None when it has one."""
    if entry.get("shouldTranslate") is False:
        return None
    localization = entry.get("localizations", {}).get(language)
    if localization is None:
        return f"no {language} translation"
    units = string_units(localization)
    if not units:
        return f"empty {language} translation"
    for unit in units:
        if not str(unit.get("value", "")).strip():
            return f"empty {language} translation"
        if unit.get("state") != "translated":
            return f"{language} translation is in state \"{unit.get('state')}\", not \"translated\""
    return None


def load_catalog(relative: str) -> dict:
    path = ROOT / relative
    try:
        catalog = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise SystemExit2(f"{relative}: cannot read the catalog: {error}") from error
    if not isinstance(catalog.get("strings"), dict):
        raise SystemExit2(f"{relative}: not a String Catalog (no \"strings\" object)")
    return catalog


class SystemExit2(Exception):
    pass


class Report:
    def __init__(self) -> None:
        self.errors = 0
        self.warnings = 0

    def error(self, where: str, message: str) -> None:
        self.errors += 1
        print(f"{where}: error: {message}")

    def warning(self, where: str, message: str) -> None:
        self.warnings += 1
        print(f"{where}: warning: {message}")


# `condition ? "One" : "Other"` as the argument of a view: Xcode extracts both texts.
TERNARY = re.compile(r'\?\s*"((?:[^"\\\n]|\\.)*)"\s*:\s*"((?:[^"\\\n]|\\.)*)"')


def ternary_keys(source: str, strings: dict) -> set[str]:
    """The catalog keys that stand in a choice between two literals. Only keeps them from being called unused."""
    found: set[str] = set()
    for match in TERNARY.finditer(source):
        for text in match.groups():
            pieces = [piece.replace('\\"', '"').replace("%", "%%") for piece in re.split(r"\\\([^()]*(?:\([^()]*\))*[^()]*\)", text)]
            pattern = re.compile(PLACEHOLDER.join(re.escape(piece) for piece in pieces), re.DOTALL)
            found.update(key for key in strings if pattern.fullmatch(key))
    return found


def audit_target(target: dict, report: Report, list_literals: bool, strict: bool) -> None:
    candidates, declared = scan_sources(target["sources"])
    literals = [c for c in candidates if is_localized(c, declared)]
    catalogs = {None: target["catalog"], "Localizable": target["catalog"], **target.get("tables", {})}
    for candidate in literals:
        if candidate.table not in catalogs:
            report.error(f"{candidate.path}:{candidate.literal.line}", f"the table {candidate.table!r} has no catalog in scripts/l10n-audit.py")
    for catalog_path in dict.fromkeys(catalogs.values()):
        audit_catalog(target, catalog_path, [c for c in literals if catalogs.get(c.table) == catalog_path], report, list_literals, strict)


def audit_catalog(
    target: dict, catalog_path: str, literals: list[Candidate], report: Report, list_literals: bool, strict: bool
) -> None:
    strings: dict = load_catalog(catalog_path)["strings"]
    used: set[str] = set()
    for candidate in literals:
        literal = candidate.literal
        where = f"{candidate.path}:{literal.line}"
        if literal.interpolations == 0:
            keys = [literal.pieces[0].replace("%", "%%")] if "%" in literal.pieces[0] else [literal.pieces[0]]
            keys = [key for key in keys if key in strings]
        else:
            pattern = literal.pattern()
            keys = [key for key in strings if pattern.fullmatch(key)]
        if list_literals:
            print(f"{where}: literal: {json.dumps(literal.display(), ensure_ascii=False)}")
        if not keys:
            report.error(where, f"{json.dumps(literal.display(), ensure_ascii=False)} is not in {catalog_path}")
        used.update(keys)
    for path in swift_files(target["sources"]):
        used.update(ternary_keys(path.read_text(encoding="utf-8"), strings))
    for key, entry in sorted(strings.items()):
        problem = translation_problem(entry, REQUIRED_LANGUAGE)
        if problem:
            report.error(catalog_path, f"{json.dumps(key, ensure_ascii=False)}: {problem}")
        if key not in used:
            message = f"{json.dumps(key, ensure_ascii=False)} is not used by the sources of {target['name']}"
            if strict:
                report.error(catalog_path, message)
            else:
                report.warning(catalog_path, message)
    print(
        f"{target['name']}, {Path(catalog_path).stem}: {len(literals)} localizable literals, {len(strings)} catalog keys, "
        f"{len(used)} used"
    )


def calls_without_bundle(source: str) -> list[int]:
    """The line numbers of `String(localized:)` calls that pass no `bundle:`.

    Such a call looks the text up in the language the process started in, not in the one chosen inside the app
    (docs/decisions/language.md). A line with `l10n:ignore` is skipped.
    """
    lines = []
    for match in re.finditer(r"\bString\(\s*localized:", source):
        start = source.rfind("\n", 0, match.start()) + 1
        end = source.find("\n", match.start())
        line = source[start:end if end >= 0 else len(source)]
        if "//" in source[start:match.start()] or "l10n:ignore" in line:
            continue
        depth, index = 1, match.start() + len("String(")
        while index < len(source) and depth:
            depth += {"(": 1, ")": -1}.get(source[index], 0)
            index += 1
        if "bundle:" not in source[match.start():index]:
            lines.append(source.count("\n", 0, match.start()) + 1)
    return lines


def audit_languages(report: Report) -> None:
    for path in swift_files(sorted({folder for target in TARGETS for folder in target["sources"]})):
        for line in calls_without_bundle(path.read_text(encoding="utf-8")):
            report.error(f"{path.relative_to(ROOT)}:{line}", "String(localized:) needs `bundle: .appLanguage`")


def audit_info_plist(relative: str, report: Report) -> None:
    if not (ROOT / relative).exists():
        return
    strings: dict = load_catalog(relative)["strings"]
    for key, entry in sorted(strings.items()):
        for language in ("en", REQUIRED_LANGUAGE):
            problem = translation_problem(entry, language)
            if problem:
                report.error(relative, f"{json.dumps(key, ensure_ascii=False)}: {problem}")
    print(f"{relative}: {len(strings)} keys")


# --------------------------------------------------------------------------------------------------------
# Self-test
# --------------------------------------------------------------------------------------------------------

SELF_TEST_SOURCE = r'''
import SwiftUI

/// A component with a localized title.
struct PrimaryButton: View {
    init(_ title: LocalizedStringResource, systemImage: String? = nil, action: @escaping () -> Void) {}
}

struct EmptyState: View {
    init(systemImage: String, title: LocalizedStringResource, message: LocalizedStringResource? = nil) {}
}

private struct Option: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource?
    let identifier: String
}

enum Destination {
    var title: LocalizedStringResource {
        switch self {
        case .plan: LocalizedStringResource("Plan", comment: "a \"comment\" is not a key")
        case .other: "Implicit return"
        }
    }
    var identifier: String { "not.localized" }
}

struct Screen: View {
    let fixed: LocalizedStringResource = "Typed constant"
    let plain: String = "Plain string"

    var body: some View {
        VStack {
            Text("Hello")                                   // key
            Text(verbatim: "Not a key")
            Text("Step \(index + 1) of \(steps.count)", comment: "progress")
            Text("100% \(name)")
            Label("Settings", systemImage: "gearshape")     // key, and the symbol is not one
            Image(systemName: "star")
            Button("Delete", role: .destructive) { print("log line") }
            PrimaryButton("Start workout", systemImage: "play.fill") {}
            EmptyState(systemImage: "tray", title: "No plan yet", message: "Create a plan")
            Text("Skipped") // l10n:ignore
            Text("Multi" + "part")
            feature("lock", text: "Feature line")
            row(title: "Not declared as localized")
        }
        .navigationTitle("Title")
        .accessibilityIdentifier("screen.identifier")
        .accessibilityLabel(Text("Label text"))
        .alert("Alert title", isPresented: $shown) {}
    }

    private func feature(_ systemImage: String, text: LocalizedStringResource) -> some View { EmptyView() }
    private var option: some View { Option(title: "Memberwise title", detail: nil, identifier: "not.a.key") }
    private func row(title: String) -> some View { EmptyView() }

    func spoken() -> String {
        let a = String(localized: "\(value) kilograms", comment: "spoken weight")
        let b = String(localized: "Tab \u{2066}title\u{2069}", table: "Other", bundle: .main)
        let c = """
            Multi-line
            text
            """
        return a + b + c + "\(nested("inner \(deep)"))"
    }
}
'''

SELF_TEST_EXPECTED = [
    "Plan",
    "Implicit return",
    "Typed constant",
    "Hello",
    "Step %… of %…",
    "100% %…",
    "Settings",
    "Delete",
    "Start workout",
    "No plan yet",
    "Create a plan",
    "Feature line",
    "Title",
    "Label text",
    "Alert title",
    "Memberwise title",
    "%… kilograms",
    "Tab \u2066title\u2069",
]


def self_test() -> int:
    scanner = SwiftScanner(SELF_TEST_SOURCE, "<self-test>")
    scanner.scan()
    found = [
        c.literal.display()
        for c in scanner.candidates
        if c.literal.line not in scanner.ignored_lines and is_localized(c, scanner.declared)
    ]
    failures = 0
    if found != SELF_TEST_EXPECTED:
        failures += 1
        print("self-test: the scanner found other literals than expected")
        for text in SELF_TEST_EXPECTED:
            if text not in found:
                print(f"  not found:  {text!r}")
        for text in found:
            if text not in SELF_TEST_EXPECTED:
                print(f"  unexpected: {text!r}")
        print(f"  found order: {found!r}")
    tables = [c.literal.display() for c in scanner.candidates if c.table == "Other"]
    if tables != ["Tab \u2066title\u2069"]:
        failures += 1
        print(f"self-test: literals of the table \"Other\": {tables!r}")
    checks = [
        (Literal(["Step ", " of ", ""], 1), "Step %lld of %lld", True),
        (Literal(["Step ", " of ", ""], 1), "Step %1$lld of %2$lld", True),
        (Literal(["Step ", " of ", ""], 1), "Step one of two", False),
        (Literal(["", " kilograms"], 1), "%@ kilograms", True),
        (Literal(["100% ", ""], 1), "100%% %@", True),
        (Literal(["a.b ", ""], 1), "axb %@", False),
    ]
    for literal, key, expected in checks:
        if bool(literal.pattern().fullmatch(key)) != expected:
            failures += 1
            print(f"self-test: pattern of {literal.pieces!r} against {key!r}: expected {expected}")
    translated = {"localizations": {"he": {"stringUnit": {"state": "translated", "value": "שלום"}}}}
    plural = {"localizations": {"he": {"variations": {"plural": {
        "one": {"stringUnit": {"state": "translated", "value": "סט אחד"}},
        "other": {"stringUnit": {"state": "needs_review", "value": "%lld סטים"}},
    }}}}}
    entry_checks = [
        (translated, None),
        ({"localizations": {}}, "no he translation"),
        ({"shouldTranslate": False}, None),
        ({"localizations": {"he": {"stringUnit": {"state": "translated", "value": " "}}}}, "empty he translation"),
        (plural, 'he translation is in state "needs_review", not "translated"'),
    ]
    for entry, expected in entry_checks:
        if translation_problem(entry, "he") != expected:
            failures += 1
            print(f"self-test: translation_problem({entry!r}) = {translation_problem(entry, 'he')!r}")
    print("self-test: " + ("passed" if failures == 0 else f"{failures} failure(s)"))
    return 0 if failures == 0 else 1


# --------------------------------------------------------------------------------------------------------


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit the String Catalogs against the Swift sources.")
    parser.add_argument("--list", action="store_true", help="print every localizable literal that was found")
    parser.add_argument("--strict", action="store_true", help="unused catalog keys are errors")
    parser.add_argument("--self-test", action="store_true", help="run the built-in tests of the scanner")
    arguments = parser.parse_args()
    if arguments.self_test:
        return self_test()
    report = Report()
    try:
        for target in TARGETS:
            if not (ROOT / target["catalog"]).exists():
                report.error(target["catalog"], "the catalog does not exist")
                continue
            audit_target(target, report, arguments.list, arguments.strict)
        for relative in INFO_PLIST_CATALOGS:
            audit_info_plist(relative, report)
        audit_languages(report)
    except (SystemExit2, ScanError) as error:
        print(f"l10n-audit: {error}", file=sys.stderr)
        return 2
    print(f"l10n-audit: {report.errors} error(s), {report.warnings} warning(s)")
    return 1 if report.errors else 0


if __name__ == "__main__":
    sys.exit(main())
