# Building and testing without a Mac

The app, the widget extension and `Packages/LiftData` compile only on macOS. Engineers on Linux push a branch and
read the result of GitHub Actions. This page lists the commands.

## The loop

```
scripts/parse-check.sh                 # 1 s: syntax of App/, Tests/, Packages/LiftData + JSON/plist files
git push -u origin <branch>            # HTTP 429 from the git proxy: wait 10 s and try again
scripts/ci-wait.sh <branch>            # waits for the run of the commit you pushed; prints jobs, URL, errors
```

`scripts/ci-wait.sh` exits 0 when the run is green and 1 when it failed; on failure it prints the de-duplicated
`error:` lines of the failed steps (compiler errors with `file:line:column`, failed tests, linker errors).
`scripts/ci-wait.sh --help` lists the options (`--sha`, `--timeout`, `--no-wait`).

By hand:

```
gh run list -R almog-sharoni/nextset-ios -b <branch> -L 3
gh run view <run id> -R almog-sharoni/nextset-ios --log-failed | grep -E "error:"
gh run download <run id> -R almog-sharoni/nextset-ios -D ci-artifacts      # logs, result bundles, screenshots
```

LiftCore needs no CI round trip. Use your own build folder so that parallel builds never collide:

```
docker run --rm -v "$PWD":/w -v "$HOME/.cache/swiftbuild/<you>":/b -w /w/Packages/LiftCore swift:6.2 \
    swift test --scratch-path /b
```

## Jobs (`.github/workflows/ci.yml`)

Runs on every push to any branch and on manual dispatch. A newer push to the same branch cancels the older run.

| Job | Runner | What it does | When |
|---|---|---|---|
| `core-linux` | ubuntu, `swift:6.2` | `swift test` in `Packages/LiftCore` | always |
| `ios` | `macos-26` | `xcodegen generate`, settings check, `build-for-testing` and `test-without-building` of scheme **NextSet** (app + widgets + `Tests/NextSetTests`) on the iPhone 17 simulator | always |
| `ui-tests` | `macos-26` | the same for scheme **NextSetUITests** (`Tests/NextSetUITests`), then exports the screenshots | `main`, manual runs, branches named `ui/…` or `infra` |

Artifacts: `ios-logs` and `ui-logs` (full xcodebuild output, always), `screenshots` (always, from `ui-tests`),
`ios-xcresult` / `ui-xcresult` / `core-linux-logs` (only when the job failed).

## Screenshots

A UI test saves a screenshot with `attachScreenshot(named: "today-he")`
(`Tests/NextSetUITests/Support/XCTestCase+NextSet.swift`). CI exports every attachment under its name:

```
git push origin HEAD:ui/<anything>     # or run the workflow by hand: gh workflow run ci.yml --ref <branch>
scripts/ci-wait.sh ui/<anything>
gh run download <run id> -R almog-sharoni/nextset-ios -n screenshots -D ci-artifacts/screenshots
```

Then open `ci-artifacts/screenshots/today-he.png`. Text attachments (`attachHierarchy(of:named:)`, the accessibility
tree) arrive as `.txt` files in the same folder.

## Rules that keep CI green

- Adding, moving or deleting a file never needs an edit of `project.yml`: the folders `App/NextSet`, `App/Shared`
  (compiled into the app **and** the widget extension), `App/NextSetWidgets`, `Tests/NextSetTests` and
  `Tests/NextSetUITests` are globbed.
- `Tests/NextSetTests` runs **inside the app** (the app is the test host). The app therefore starts before the
  tests do: anything it does at launch must check `LaunchEnvironment.usesEphemeralData` and stay away from the real
  store, permissions and notifications. UI tests launch the app with `-uiTesting`; use `launchApp(language:)`.
- The unit-test bundle does not link LiftCore and LiftData a second time; it uses the copy inside the app.
  `import LiftCore` / `import LiftData` / `@testable import NextSet` all work in `Tests/NextSetTests`.
  `Tests/NextSetUITests` is a separate process and cannot import any of them.
- Swift 6 language mode with complete concurrency checking: a data-race diagnostic is an error.
- New user-facing strings need a Hebrew translation in `App/NextSet/Resources/Localizable.xcstrings`
  (widget strings: `App/NextSetWidgets/Localizable.xcstrings`). `scripts/parse-check.sh` checks that the catalogs
  are valid; an invalid catalog fails the build for everyone.
