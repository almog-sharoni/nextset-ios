# Contributing: the engineer cheat sheet

Everything you need between "I got a task" and "it is green on CI". Read `docs/SPEC.md`,
`docs/ARCHITECTURE.md`, `docs/DESIGN.md` and `docs/DECISIONS.md` before the first line of code: they are binding.
`docs/CI.md` explains the CI jobs and scripts in more detail.

The examples use the engineer name `alex` and the branch `feature/today`. Use your own.

## 0. The facts that shape the work

- The build machines are Linux containers **without Xcode**. `Packages/LiftCore` compiles and runs there (Docker
  image `swift:6.2`). The app, the widgets, `Packages/LiftData` and both test folders compile **only in CI**
  (GitHub Actions, `macos-26`, Xcode 26, simulator "iPhone 17").
- A CI cycle takes 6 to 15 minutes (most of it is the simulator booting on the runner). Batch your changes, read
  **all** errors of a run and fix them all before you push again.
- Because you cannot compile locally, read the real declaration of every API you call (the LiftCore and LiftData
  sources) instead of guessing a signature.
- No third-party dependencies. Never invent data: an unknown number is `nil` and is shown as "–".
- Several engineers work at the same time in separate git worktrees that share one `.git`. Touch only the files
  you own. Never rewrite another branch, never remove a worktree that is not yours, never `git stash`
  (the stash is shared), never force-push `main`.

## 1. Create your worktree and branch

```
cd /home/user/nextset-ios
git fetch origin
git worktree add -b feature/today /home/user/wt/alex origin/main
cd /home/user/wt/alex
```

Branch names: anything for normal work (CI builds the app and runs the unit tests); `ui/<anything>` when you
also want the UI tests and screenshots (section 6).

When you are done and merged: `git worktree remove /home/user/wt/alex` and `git branch -d feature/today`
(yours only).

## 2. Test LiftCore on Linux

```
docker run --rm -v /home/user/wt/alex:/w -v /home/user/.cache/swiftbuild/alex:/b \
    -w /w/Packages/LiftCore swift:6.2 swift test --scratch-path /b
```

- Give the absolute path of **your** worktree and **your own** build folder (`…/swiftbuild/<your name>`); two
  builds in one folder break each other.
- One suite or test: add `--filter ProgressionTests` (a regular expression over `Suite/test` names).
- If `docker info` fails, start the daemon: `(nohup dockerd > /tmp/dockerd.log 2>&1 &) ; sleep 8`.
- The last line of a green run reads like `Test run with 1386 tests in 120 suites passed`.

LiftCore tests use Swift Testing (`import Testing`, `@Test`, `#expect`). Pass `now` and `calendar` in; never
read the clock or `Calendar.current` inside logic.

## 3. Syntax check of what only CI compiles

```
scripts/parse-check.sh                      # everything: App/, Tests/, Packages/LiftData, Config/
scripts/parse-check.sh App/NextSet/Features/Today
```

Run it **before every push**. It runs `swiftc -parse` in Docker and checks that the String Catalogs
(`*.xcstrings`), the asset catalog JSON and the property lists are well formed. It finds syntax errors only: a
clean result does not mean the code compiles.

## 4. Commit

- Small commits, clear messages, imperative or descriptive first line.
- End **every** commit message with the two trailer lines your task gave you, exactly as given, after a blank
  line. They look like this (the session link differs per task):

  ```
  Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_…
  ```

- Never commit build output (`.build/`, `build/`, `DerivedData/`, `*.xcodeproj`, `ci-artifacts/`) or
  `Config/Local.xcconfig`. `.gitignore` covers them.
- Commit early and often: you can be interrupted at any time.

## 5. Push, wait for CI, read the errors

```
scripts/parse-check.sh
git push -u origin feature/today            # HTTP 429 from the git proxy: sleep 10 and try again, up to 6 times
scripts/ci-wait.sh feature/today            # waits for the run of the commit you pushed
```

The git proxy allows at most two network operations at a time, for all engineers together. A 429 is not an
error of yours: wait and retry.

