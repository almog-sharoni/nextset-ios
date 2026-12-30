# Contributing: the engineer cheat sheet

Everything you need between "I got a task" and "it is green on CI". Read `docs/SPEC.md`,
`docs/ARCHITECTURE.md`, `docs/DESIGN.md` and `docs/DECISIONS.md` before the first line of code: they are binding.
`docs/CI.md` explains the CI jobs and scripts in more detail.

The examples use the engineer name `alex` and the branch `feature/today`. Use your own.

**Building a screen?** Section 13, "How to build a feature", is the short version: which file to replace, how
to get the stores, the design-system components, strings, UI tests and screenshots, launch arguments.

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

The four jobs:

| Job | Runs | Covers |
|---|---|---|
| `core-linux` | every push | `swift test` in `Packages/LiftCore` |
| `l10n` | every push | `scripts/l10n-audit.py`: every string of the sources is in the String Catalog with Hebrew |
| `ios` | every push | builds app + widgets, runs `Tests/NextSetTests` (which hold the LiftData, store and shell tests) on the simulator, then checks Xcode's localization export for missing Hebrew |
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

- Helpers (`Tests/NextSetUITests/Support`): `launchApp(_: UITestLaunch)` and
  `launchApp(language:extraArguments:)`, `require(_:in:_:timeout:)`, `app.element(_:)`, `app.tabButton(_:)`,
  `app.openTab(_:)`, `app.scrollUp(to:)`, `app.flipSwitch(_:)`, `app.probe()`, `app.waitForProbe(_:_:)`,
  `attachScreenshot(named:)`, `attachReducedScreenshot(named:)`, `attachHierarchy(of:named:)` (the
  accessibility tree as text). Section 13.5 has a complete example.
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
- The store under `-uiTesting` is a temporary store on disk with settings in their own `UserDefaults` suite,
  both wiped at every launch (unless `-uiTestingKeepData`), seeded with the 36 library exercises and the
  four-day example plan; the onboarding counts as done.
- History for tests and screenshots: `UITestLaunch(data: .history)` (`-uiTestingSeedHistory`) adds six weeks
  of finished workouts, cardio, body weights, a waist value and a goal. LiftCore itself produces them from the
  example plan (`TestFixtures`, D-248), and they can only reach a UI-test store. Nothing else may be seeded or
  invented; a test that needs a different past logs it through the UI, like the user would.
- A UI test reads what the store holds from the probe: `app.probe()["workouts"]` (section 13.5).
- All launch arguments: the table in section 13.6. A new one is read in `LaunchOptions` only, gets a unit test
  in `Tests/NextSetTests/ShellLaunchTests.swift` and a row in that table.

## 8. Unit tests that need Apple frameworks

`Tests/NextSetTests` (Swift Testing) is loaded into the app on the simulator. `import LiftCore`,
`import LiftData` and `@testable import NextSet` all work. For SwiftData tests use the helpers in
`LiftDataFixtures.swift`: `TestStore()` (a fresh in-memory container; `store.context`, `store.records`,
`store.saved` = a new context that sees only what was saved) and the fixed records of `Sample`. For tests on
the feature stores use `StoreWorld()` (`StoresSupport.swift`): one seeded test store with `workouts`, `plans`,
`exercises`, `body` and an `UndoService`. Mark the suite `@MainActor`. Fixed UUIDs and dates only: no `Date()`,
no `UUID()` in expectations.

## 9. Strings, Hebrew, accessibility

- Every user-facing string goes through the String Catalog with the English text as the key and needs a Hebrew
  translation in `App/NextSet/Resources/Localizable.xcstrings` (widgets: `App/NextSetWidgets/Localizable.xcstrings`).
  Add it with `scripts/l10n-add.py` and check with `python3 scripts/l10n-audit.py` (section 13.4). A string
  without Hebrew fails the `l10n` job and the `ios` job; an invalid catalog fails the build for everyone
  (`scripts/parse-check.sh` checks the shape).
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

1. `scripts/parse-check.sh` and `python3 scripts/l10n-audit.py` are clean and the LiftCore tests pass on Linux
   (if you touched LiftCore).
2. The last CI run of your branch is green, and you read its test counts.
3. For UI work: a `ui/…` run is green and you looked at the screenshots in both languages.
4. New strings have Hebrew translations; new decisions are in your decision file; your progress log is current.
5. `git status` is clean and everything is pushed.

## 13. How to build a feature

The foundation is on `main`: the stores, the app shell, the design system and the UI-test harness. A feature
replaces a placeholder screen and adds files next to it. Nothing here needs an edit of `project.yml`.

