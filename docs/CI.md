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
| `motion-linux` | ubuntu, `swift:6.2` | `swift test` in `Packages/MotionKit` (figures and muscle map) | always |
| `l10n` | ubuntu | `scripts/l10n-audit.py`: every localizable literal is in the String Catalog with a Hebrew translation. Also the self-tests of the Python scripts (`l10n-audit.py`, `l10n-xliff-check.py`, `l10n-merge.py`, `ci-ui-tests.py`) | always |
| `ios` | `macos-26` | `xcodegen generate`, settings check, `build-for-testing` and `test-without-building` of scheme **NextSet** (app + widgets + `Tests/NextSetTests`) on the iPhone 17 simulator, then `scripts/ci-l10n-export.sh` (Xcode's localization export; fails on a string without Hebrew) | always |
| `ui-plan` | ubuntu | `scripts/ci-ui-tests.py plan`: decides which UI tests the run executes and in how many jobs (a few seconds) | `main`, manual runs, branches named `ui/…` |
| `ui-tests` | `macos-26`, one job per shard | `build-for-testing` and `test-without-building` of scheme **NextSetUITests** (`Tests/NextSetUITests`) for its part of the tests, then exports the screenshots. Job names: "UI tests and screenshots (1 of 4)" … or "UI tests and screenshots (HistoryUITests)" | after `ui-plan` |
| `screenshots` | ubuntu | merges the screenshot artifacts of all `ui-tests` jobs into one artifact named `screenshots` | after `ui-tests` |

Artifacts: `ios-logs` and `ui-logs-<n>` (full xcodebuild output, always), `screenshots` (always; the merge of the
`screenshots-<n>` of the single jobs, which are deleted after the merge), `ios-xcresult` / `ui-xcresult-<n>` /
`core-linux-logs` (only when the job failed).

A large part of the duration of a macOS job is the cold boot of the simulator (four to seven minutes on a
runner), which xcodebuild starts when testing begins. Booting it in the background during the build does not
help: the boot uses the same three CPU cores, and the build and every `xcodebuild` call become that much slower
(docs/DECISIONS.md D-177, measured a second time in D-296). Every UI-test shard pays this boot
once, so four shards do not take a quarter of the time of one job. Measured on `main`: one job with 20 tests
took 28 minutes (run 52666319003); four shards with 25 tests took 13 to 15 minutes each, side by side, and the
whole run 15.5 minutes (runs 52686161809 and 52688709081: about 1.5 minutes to build, 5 to 6 minutes until the
first test starts, 7 to 9 minutes of tests).

Before the build, both macOS jobs run `scripts/ci-wait-simulator.sh`: on a fresh machine the simulator service
sometimes lists no devices for the first minute or two, and an `xcodebuild` call that comes then fails at once
with "Unable to find a device matching the provided destination specifier" (one of four shards in run
52686161809). The script asks for the list every 5 seconds, for at most 4 minutes, and boots nothing.

GitHub runs at most five macOS jobs at once for the whole repository. A push to `main` uses five (`ios` and
four UI-test shards); a push to an ordinary branch one; a push to `ui/<Class>` two. That is why a feature
branch runs only its own UI-test class (section "UI tests: the whole suite or only your class").

## UI tests: the whole suite or only your class

`scripts/ci-ui-tests.py` reads the test classes and methods from `Tests/NextSetUITests/*.swift` (no Xcode
needed) and decides from the branch name what a run executes:

| Pushed to | Runs |
|---|---|
| `main`, or `ui/<label>` where no part is a test class (`ui/alex-history`) | every UI test, in `UI_SHARDS` (6) parallel jobs |
| `ui/<Class>` (`ui/HistoryUITests`) | that class, in one job |
| `ui/<Class>+<Class>`, `ui/<label>+<Class>`, `ui/<Class>.<testMethod>` | those classes / that test, in one job; a part that is no class name is a label |
| `ui/<Something>UITests` that does not exist | nothing: `ui-plan` fails in seconds and lists the classes |
| manual run (`gh workflow run ci.yml --ref <branch>`) | every UI test in 4 jobs; with `-f ui_tests="HistoryUITests BodyUITests"` only those classes |

```
git push origin HEAD:ui/HistoryUITests                     # only your class
scripts/ci-wait.sh ui/HistoryUITests --sha "$(git rev-parse HEAD)"
scripts/ci-screenshots.sh ui/HistoryUITests

python3 scripts/ci-ui-tests.py list                                         # every test the script sees
python3 scripts/ci-ui-tests.py plan --shards 4 --ref-name ui/HistoryUITests  # what that push would run
python3 scripts/ci-ui-tests.py plan --shards 4 --ref-name main               # the shards of the whole suite
```

Nothing is committed to choose the tests, so there is nothing to merge or to forget on `main`.

**Shards.** The tests are split test by test (not class by class), balanced with the durations in
`.ci/ui-test-seconds.txt`; a test without an entry counts as 45 s, so a new class needs no entry and no change
of `ci.yml`. Shards 1 to n-1 name their tests (`-only-testing:`); the last shard skips the tests of the others
(`-skip-testing:`), so a test the script cannot see still runs, in the last shard. Every test launches the app
itself, so the order and the split do not matter. The number of shards is `UI_SHARDS` at the top of `ci.yml`.
To refresh the durations after the suite changed a lot (one person, on `main`):

```
gh run view <run id> -R almog-sharoni/nextset-ios --job <job id> --log > shard1.log     # once per UI-test job
python3 scripts/ci-ui-tests.py timings shard*.log                                       # paste into .ci/ui-test-seconds.txt
```

## Screenshots

A UI test saves a screenshot with `attachScreenshot(named: "today-he")`
(`Tests/NextSetUITests/Support/XCTestCase+NextSet.swift`). CI exports every attachment under its name and prints
it into the job log; `scripts/ci-screenshots.sh` turns the logs of **all** UI-test jobs of a run back into
files in one folder:

```
git push origin HEAD:ui/<Class>
scripts/ci-wait.sh ui/<Class>
scripts/ci-screenshots.sh ui/<Class>             # writes ci-artifacts/screenshots/<name>.png
scripts/ci-screenshots.sh main                   # the screenshots of all six shards of the newest run of main
```

Then look at `ci-artifacts/screenshots/today-he.png`. Text attachments (`attachHierarchy(of:named:)`, the
accessibility tree) arrive as `.txt` files in the same folder. Images larger than 400 kB arrive as JPEG files
reduced to 1600 points; at most 8 MB of attachments are printed per job (a screenshot that did not fit is named
in the log and is only in the artifact). With access to the artifact storage,
`scripts/ci-screenshots.sh <branch> --artifact` downloads the original files instead: the merged artifact
`screenshots`, or the `screenshots-<n>` of the single jobs while the run is still in progress.
While a run is in progress the script reads the jobs that have finished and says which ones it left out.

Attachment names must be unique within a run (across all test classes) and safe as file names: start them with
the name of your feature (`history-he-dark-edit`).

## Writing UI tests

Helpers in `Tests/NextSetUITests/Support`:

| Helper | Use |
|---|---|
| `launchApp(UITestLaunch(language:appearance:textSize:data:keepsData:showsGallery:now:extraArguments:))` | Starts the app with `-uiTesting` and the arguments of the wanted language, appearance, text size and data (`.examplePlan`, `.onboarding`, `.openWorkout`, `.history`, `.storeFailure`). `now: "2026-03-15T09:30:00Z"` freezes the app's clock (`-uiTestingNow`). The launch arguments are listed in `docs/CONTRIBUTING.md` section 13.6. |
| `launchApp(language: .english / .hebrew, extraArguments:)` | Short form: `-uiTesting -AppleLanguages (xx) -AppleLocale xx_XX`. |
| `require(_:in:_:timeout:)` | Waits for an element; on failure records the accessibility tree and fails the test. |
| `app.element(_:)`, `app.scrollUp(to:)`, `app.flipSwitch(_:)` | Find by identifier whatever the element type; scroll until hittable; toggle a switch. |
| `app.probe()`, `app.waitForProbe(_:_:)` | What the store and the settings hold (`plans`, `workouts`, `openWorkouts`, `measurements`, `unit`, …), from the invisible element `uitest.probe`. |
| `attachReducedScreenshot(named:)` | A smaller JPEG screenshot (about 0.05 MB instead of 0.3 to 1 MB) for tests that take many; the log budget is 8 MB per job. |
| `app.tabButton(.today)`, `app.openTab(.history)` | Finds a tab by position / taps it and waits for `screen.history`. Never look a tab up by title or identifier. |
| `attachScreenshot(named:)` | Screenshot for `scripts/ci-screenshots.sh`. |
| `attachHierarchy(of:named:)` | Accessibility tree as text, printed to the log and saved as `<name>.txt`. Call it before a failing assertion. |

Give every element a test needs an accessibility identifier that does not depend on the language. Identifiers on
ordinary views are reliable; an identifier on a SwiftUI `Tab` is not (see `docs/DECISIONS.md`, D-173).
The first launch of the app in a run can take 20 to 50 seconds on a runner: wait for the first element with a
timeout of 60 seconds, as `TabsUITests` does.

A job ends after 75 minutes, whatever it is doing. That is enough for about 45 tests of the large classes on a slow
machine; a run of several classes that asks for more is cut off and counts as cancelled (runs 53279483484, 53281014915).

Before the UI tests, `scripts/ci-warm-simulator.sh` boots the simulator and starts the app twice: the first launch on
a fresh machine once took longer than the 60 seconds XCUITest waits, and the first test of the job failed on both
attempts (runs 53261439230 and 53264762078, "Timed out while launching application via Xcode").

**A failed UI test runs once more.** On a fresh simulator the app stops answering the test runner for 30 to
90 seconds once, two to four minutes after its first launch (seen in three of four runs; the log shows
`Checking existence of … (retry 1)` or `Timed out while evaluating UI query`). The test that is running then
may fail without any fault of its own, so the UI-test step runs with `-retry-tests-on-failure -test-iterations
2`: a failed test is repeated once and the job fails only when it fails twice. In the log both attempts appear
(`Test Case … failed`, then `… passed`); a screenshot name used in both attempts is exported as `name.png` and
`name-2.png`. A test that needs its second attempt regularly has a real problem: look at the first attempt's
error (`scripts/ci-wait.sh` prints it only when the job failed; `gh run view <id> --job <job id> --log | grep
"error:"` shows it for a green job). First use: run 52688709081 on `main`, where `MoreUITests` lost 47 seconds
inside one tap in the first test of a shard, failed, and passed on its second attempt.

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
- Merges of the String Catalog go through `scripts/l10n-merge.py` (a git merge driver, named in
  `.gitattributes`; `docs/CONTRIBUTING.md` 13.4 has the two `git config` lines a fresh clone needs).
- "Now" in app code is `services.now()`, never `Date()`: UI tests freeze it with `UITestLaunch(now:)`.