`scripts/ci-wait.sh` prints the run's URL, the state of each job with its duration and, when a job fails, the
de-duplicated `error:` lines of the failed steps as soon as that job ends. Exit status: 0 green, 1 failed or
cancelled, 2 no run found / timeout, 3 still running (`--no-wait`). Do not edit `scripts/ci-wait.sh` while a
copy of it is running.

By hand:

```
gh run list -R almog-sharoni/nextset-ios -b feature/today -L 3
gh run view <run id> -R almog-sharoni/nextset-ios --log-failed | grep -E "error:"
gh run view <run id> -R almog-sharoni/nextset-ios --log-failed        # all output of the failed steps
gh run view <run id> -R almog-sharoni/nextset-ios --log | grep -E "Test run with|Executed"   # test counts
```

Compiler errors carry `file:line:column`; a failed Swift Testing expectation and a failed XCUITest assertion
show up under `error:` too. A newer push to the same branch cancels the older run.

The three jobs:

| Job | Runs | Covers |
|---|---|---|
| `core-linux` | every push | `swift test` in `Packages/LiftCore` |
| `ios` | every push | builds app + widgets, runs `Tests/NextSetTests` (which hold the LiftData tests) on the simulator |
| `ui-tests` | `main`, manual runs, branches `ui/<anything>` | `Tests/NextSetUITests`, exports the screenshots |

## 6. UI tests and screenshots

UI tests run only on `main` and on branches named `ui/<anything>`. To get them for your branch, push it under
such a name as well:

```
git push origin HEAD:ui/alex-today
scripts/ci-wait.sh ui/alex-today --sha "$(git rev-parse HEAD)"
scripts/ci-screenshots.sh ui/alex-today     # or: scripts/ci-screenshots.sh --run <run id>
ls ci-artifacts/screenshots/                # <name>.png (or .jpg), <name>.txt
```

Then **look at the pictures** (open `ci-artifacts/screenshots/today-he.png` with your image viewer or Read
tool). A screenshot you did not look at proves nothing. Check Hebrew (right to left), English, dark mode and
large text where your screen supports them.