### 13.1 The file(s) you replace

All paths are under `App/NextSet/`. Keep the type name and the accessibility identifier; replace the body;
add as many files as you need in the same folder.

| Feature | File to replace | Keep | Where the shell shows it |
|---|---|---|---|
| Today | `Features/Today/TodayRootView.swift` | `TodayRootView`, identifier `screen.today` | root of the Today tab; consumes `DeepLink.startTodaysWorkout` |
| History | `Features/History/HistoryRootView.swift` | `HistoryRootView`, `screen.history` | root of the History tab |
| Progress | `Features/Progress/ProgressRootView.swift` | `ProgressRootView`, `screen.progress` | root of the Progress tab |
| Body | `Features/Body/BodyRootView.swift` | `BodyRootView`, `screen.body` | root of the Body tab; consumes `DeepLink.logBodyWeight` |
| Plan | `Features/Plan/PlanRootView.swift` | `PlanRootView`, `screen.more.plan` | pushed from More |
| Exercise library | `Features/Library/LibraryRootView.swift` | `LibraryRootView`, `screen.more.library` | pushed from More |
| Backup | `Features/Backup/BackupRootView.swift` | `BackupRootView`, `screen.more.backup` | pushed from More |
| Workout (logging) | `Features/Workout/WorkoutRootView.swift` and `Features/Workout/WorkoutMiniBar.swift` | `WorkoutRootView(workoutID:)` with `screen.workout` and a minimise control `workout.minimise`; `WorkoutMiniBar(workoutID:onRestore:)` with `workout.miniBar` | full-screen cover over the tabs; bar above the tab bar while minimised |

- The identifier (`AppTab.today.screenAccessibilityIdentifier`, `MoreDestination.plan.screenAccessibilityIdentifier`)
  sits on one element that is on screen whenever the screen is: the UI tests of the shell wait for it.
- Every root is already inside the tab's `NavigationStack`: set `.navigationTitle`, push with
  `NavigationLink(value:)` and register `.navigationDestination(for:)` on your root. Do not create a second
  `NavigationStack` (a sheet gets its own).
- A deep link that belongs to you waits in the router: `if router.consume(.startTodaysWorkout) { … }` in
  `.task` / `.onChange(of: router.pendingLink)`.
- The workout screen is presented by the shell. To start a workout, call the store
  (`try services.workouts.start(planDay: day.id)`); the shell brings it in front. `WorkoutRootView` calls
  `coordinator.minimise()` for the minimise control and `coordinator.close()` after finish or discard
  (`@Environment(ActiveWorkoutCoordinator.self)`).
- `Features/Placeholder/PlaceholderScreen.swift` is deleted by whoever replaces the last placeholder.
- Shared code, not yours to change from a feature branch: `App/NextSet/App/**`, `App/NextSet/DesignSystem/**`,
  `Features/Onboarding/**`, `Features/Settings/**`, `Features/More/**`, `Packages/**`,
  `Tests/NextSetUITests/Support/**`, `scripts/**`. If you need something there, write it in your report (or
  make the smallest possible change in a commit of its own and say so). The String Catalog is shared too:
  change it only through `scripts/l10n-add.py` (13.4).

### 13.2 How to get the stores

One object in the environment, `AppServices` (`App/NextSet/App/AppServices.swift`). This is the only way.

```swift
import LiftCore
import LiftData
import SwiftUI

struct HistoryRootView: View {
    @Environment(AppServices.self) private var services
    @State private var workouts: [WorkoutRecord] = []
    @State private var failure: StoreError?

    var body: some View {
        List(workouts) { workout in
            Text(verbatim: workout.name)                        // data, not a localized string
                .swipeActions {
                    Button(role: .destructive) { delete(workout) } label: { Text("Delete") }
                }
        }
        .navigationTitle(Text("History", comment: "Tab title"))
        .accessibilityIdentifier(AppTab.history.screenAccessibilityIdentifier)
        .task(id: services.changes.history) { load() }          // runs again whenever the history changed
    }

    private func load() {
        do { workouts = try services.workouts.history() } catch { failure = error }   // and show `failure`
    }

    private func delete(_ workout: WorkoutRecord) {
        // Passing the undo service is all a delete needs: the shell shows the toast and restores on Undo.
        do { try services.workouts.deleteWorkout(workout.id, undo: services.undo) } catch { failure = error }
    }
}

#Preview { NavigationStack { HistoryRootView() }.shellPreviewEnvironment() }
```

