#!/usr/bin/env python3
"""Decides which UI tests a CI job runs: shards of the whole suite, or only the classes that were asked for.

    scripts/ci-ui-tests.py list
        Every UI test found in Tests/NextSetUITests, one "Class/testMethod" per line.

    scripts/ci-ui-tests.py plan --shards <n> --ref-name <branch> [--event <name>] [--input "<classes>"]
                                [--github-output <file>]
        The jobs of a run, as the matrix of the "ui-tests" job of .github/workflows/ci.yml:
          * a branch "ui/<Class>" or "ui/<label>+<Class>+<Class.testMethod>" runs only those tests, in
            one job. A part that is not the name of a test class is a label ("ui/history+HistoryUITests").
          * a manual run with the input "ui_tests" set ("HistoryUITests SeamsUITests") does the same;
          * everything else (main, a manual run without input, "ui/<anything else>") runs the whole
            suite in <n> shards.
        A part that looks like a test class ("…UITests") but does not exist is an error, not a label:
        a typing mistake must not start the whole suite.

    scripts/ci-ui-tests.py args --shard <i> --of <n> [--only "<classes>"]
        The xcodebuild arguments of one job, one per line: "-only-testing:…" / "-skip-testing:…".
        Shard n of n skips what the other shards run instead of naming its own tests, so a test this
        script does not see (declared in an unusual way) still runs.

    scripts/ci-ui-tests.py timings <job log> [<job log> ...]
        "Class/testMethod seconds" of every test that passed in the given job logs
        (gh run view <run> --job <job> --log > file), in the format of .ci/ui-test-seconds.txt.

    scripts/ci-ui-tests.py --self-test

The shards are balanced with the durations in .ci/ui-test-seconds.txt ("Class/testMethod seconds");
a test that is not listed there counts as 45 s. The file is optional and only tunes the balance: a
new test class needs no entry. No Xcode needed; runs on Linux and macOS.
"""
import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEST_DIR = os.path.join(ROOT, "Tests", "NextSetUITests")
SECONDS_FILE = os.path.join(ROOT, ".ci", "ui-test-seconds.txt")
TARGET = "NextSetUITests"
DEFAULT_SECONDS = 45.0

CLASS = re.compile(r"^\s*(?:(?:final|public|internal|open)\s+)*class\s+(\w+)\b")
METHOD = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|internal|override|final|nonisolated)\s+)*func\s+(test\w*)\s*\(\s*\)")
LOOKS_LIKE_A_CLASS = re.compile(r"^[A-Z]\w*UITests$")
PASSED = re.compile(r"Test Case '-\[" + TARGET + r"\.(\w+) (\w+)\]' passed \(([\d.]+) seconds\)")


class UsageError(Exception):
    pass


def parse_tests(sources):
    """[(class, method)] of the test methods in {path: text}, sorted."""
    found = set()
    for path in sorted(sources):
        current = None
        for line in sources[path].splitlines():
            declared = CLASS.match(line)
            if declared:
                current = declared.group(1)
                continue
            method = METHOD.match(line)
            if method and current:
                found.add((current, method.group(1)))
    return sorted(found)


def read_sources(folder=TEST_DIR):
    sources = {}
    for base, _, names in os.walk(folder):
        for name in names:
            if name.endswith(".swift"):
                path = os.path.join(base, name)
                with open(path, encoding="utf-8") as f:
                    sources[path] = f.read()
    return sources


def read_seconds(path=SECONDS_FILE):
    seconds = {}
    if not os.path.exists(path):
        return seconds
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split("#", 1)[0].split()
            if len(parts) == 2:
                try:
                    seconds[parts[0]] = float(parts[1])
                except ValueError:
                    pass
    return seconds


def shards(tests, count, seconds):
    """Splits the tests into `count` lists with about the same duration. Deterministic."""
    result = [[] for _ in range(count)]
    load = [0.0] * count
    weighted = [(seconds.get(f"{c}/{m}", DEFAULT_SECONDS), c, m) for c, m in tests]
    for weight, c, m in sorted(weighted, key=lambda item: (-item[0], item[1], item[2])):
        index = min(range(count), key=lambda i: (load[i], i))
        result[index].append((c, m))
        load[index] += weight
    return [sorted(part) for part in result], load


def split_tokens(text, separators):
    return [token for token in re.split(separators, text) if token]


