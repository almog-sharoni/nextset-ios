# Building and testing without a Mac

The app, the widget extension and `Packages/LiftData` compile only on macOS. Engineers on Linux push a branch and
read the result of GitHub Actions. This page explains the jobs, the scripts and the UI-test helpers; the
step-by-step cheat sheet (worktree, commit rules, decisions, progress logs) is `docs/CONTRIBUTING.md`.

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
gh run view <run id> -R almog-sharoni/nextset-ios --log-failed          # everything the failed step printed
gh run view <run id> -R almog-sharoni/nextset-ios --log                 # all jobs, also of a green run
```

Everything needed to understand a failure is in the job log: test steps print their whole output, a failed build
step prints the last 120 lines of its output, and every failed step ends with the error summary.
The uploaded artifacts hold the same and more (full build logs, `.xcresult` bundles), but
`gh run download` needs GitHub's artifact storage host (`*.blob.core.windows.net`), which the agent sandboxes
of this project cannot reach. Do not depend on artifacts.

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
| `l10n` | ubuntu | `scripts/l10n-audit.py` (and the self-tests of the two l10n scripts): every localizable literal is in the String Catalog with a Hebrew translation | always |
| `ios` | `macos-26` | `xcodegen generate`, settings check, `build-for-testing` and `test-without-building` of scheme **NextSet** (app + widgets + `Tests/NextSetTests`) on the iPhone 17 simulator, then `scripts/ci-l10n-export.sh` (Xcode's localization export; fails on a string without Hebrew) | always |
| `ui-tests` | `macos-26` | the same for scheme **NextSetUITests** (`Tests/NextSetUITests`), then exports the screenshots | `main`, manual runs, branches named `ui/…` |

Artifacts: `ios-logs` and `ui-logs` (full xcodebuild output, always), `screenshots` (always, from `ui-tests`),
`ios-xcresult` / `ui-xcresult` / `core-linux-logs` (only when the job failed).

Most of the duration of a macOS job is the cold boot of the simulator (several minutes on a runner), not the
build or the tests.

## Screenshots

A UI test saves a screenshot with `attachScreenshot(named: "today-he")`
(`Tests/NextSetUITests/Support/XCTestCase+NextSet.swift`). CI exports every attachment under its name and prints
it into the job log; `scripts/ci-screenshots.sh` turns the log back into files:

```
git push origin HEAD:ui/<anything>
scripts/ci-wait.sh ui/<anything>
scripts/ci-screenshots.sh ui/<anything>          # writes ci-artifacts/screenshots/<name>.png
```

Then look at `ci-artifacts/screenshots/today-he.png`. Text attachments (`attachHierarchy(of:named:)`, the
accessibility tree) arrive as `.txt` files in the same folder. Images larger than 400 kB arrive as JPEG files
reduced to 1600 points; at most 8 MB of attachments are printed per run. With access to the artifact storage,
`scripts/ci-screenshots.sh <branch> --artifact` downloads the original files instead.

Attachment names must be unique within a run and safe as file names.

`ci.yml` is on `main`, so `gh workflow run ci.yml -R almog-sharoni/nextset-ios --ref <branch>` should also run
all four jobs for a branch without renaming it (GitHub offers manual runs only for workflows of the default
branch). This path has not been tried yet; pushing to `ui/<anything>` is the proven one.

## Writing UI tests

Helpers in `Tests/NextSetUITests/Support`:

| Helper | Use |
|---|---|
| `launchApp(UITestLaunch(language:appearance:textSize:data:keepsData:showsGallery:extraArguments:))` | Starts the app with `-uiTesting` and the arguments of the wanted language, appearance, text size and data (`.examplePlan`, `.onboarding`, `.openWorkout`, `.history`, `.storeFailure`). The launch arguments are listed in `docs/CONTRIBUTING.md` section 13.6. |
| `launchApp(language: .english / .hebrew, extraArguments:)` | Short form: `-uiTesting -AppleLanguages (xx) -AppleLocale xx_XX`. |
| `require(_:in:_:timeout:)` | Waits for an element; on failure records the accessibility tree and fails the test. |
| `app.element(_:)`, `app.scrollUp(to:)`, `app.flipSwitch(_:)` | Find by identifier whatever the element type; scroll until hittable; toggle a switch. |
| `app.probe()`, `app.waitForProbe(_:_:)` | What the store and the settings hold (`plans`, `workouts`, `openWorkouts`, `measurements`, `unit`, …), from the invisible element `uitest.probe`. |
| `attachReducedScreenshot(named:)` | A smaller JPEG screenshot (about 0.05 MB instead of 0.3 to 1 MB) for tests that take many; the log budget is 8 MB per run. |
| `app.tabButton(.today)`, `app.openTab(.history)` | Finds a tab by position / taps it and waits for `screen.history`. Never look a tab up by title or identifier. |
| `attachScreenshot(named:)` | Screenshot for `scripts/ci-screenshots.sh`. |
| `attachHierarchy(of:named:)` | Accessibility tree as text, printed to the log and saved as `<name>.txt`. Call it before a failing assertion. |

Give every element a test needs an accessibility identifier that does not depend on the language. Identifiers on
ordinary views are reliable; an identifier on a SwiftUI `Tab` is not (see `docs/DECISIONS.md`, D-173).
The first launch of the app in a run can take 20 to 50 seconds on a runner: wait for the first element with a
timeout of 60 seconds, as `TabsUITests` does.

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
  (widget strings: `App/NextSetWidgets/Localizable.xcstrings`): add them with `scripts/l10n-add.py`, check with
  `python3 scripts/l10n-audit.py`. A string without Hebrew fails the `l10n` job and the export step of the
  `ios` job. `scripts/parse-check.sh` checks that the catalogs are valid; an invalid catalog fails the build
  for everyone.