| You need | You write |
|---|---|
| workouts: open workout, history, start, finish, every set and exercise edit, previews, cardio | `services.workouts` (`WorkoutStore`, `WorkoutStore+Editing`) |
| plans, workout days, plan items | `services.plans` (`PlanStore`) |
| the exercise library | `services.exercises` (`ExerciseStore`) |
| body weight, waist, goal, trend | `services.body` (`BodyStore`) |
| backup, restore | `services.backup` (`BackupStore`) |
| "did it change?" | `services.changes.openWorkout`, `.history`, `.cardio`, `.plans`, `.exercises`, `.body` in `.task(id:)` |
| undo of a delete | `undo: services.undo` on the store's delete; nothing else |
| unit, first weekday, timer sound, haptics | `@Environment(SharedSettings.self) private var settings` (the same object as `services.settings`) |
| tabs, deep links | `@Environment(AppRouter.self) private var router` |
| the open workout on screen | `@Environment(ActiveWorkoutCoordinator.self) private var coordinator` |

Rules:

- Stores take and return LiftCore records (`WorkoutRecord`, `PlanRecord`, …) and save at once. Keep records in
  `@State`; load them in `.task(id: services.changes.<area>)`. No `@Query`, no `ModelContext`, no `@Model`
  class, no `RecordStore` in feature code (D-269).
- Every store method is `throws(StoreError)`. Catch it where you call and show it (alert or inline text with
  `Theme.negative` and `Theme.Symbol.negative`). No `try!`, no empty `catch`. There is no shared error view yet
  (D-277).
- Every delete passes `undo: services.undo`. A sheet that deletes and stays open adds `.undoToastHost()` to
  its content, because the shell's toast is below the sheet.
- Read the declaration and the doc comment of every store method you call
  (`Packages/LiftData/Sources/LiftData/Stores/`): nothing compiles locally.
- Logic that can be wrong goes into LiftCore (it is tested on Linux in seconds) or into a small type you can
  test in `Tests/NextSetTests` with `TestStore()` / `StoreWorld()`; a view only shows records and calls stores.
- Pass `now: Date()`, `Calendar.current` and `settings.firstWeekday` in from the view; never invent a value:
  an unknown number is `nil` and shown as "–" (`WeightText`, `StatTile` do that for you).

### 13.3 Design-system components

`App/NextSet/DesignSystem/`. What they look like and when to use them: `docs/DESIGN.md` section 2. To see
them all: the screenshots `tour-*-gallery-*` of a `ui-tests` run. Each has a `#Preview`.

| Component | Signature |
|---|---|
| `PrimaryButton` | `PrimaryButton(_ title: LocalizedStringResource, systemImage: String? = nil, plate: PlateColor? = nil, action:)`; style `PrimaryButtonStyle(plate:)` |
| `SecondaryButton` | `SecondaryButton(_ title: LocalizedStringResource, systemImage: String? = nil, role: ButtonRole? = nil, action:)`; style `SecondaryButtonStyle(isDestructive:)` |
| `Card` | `Card(padding: CGFloat = Theme.Spacing.m) { content }` |
| `StatTile` | `StatTile(value: String?, caption: LocalizedStringResource, systemImage: String? = nil)`; `nil` shows "–" |
| `Chip` | `Chip(_ title: LocalizedStringResource, systemImage: String? = nil, isSelected: Bool, action:)`, `Chip(verbatim:systemImage:isSelected:action:)` |
| `PlateBadge` | `PlateBadge(_ name: String, plate: PlateColor, style: .dot / .bar / .filled)`, `PlateBadge(_:colorHex:style:)` |
| `SetTypeBadge` | `SetTypeBadge(type: SetType, number: Int? = nil)`; `SetTypeBadge.name(of:)` |
| `WeightText` | `WeightText(kilograms: Double?, purpose: WeightPurpose = .load, style: .extraLarge / .large / .body, unit: WeightUnit? = nil)`; converts to the user's unit, speaks the unit to VoiceOver; text only: `WeightFormat.number/text/spoken(kilograms:in:purpose:)` |
| `EmptyState` | `EmptyState(systemImage:title:message:actionTitle:action:)` |
| `SectionHeader` | `SectionHeader(_ title: LocalizedStringResource, actionTitle: LocalizedStringResource? = nil, action: (() -> Void)? = nil)` |
| `ReasonLine` | `ReasonLine(_ kind: .increase / .hold / .decrease / .info / .warning / .positive, text: LocalizedStringResource)`, `ReasonLine(_:verbatim:)` |
| `AdaptiveStack` | `AdaptiveStack(spacing:rowAlignment:columnAlignment:) { items }`: a row that becomes a column at the accessibility text sizes |
| `UndoToast` | drawn by the shell; you never create it (13.2) |