def selection(tokens, tests, strict):
    """The tokens that name a test class ("Class") or a test ("Class.method" / "Class/method").

    With `strict` every token must be one; otherwise other tokens are labels, unless they look like a
    test class that does not exist.
    """
    classes = {c for c, _ in tests}
    chosen = []
    for token in tokens:
        name, _, method = token.replace("/", ".").partition(".")
        if name in classes:
            if method and (name, method) not in tests:
                raise UsageError(f"{name} has no test named {method}. Its tests: "
                                 + ", ".join(m for c, m in tests if c == name))
            chosen.append(name + ("." + method if method else ""))
        elif strict or LOOKS_LIKE_A_CLASS.match(name):
            raise UsageError(f'"{token}" is not a UI test class. The classes: ' + ", ".join(sorted(classes)))
    return chosen


def plan(ref_name, event, user_input, shard_count, tests):
    """The matrix {"include": [...]} of a run."""
    chosen = []
    if event == "workflow_dispatch" and user_input.strip():
        chosen = selection(split_tokens(user_input, r"[\s,+]+"), tests, strict=True)
    elif ref_name.startswith("ui/"):
        chosen = selection(split_tokens(ref_name[3:], r"\+"), tests, strict=False)
    if chosen:
        label = " ".join(chosen)
        if len(label) > 60:
            label = label[:57] + "..."
        return {"include": [{"label": label, "shard": 1, "of": 1, "only": " ".join(chosen)}]}
    count = max(1, min(shard_count, len(tests) or 1))
    return {"include": [{"label": f"{i} of {count}", "shard": i, "of": count, "only": ""}
                        for i in range(1, count + 1)]}


def arguments(shard, of, only, tests, seconds):
    """The xcodebuild test filters of one job."""
    if only.strip():
        chosen = selection(split_tokens(only, r"[\s,+]+"), tests, strict=True)
        return [f"-only-testing:{TARGET}/" + token.replace(".", "/") for token in chosen]
    if of <= 1:
        return []
    if not 1 <= shard <= of:
        raise UsageError(f"shard {shard} of {of} does not exist")
    parts, _ = shards(tests, of, seconds)
    if shard < of:
        return [f"-only-testing:{TARGET}/{c}/{m}" for c, m in parts[shard - 1]]
    return [f"-skip-testing:{TARGET}/{c}/{m}" for part in parts[:-1] for c, m in part]


def timings(paths):
    lines = {}
    for path in paths:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                passed = PASSED.search(line)
                if passed:
                    lines[f"{passed.group(1)}/{passed.group(2)}"] = round(float(passed.group(3)))
    return [f"{name} {lines[name]}" for name in sorted(lines)]