`scripts/ci-screenshots.sh` rebuilds the files from the job log, where CI prints every attachment; that works
from any sandbox. The same files are in the run's `screenshots` artifact: `gh run download <run id> -R
almog-sharoni/nextset-ios -n screenshots -D <empty folder>` or `scripts/ci-screenshots.sh <branch> --artifact`
work where the network reaches GitHub's artifact storage, which the sandboxes of this project usually cannot.
Reuse one `ui/…` branch per engineer instead of creating a new one for each try (push to it again; a
fast-forward needs no force). Deleting a remote branch (`git push origin --delete ui/alex-today`) has been
refused by the git proxy of the sandboxes so far: do not try to get around that, list the branch in your report
so the repository owner can delete it.

Writing a UI test (`Tests/NextSetUITests`, XCTest; a separate process that cannot import app modules):

```swift
@MainActor
func testTodayInHebrew() throws {
    let app = launchApp(language: .hebrew)                    // -uiTesting -AppleLanguages (he) -AppleLocale he_IL
    XCTAssertTrue(app.openTab(.today))                        // tabs are found by position, never by title
    XCTAssertTrue(app.buttons["today.startWorkout"].waitForExistence(timeout: 10))
    attachScreenshot(named: "today-he")                       // unique, file-name-safe name
}
```

- Helpers (`Tests/NextSetUITests/Support`): `launchApp(language:extraArguments:)`, `app.tabButton(_:)`,
  `app.openTab(_:timeout:)`, `attachScreenshot(named:)`, `attachHierarchy(of:named:)` (the accessibility tree
  as text: call it before an assertion that may fail).
- Find elements by an accessibility identifier that does not depend on the language (`area.element`, for
  example `today.startWorkout`). Every root screen keeps `screen.<tab>` on one element; the tabs stay in
  `AppTab.allCases` order.
- The first launch on a runner can take 20 to 50 seconds: wait for the first element with a 60 second timeout.

## 7. How UI tests get their data

- `launchApp` always passes `-uiTesting`. In the app, `LaunchEnvironment.isUITesting` is true then, and
  `LaunchEnvironment.usesEphemeralData` is true for UI tests **and** for the unit-test host (the unit tests run
  inside the app, so the app launches before them).
- Rule for all app code: anything done at launch checks `LaunchEnvironment.usesEphemeralData` first and then
  stays away from the real store, permission prompts and notifications.
- The store under `-uiTesting` (contract in `docs/ARCHITECTURE.md` section 7): an in-memory container from
  `ModelContainerFactory.make(inMemory: true)`, or a temporary store from `make(storeURL:)` when the test must
  survive a relaunch (force-quit and resume); seeded with `SeedStore(context:).install(examplePlan: true)`
  (the 36 library exercises and the four-day example plan, nothing else); onboarding counts as done; settings
  live in their own `UserDefaults` suite.
- **No history is seeded and none may be invented.** A test that needs a logged workout logs it through the UI,
  like the user would.
- A test that needs another start state (for example the onboarding itself, or an empty plan) passes its own
  launch argument: `launchApp(language: .english, extraArguments: ["-uiTestOnboarding"])`. Read the argument in
  `LaunchEnvironment` only, give it a unit test in `Tests/NextSetTests/AppShellTests.swift`, and add it to the
  table below.

| Launch argument | Effect | State |
|---|---|---|
| `-uiTesting` | UI-testing mode: ephemeral data as described above | flag built; the app shell opens no store yet, so nothing is seeded yet. The engineer who adds the store builds the seeding. |
| `-AppleLanguages (xx)`, `-AppleLocale xx_XX` | language and locale (system arguments) | built (`UITestLanguage.english`, `.hebrew`) |

## 8. Unit tests that need Apple frameworks

`Tests/NextSetTests` (Swift Testing) is loaded into the app on the simulator. `import LiftCore`,
`import LiftData` and `@testable import NextSet` all work. For SwiftData tests use the helpers in
`LiftDataFixtures.swift`: `TestStore()` (a fresh in-memory container; `store.context`, `store.records`,
`store.saved` = a new context that sees only what was saved) and the fixed records of `Sample`. Mark the suite
`@MainActor`. Fixed UUIDs and dates only: no `Date()`, no `UUID()` in expectations.

## 9. Strings, Hebrew, accessibility

- Every user-facing string goes through the String Catalog with the English text as the key and needs a Hebrew
  translation in `App/NextSet/Resources/Localizable.xcstrings` (widgets: `App/NextSetWidgets/Localizable.xcstrings`).
  An invalid catalog fails the build for everyone; `scripts/parse-check.sh` checks the shape.
- Exercise names are data and stay as entered. Numbers with units render left to right.
- Leading/trailing, never left/right. Controls at least 44 × 44 pt, a VoiceOver label on each, Dynamic Type up
  to AX5, state never by colour alone (DESIGN sections 5 and 6).

## 10. Decisions

When the spec is silent or ambiguous, choose the simpler behaviour and write it down **in your own file**
`docs/decisions/<your name>.md`:

```
### Short title that states the choice
**Question:** What was open.
**Choice:** What you chose, precisely.
**Why:** One or two sentences.
```

Do not edit `docs/DECISIONS.md`: an integrator moves your entries there with the next `D-nnn` numbers and
deletes your file. Refer to existing decisions by number (`D-173`). If you must deviate from
`docs/ARCHITECTURE.md`, change it in the same commit and write a decision.

## 11. Progress log and report

- Keep `/home/user/reports/progress/<your name>.md` up to date at every milestone: **done / in progress /
  next**, with commit hashes and CI run URLs. If that file exists when you start, someone with your name was
  interrupted: read it, look at the working tree and `git log`, and continue from there.
- Your final report (`/home/user/reports/<your name>.md`) is factual: what exists, the precise public API, test
  counts, the CI run URL and its status, what is undone or uncertain. Never write that something works unless
  you ran it or CI ran it.

## 12. Before you say "done"

1. `scripts/parse-check.sh` is clean and the LiftCore tests pass on Linux (if you touched LiftCore).
2. The last CI run of your branch is green, and you read its test counts.
3. For UI work: a `ui/…` run is green and you looked at the screenshots in both languages.
4. New strings have Hebrew translations; new decisions are in your decision file; your progress log is current.
5. `git status` is clean and everything is pushed.