Tokens and modifiers: `Theme.Spacing.xxs/xs/s/m/l/xl` (4, 8, 12, 16, 24, 32), `Theme.Radius.card/control`,
`Theme.Size.minHitTarget/primaryControl/setRowMinHeight` (44, 52, 56), colours `Theme.background`,
`.cardBackground`, `.fill`, `.ink`, `.onInk`, `.positive`, `.warning`, `.negative`, symbols
`Theme.Symbol.positive/warning/negative/done/open/inProgress/record`, `Theme.Motion.standard(reduceMotion:)`,
`.emphasis(reduceMotion:)`, `.slide(from:reduceMotion:)`; `PlateColor(hex:)` with `.fill` and `.onFill`;
`Font.numberXL`, `.numberL`, `.numberBody`; `LTR.isolate(_:)`; view modifiers `minimumHitTarget()`,
`screenBackground()`, `opaqueStatusBar()`, `numbersLeftToRight()`, `haptic(_:trigger:)`;
`Haptics.play(_:settings:)` with the events `setDone`, `workoutFinished`, `destructiveConfirm`, `selection`.

- The accent colour is ink (near white in dark mode). Use `PrimaryButton` / `PrimaryButtonStyle`; a bare
  `.borderedProminent` has an unreadable label in dark mode (D-266).
- Colour never carries meaning alone: pair `Theme.positive/warning/negative` with the matching `Theme.Symbol`
  or a word.
- A row of numbers and units ("42.5 kg × 12") built from several views gets `.numbersLeftToRight()`; inside
  one string use `LTR.isolate`.
- A component is missing or does not fit? Say so in your report; do not fork it into your feature.

### 13.4 How to add strings

The key is the English text exactly as it is in the source; every key needs Hebrew.

```
scripts/l10n-add.py "Start workout" "התחל אימון" --comment "Today: button that starts the due workout"
scripts/l10n-add.py "%lld sets" "%lld סטים" --comment "History row: number of sets"      # Text("\(count) sets")
scripts/l10n-add.py --widgets "Next workout" "האימון הבא" --comment "Widget title"       # the widget's catalog
scripts/l10n-add.py --remove "Old text"                                                   # a key you no longer use
python3 scripts/l10n-audit.py            # must end with: l10n-audit: 0 error(s), 0 warning(s)
```

- Run `python3 scripts/l10n-audit.py` before every push that touches a string. An error is a literal that is
  not in the catalog or has no Hebrew (CI job `l10n` fails on it, and the `ios` job fails again on Xcode's own
  export). A warning is a catalog key no source uses: remove it. `--list` shows every literal it found.
- Interpolations become placeholders in the key: `\(int)` is `%lld`, `\(string)` is `%@`, `\(double)` is `%lf`.
  With more than one, number them in the Hebrew text (`%1$lld`, `%2$@`). Never glue translated pieces together.
- Not localized: exercise names, notes and everything else the user typed (`Text(verbatim:)`); numbers with
  units (`WeightText`).
- One English text has one Hebrew text everywhere. If the same English needs two translations, make the keys
  differ (longer text), not the catalog.
- Add strings only with the script: it keeps the file sorted and in one format. A merge conflict in
  `Localizable.xcstrings` is resolved by keeping both entries; afterwards run `scripts/parse-check.sh` and the
  audit.
- Hebrew style: imperative masculine singular for buttons, as in the existing catalog ("מחק", "המשך"); look
  at the neighbours before inventing a term.

### 13.5 How to add a UI test and a screenshot

One file per feature, `Tests/NextSetUITests/<Feature>UITests.swift` (XCTest; it cannot import app modules):

```swift
import XCTest

final class HistoryUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testHistoryListsSeededWorkoutsInHebrew() throws {
        let app = launchApp(UITestLaunch(language: .hebrew, data: .history))      // six weeks of history
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.history))                       // tabs are found by position, never by title
        guard require(app.element("history.row.0"), in: app, "first history row") else { return }
        XCTAssertEqual(app.probe()["workouts"], "24")              // what the store holds
        attachScreenshot(named: "history-he")                      // unique, file-name-safe
    }
}
```

1. Give every element the test touches an accessibility identifier that does not depend on the language
   (`history.row.0`, `today.startWorkout`); find elements by identifier, never by a translated title.