def self_test():
    sources = {
        "A.swift": """
final class AlphaUITests: XCTestCase {
    override func setUpWithError() throws {}
    @MainActor
    func testOne() throws {
    }
    @MainActor func testTwo() async throws {}
    func testHelper(with value: Int) {}
    private func helper() {}
}
""",
        "B.swift": """
class BetaUITests: BaseCase {
    func testThree() {}
}
extension XCUIApplication { func testing() {} }
""",
    }
    tests = parse_tests(sources)
    assert tests == [("AlphaUITests", "testOne"), ("AlphaUITests", "testTwo"), ("BetaUITests", "testThree")], tests

    seconds = {"AlphaUITests/testOne": 200, "AlphaUITests/testTwo": 50}
    parts, load = shards(tests, 2, seconds)
    assert parts == [[("AlphaUITests", "testOne")], [("AlphaUITests", "testTwo"), ("BetaUITests", "testThree")]], parts
    assert load == [200, 95], load
    # Every test is in exactly one shard, whatever the number of shards.
    for count in (1, 2, 3, 5):
        parts, _ = shards(tests, count, seconds)
        assert sorted(t for part in parts for t in part) == tests

    first = arguments(1, 2, "", tests, seconds)
    last = arguments(2, 2, "", tests, seconds)
    assert first == ["-only-testing:NextSetUITests/AlphaUITests/testOne"], first
    assert last == ["-skip-testing:NextSetUITests/AlphaUITests/testOne"], last
    assert arguments(1, 1, "", tests, seconds) == []
    assert arguments(1, 1, "BetaUITests AlphaUITests.testTwo", tests, seconds) == [
        "-only-testing:NextSetUITests/BetaUITests", "-only-testing:NextSetUITests/AlphaUITests/testTwo"]

    full = plan("main", "push", "", 2, tests)
    assert [job["label"] for job in full["include"]] == ["1 of 2", "2 of 2"], full
    assert plan("ui/foundation", "push", "", 2, tests) == full
    assert plan("feature/x", "workflow_dispatch", "", 2, tests) == full
    one = plan("ui/BetaUITests", "push", "", 2, tests)
    assert one == {"include": [{"label": "BetaUITests", "shard": 1, "of": 1, "only": "BetaUITests"}]}, one
    two = plan("ui/history+BetaUITests+AlphaUITests.testTwo", "push", "", 2, tests)
    assert two["include"][0]["only"] == "BetaUITests AlphaUITests.testTwo", two
    manual = plan("feature/x", "workflow_dispatch", "AlphaUITests, BetaUITests", 2, tests)
    assert manual["include"][0]["only"] == "AlphaUITests BetaUITests", manual
    # The input counts only for manual runs.
    assert plan("main", "push", "AlphaUITests", 2, tests) == full
    for bad in (("ui/GammaUITests", "push", ""), ("ui/x+AlphaUITests.testNine", "push", ""),
                ("main", "workflow_dispatch", "history")):
        try:
            plan(bad[0], bad[1], bad[2], 2, tests)
        except UsageError:
            continue
        raise AssertionError(f"{bad} should be refused")
    # More shards than tests: no empty job.
    assert len(plan("main", "push", "", 9, tests)["include"]) == 3

    log = ["x\ty\t2026-01-01T00:00:00Z Test Case '-[NextSetUITests.AlphaUITests testOne]' passed (30.752 seconds).",
           "Test Case '-[NextSetUITests.BetaUITests testThree]' failed (3.1 seconds)."]
    import tempfile
    with tempfile.NamedTemporaryFile("w", suffix=".log", delete=False) as f:
        f.write("\n".join(log))
    try:
        assert timings([f.name]) == ["AlphaUITests/testOne 31"]
    finally:
        os.unlink(f.name)

    # The real sources: every class is found and the shards cover every test once.
    real = parse_tests(read_sources())
    if real:
        parts, _ = shards(real, 4, read_seconds())
        assert sorted(t for part in parts for t in part) == real
        only = [a for i in (1, 2, 3) for a in arguments(i, 4, "", real, read_seconds())]
        skipped = arguments(4, 4, "", real, read_seconds())
        assert sorted(a.replace("-only-testing:", "") for a in only) == sorted(a.replace("-skip-testing:", "") for a in skipped)
    print(f"ci-ui-tests: self-test passed ({len(real)} UI tests in the sources)")


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--self-test":
        self_test()
        return 0
    parser = argparse.ArgumentParser(description="Which UI tests a CI job runs. See the top of the file.")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("list")
    plan_parser = commands.add_parser("plan")
    plan_parser.add_argument("--shards", type=int, required=True)
    plan_parser.add_argument("--ref-name", required=True)
    plan_parser.add_argument("--event", default="push")
    plan_parser.add_argument("--input", default="")
    plan_parser.add_argument("--github-output")
    args_parser = commands.add_parser("args")
    args_parser.add_argument("--shard", type=int, required=True)
    args_parser.add_argument("--of", type=int, required=True)
    args_parser.add_argument("--only", default="")
    timings_parser = commands.add_parser("timings")
    timings_parser.add_argument("logs", nargs="+")
    options = parser.parse_args()

    if options.command == "timings":
        print("\n".join(timings(options.logs)))
        return 0

    tests = parse_tests(read_sources())
    if not tests:
        raise UsageError(f"no UI tests found in {TEST_DIR}")
    seconds = read_seconds()

    if options.command == "list":
        print("\n".join(f"{c}/{m}" for c, m in tests))
    elif options.command == "plan":
        matrix = plan(options.ref_name, options.event, options.input, options.shards, tests)
        jobs = matrix["include"]
        if jobs[0]["only"]:
            print(f"ci-ui-tests: only {jobs[0]['only']}")
        else:
            parts, load = shards(tests, len(jobs), seconds)
            for index, part in enumerate(parts):
                print(f"ci-ui-tests: shard {index + 1} of {len(jobs)}: {len(part)} test(s), about {round(load[index])} s")
                for c, m in part:
                    print(f"    {c}/{m}")
        text = json.dumps(matrix, separators=(",", ":"))
        print(f"matrix={text}")
        if options.github_output:
            with open(options.github_output, "a", encoding="utf-8") as f:
                f.write(f"matrix={text}\n")
    elif options.command == "args":
        print("\n".join(arguments(options.shard, options.of, options.only, tests, seconds)))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except UsageError as problem:
        print(f"ci-ui-tests: error: {problem}", file=sys.stderr)
        sys.exit(2)