2. `launchApp(UITestLaunch(language:appearance:textSize:data:keepsData:showsGallery:extraArguments:))`.
   `data`: `.examplePlan` (default), `.onboarding`, `.openWorkout`, `.history`, `.storeFailure`.
3. Helpers (`Tests/NextSetUITests/Support/`): `require(_:in:_:timeout:)` (waits, fails with the accessibility
   tree in the log), `app.element(_:)`, `app.openTab(_:)`, `app.tabButton(_:)`, `app.scrollUp(to:)`,
   `app.flipSwitch(_:)`, `app.probe()` / `app.waitForProbe(_:_:)` (counts and settings: `plans`, `activePlans`,
   `planDays`, `exercises`, `workouts`, `openWorkouts`, `measurements`, `unit`, `firstWeekday`, `timerSound`,
   `haptics`), `attachScreenshot(named:)`, `attachReducedScreenshot(named:)`, `attachHierarchy(of:named:)`.
   The first launch on a runner takes up to a minute: use `Self.launchTimeout` for the first wait.
4. UI tests run on `main` and on branches named `ui/<anything>`:

   ```
   git push origin HEAD:ui/alex-history
   scripts/ci-wait.sh ui/alex-history --sha "$(git rev-parse HEAD)"
   scripts/ci-screenshots.sh ui/alex-history          # writes ci-artifacts/screenshots/<name>.png or .jpg
   ```

5. **Look at every screenshot** (Read tool or image viewer): Hebrew is right to left with numbers left to
   right, nothing is cut off or overlapping, dark mode is readable. Take at least English and Hebrew; add dark
   mode and `textSize: .accessibilityXXXL` for a screen with a dense layout.
6. `ScreenshotTourUITests` already photographs every tab root and every More screen (en/he, light/dark, largest
   text) on an install without history, so your root appears there without any change. Your own test covers
   what the tour does not reach: the screen with history, sheets, states after an action.
7. The job log carries at most 8 MB of attachments per run and the tour uses most of it. A full
   `attachScreenshot` is 0.3 to 1 MB; `attachReducedScreenshot(named:)` is about 0.05 MB. Use the reduced one
   unless you need full resolution; a screenshot that did not fit is reported in the log as "not printed (log
   budget used up)" and is missing from `ci-artifacts/screenshots/`.

### 13.6 Launch arguments

Parsed in `LaunchOptions` (`App/NextSet/App/LaunchEnvironment.swift`); `UITestLaunch` builds them for you. All
`-uiTesting…` arguments do something only together with `-uiTesting`; a normal launch ignores them.

| Argument | `UITestLaunch` | Effect |
|---|---|---|
| `-uiTesting` | always | Temporary store on disk and separate settings, both wiped at launch; the 36 library exercises and the example plan (4 days) are seeded; onboarding counts as done; the real store, iCloud and permission prompts are never touched. Adds the probe element `uitest.probe`. |
| `-uiTestingOnboarding` | `data: .onboarding` | Nothing is seeded; the onboarding is shown. |
| `-uiTestingSeedHistory` | `data: .history` | Adds the synthetic history of `TestFixtures`: 24 finished workouts over the six weeks before today, a cardio entry in every fourth and one stand-alone walk, 21 body weights, one waist value, a goal. Today itself has no workout. |
| `-uiTestingOpenWorkout` | `data: .openWorkout` | Starts the first day of the example plan as the open workout (`WorkoutStore.start(planDay:)`); the workout cover is in front at launch. |
| `-uiTestingStoreFailure` | `data: .storeFailure` | The store "cannot be opened": the error screen. |
| `-uiTestingKeepData` | `keepsData: true` | Keeps store and settings of the previous launch and seeds nothing (relaunch and force-quit tests). |
| `-uiTestingGallery` | `showsGallery: true` | Adds the design-system gallery row to More. |
| `-uiTestingAppearance light` / `dark` | `appearance: .light / .dark` | Forces the appearance. |
| `-AppleLanguages (he) -AppleLocale he_IL` | `language: .hebrew` (`.english`: `(en)`, `en_US`) | Language and locale (system arguments). |
| `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` | `textSize: .accessibilityXXXL` | Text size (system argument). |

`-uiTestingSeedHistory` and `-uiTestingOpenWorkout` can be combined (`extraArguments: ["-uiTestingOpenWorkout"]`
with `data: .history`): the open workout is then prefilled from the history. A new argument is added in
`LaunchOptions` only, with a unit test in `Tests/NextSetTests/ShellLaunchTests.swift` and a row in this table.
