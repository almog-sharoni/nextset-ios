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

UI tests run only on `main` and on branches named `ui/<something>`. The whole suite takes six macOS jobs,
so while you work on a feature run **only your own test class**: push your commit to a branch whose name is
`ui/` followed by the class name.

```
git push origin HEAD:ui/TodayUITests                       # only TodayUITests, one job
scripts/ci-wait.sh ui/TodayUITests --sha "$(git rev-parse HEAD)"
scripts/ci-screenshots.sh ui/TodayUITests   # or: scripts/ci-screenshots.sh --run <run id>
ls ci-artifacts/screenshots/                # <name>.png (or .jpg), <name>.txt
```

More than one class, or a single test: `ui/TodayUITests+SeamsUITests`, `ui/TodayUITests.testStartInHebrew`.
A part that is not a class name is a label (`ui/alex+TodayUITests`). A branch without any class name
(`ui/alex-today`) runs the whole suite in six parallel jobs, as `main` does. A misspelt class name
(`ui/TodyUITests`) fails the run in a few seconds and lists the classes. Section 13.5 has the details.

Then **look at the pictures** (open `ci-artifacts/screenshots/today-he.png` with your image viewer or Read
tool). A screenshot you did not look at proves nothing. Check Hebrew (right to left), English, dark mode and
large text where your screen supports them.

`scripts/ci-screenshots.sh` rebuilds the files from the job logs (of every UI-test job of the run), where CI
prints every attachment; that works from any sandbox. The same files are in the run's `screenshots` artifact: `gh run download <run id> -R
almog-sharoni/nextset-ios -n screenshots -D <empty folder>` or `scripts/ci-screenshots.sh <branch> --artifact`
work where the network reaches GitHub's artifact storage, which the sandboxes of this project usually cannot.
Reuse one `ui/…` branch per test class instead of creating a new one for each try (push to it again; a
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

Release 1 is on `main`: the stores, the app shell, the design system, the UI-test harness and every screen. A
change to a feature stays inside its folder; a new feature adds a folder. Nothing here needs an edit of
`project.yml`.

### 13.1 The root views and what they must keep

All paths are under `App/NextSet/`. The shell and the UI tests depend on the type name and the accessibility
identifier of each root view.

| Feature | Root view | Fixed names | Where the shell shows it |
|---|---|---|---|
| Today | `Features/Today/TodayRootView.swift` | `TodayRootView`, identifier `screen.today` | root of the Today tab; consumes `DeepLink.startTodaysWorkout` |
| Plan | `Features/Plan/PlanRootView.swift` | `PlanRootView`, `screen.plan` | root of the Plan tab |
| Progress | `Features/Progress/ProgressRootView.swift` | `ProgressRootView`, `screen.progress` | root of the Progress tab |
| Past workouts | `Features/History/HistoryRootView.swift` | `HistoryRootView`, `screen.history` | `AppDestination.history`, opened from Progress (`open.history`) |
| Body weight | `Features/Body/BodyRootView.swift` | `BodyRootView`, `screen.body` | `AppDestination.body`, opened from Progress (`open.body`); consumes `DeepLink.logBodyWeight` |
| All exercises | `Features/Library/LibraryRootView.swift` | `LibraryRootView`, `screen.library` | `AppDestination.library`, opened from Plan (`open.library`) |
| Settings | `Features/Settings/SettingsView.swift` | `SettingsView`, `screen.settings` | `AppDestination.settings`, the gear on Today (`open.settings`) |
| Backup, About | `Features/Backup/BackupRootView.swift`, `Features/Settings/AboutView.swift` | `screen.backup`, `screen.about` | rows of the settings (`open.backup`, `open.about`) |
| Workout (logging) | `Features/Workout/WorkoutRootView.swift` and `Features/Workout/WorkoutMiniBar.swift` | `WorkoutRootView(workoutID:)` with `screen.workout` and a minimise control `workout.minimise`; `WorkoutMiniBar(workoutID:onRestore:)` with `workout.miniBar` | full-screen cover over the tabs; bar above the tabs of Plan and Progress while minimised (Today shows Continue) |

- The identifier (`AppTab.today.screenAccessibilityIdentifier`, `AppDestination.history.screenAccessibilityIdentifier`)
  sits on one element that is on screen whenever the screen is: the UI tests of the shell wait for it. The row or
  button that opens a screen has `AppDestination.<name>.entryAccessibilityIdentifier` (`open.<name>`) and is a
  `NavigationLink(value: AppDestination.<name>)`; tests go there with `app.openScreen(.history)`.
- Every root is already inside the tab's `NavigationStack`: set `.navigationTitle`, push with
  `NavigationLink(value:)` and register `.navigationDestination(for:)` on your root. Do not create a second
  `NavigationStack` (a sheet gets its own).
- A deep link that belongs to you waits in the router: `if router.consume(.startTodaysWorkout) { … }` in
  `.task` / `.onChange(of: router.pendingLink)`.
- The workout screen is presented by the shell. To start a workout, call the store
  (`try services.workouts.start(planDay: day.id)`); the shell brings it in front. `WorkoutRootView` calls
  `coordinator.minimise()` for the minimise control and `coordinator.close()` after finish or discard
  (`@Environment(ActiveWorkoutCoordinator.self)`).
- Screens and services that more than one feature uses (the rest timer, the exercise picker, the exercise and
  workout detail screens, the log-weight sheet, the two modes of `WorkoutRootView`) have fixed names:
  section 13.7. Text made from LiftCore values (a suggestion, a last
  result, a date, a duration) comes from the presentation layer: section 13.8.
- Shared code, not yours to change from a feature branch: `App/NextSet/App/**`, `App/NextSet/DesignSystem/**`,
  `App/Shared/**`, `Packages/**`,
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
        .navigationTitle(Text(AppDestination.history.title))
        .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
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
| the current time | `services.now()` (the injectable clock, `services.clock`) |
| the rest timer | `services.restTimer` (`RestTimerController`, 13.7) |
| undo of a delete | `undo: services.undo` on the store's delete; nothing else |
| unit, first weekday, timer sound, haptics | `@Environment(SharedSettings.self) private var settings` (the same object as `services.settings`) |
| tabs, deep links | `@Environment(AppRouter.self) private var router` |
| the open workout on screen | `@Environment(ActiveWorkoutCoordinator.self) private var coordinator` |

Rules:

- Stores take and return LiftCore records (`WorkoutRecord`, `PlanRecord`, …) and save at once. Keep records in
  `@State`; load them in `.task(id: services.changes.<area>)`. No `@Query`, no `ModelContext`, no `@Model`
  class, no `RecordStore` in feature code (D-269).
- Every store method is `throws(StoreError)`. Catch it where you call and show it. No `try!`, no empty
  `catch`. A read that failed and leaves the screen with nothing to show: `ErrorState(error) { reload() }`
  (13.3). A write that failed: an alert or an inline `ReasonLine(.warning, verbatim:)` next to the control.
- Every delete passes `undo: services.undo`. A sheet that deletes and stays open adds `.undoToastHost()` to
  its content, because the shell's toast is below the sheet.
- Read the declaration and the doc comment of every store method you call
  (`Packages/LiftData/Sources/LiftData/Stores/`): nothing compiles locally.
- Logic that can be wrong goes into LiftCore (it is tested on Linux in seconds) or into a small type you can
  test in `Tests/NextSetTests` with `TestStore()` / `StoreWorld()`; a view only shows records and calls stores.
- **"Now" is `services.now()`, never `Date()`.** Pass `now: services.now()`, `Calendar.current` and
  `settings.firstWeekday` in from the view. The UI tests freeze this clock (`-uiTestingNow`, 13.6), so a
  screenshot with "Today", "Yesterday", a date or a weekday is the same on every run; a `Date()` in a feature breaks
  that. (`TimelineView` and `Text(timerInterval:)` still follow the system clock: compute what you show from
  `services.now()` inside them, as `RestTimerBar` does.) Unit tests pass `AppClock.fixed(date)` or
  `AppClock { clock.date }` to `AppServices(container:settings:clock:)`.
- Never invent a value: an unknown number is `nil` and shown as "–" (`WeightText`, `StatTile` do that for you).

### 13.3 Design system

How everything looks: `docs/DESIGN.md` sections 2 to 4. **A new screen is built from the parts in
`App/NextSet/DesignSystem/Parts/`.** To see them: the pictures `design-*` of a run of `DesignGalleryUITests`, the
gallery itself (`-uiTestingDesign <page>`), or the example above each type.

| Part | Signature |
|---|---|
| Colours of a workout | `.workoutColors(WorkoutColors(hex: workout.colorHex))` once per screen; read with `@Environment(\.workoutColors)`: `disc rim plate onPlate text tint edge muscle helper`. Without it: petrol |
| Neutral colours | `Theme.page surface soft soft2 line chosenSegment ink sub faint destructive`. They know sheets, dark mode and Increase Contrast by themselves |
| Type | `Text("…").typeStyle(.title)`: `title progressTitle innerTitle largeSheetTitle sheetTitle exerciseName longExerciseName heading rowTitle button body sentence link reason second group small timer bigNumber hugeNumber setNumber(_:)`; `.balanced()` for two even lines |
| `PlateStage` | `PlateStage(_ visual: ExerciseVisual?, size: .today / .workout / .start / .planDay, progress:, isPaused:)`, `.fitted(to:)`, `.platePlace(leading: 182)` cuts it off at the edge |
| `PersonCircle` | `PersonCircle(_ visual, size: 54, isCurrent: false, rim: 0, cornerRadius: nil)` |
| `MainButton`, `QuietButton`, `TextButton`, `RoundButton` | one `MainButton` per screen; `QuietButton(_:systemImage:role:height:)`; `TextButton(_:systemImage:kind: .link / .neutral / .destructive)`; `RoundButton(_:systemImage:size:)`, `RoundButtonLabel` for menus |
| `PlateButton` | `PlateButton(_ title, symbol: .tick / .pencil / .forward, ring: .empty / .running(from:to:) / .full, now:, action:)` |
| `SetNumbers` | `SetNumbers(weight: .init("45", unit:name:spoken:), reps: …, onStep:, onType:)` |
| `SetChipRow` | `SetChipRow(chips, onTap:) { id in menu } add: { menu }` with `SetChip(id:mark:state:spoken:)` |
| `AnswerRow` | `AnswerRow(chosen: 1...2, onAnswer:, onSkip:)` |
| `SetLine`, `SetLineUndo`, `ExerciseBars`, `RowLine` | the line above the chips, the bars at the top of the workout, the line between rows |
| `StepperRow`, `StepperCapsule`, `RepeatButton` | numbers in a form; plus and minus that repeat while they are held |
| `WeekRow`, `WeekPlate`, `Barbell` | the week, one plate of it, the bar of a rest day |
| `ExerciseRow`, `FactRow`, `RowChevron`, `.plainRow()` | rows; `plainRow()` for a `List` that must look like the drawings |
| `BodyNumbers`, `BodyNumbersList`, `BodyMapPair` | the body with numbers |
| `SheetHeader`, `EmptyHint`, `.saveFailedAlert(…)` | top of a sheet, nothing here yet, a write that failed |
| `FlexRow` | a row with widths by weight: `FlexRow(spacing: 14) { a.flex(1.32); b }` |
| `UndoToast` | drawn by the shell; you never create it (13.2) |

The components below belong to the first design. They stay until the last screen that uses them is rebuilt; do not
use them in a new screen, and delete one when you remove its last use.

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
| `ErrorState` | `ErrorState(_ error: any Error, retry: (() -> Void)? = nil)`: "Something went wrong", "Your data was not changed.", the technical text, and "Try again" when `retry` is given; identifier `errorState` |
| `SectionHeader` | `SectionHeader(_ title: LocalizedStringResource, actionTitle: LocalizedStringResource? = nil, action: (() -> Void)? = nil)` |
| `ReasonLine` | `ReasonLine(_ kind: .increase / .hold / .decrease / .info / .warning / .positive, text: LocalizedStringResource)`, `ReasonLine(_:verbatim:)` |
| `AdaptiveStack` | `AdaptiveStack(spacing:rowAlignment:columnAlignment:) { items }`: a row that becomes a column at the accessibility text sizes |
| `ExerciseThumbnail` | `ExerciseThumbnail(_ visual: ExerciseVisual, size: .small / .medium / .large)`; `ExerciseVisual(exercise)` decides between figure and muscle badge |
| `ExerciseFigureView` | `ExerciseFigureView(movement: visual.movement, name: exercise.name, height: 300)`: the moving figure, on a card |
| `MuscleBadge`, `BodyMapView`, `MusclesStrip` | `MuscleBadge(visual.focus, size:)`, `BodyMapView(sets: [MuscleGroup: Int], selection: Binding<MuscleGroup?>?)`, `MusclesStrip([ExerciseVisual])` |

Tokens and modifiers: `Theme.Spacing.xxs/xs/s/m/l/xl/xxl` (4, 8, 12, 16, 20, 28, 44) and `.margin` (20),
`Theme.Radius.form/field` (26, 20), `Theme.Size.minHitTarget/stepper/quietButton/mainButton/row` (44, 52, 56, 60, 72),
symbols
`Theme.Symbol.positive/warning/negative/done/open/inProgress/record`, `Theme.Motion.standard(reduceMotion:)`,
`.emphasis(reduceMotion:)`, `.slide(from:reduceMotion:)`; `PlateColor(hex:)` with `.fill` and `.onFill`;
`Font.numberXL`, `.numberL`, `.numberBody`; `LTR.isolate(_:)`; view modifiers `minimumHitTarget()`,
`screenBackground()`, `opaqueStatusBar()`, `numbersLeftToRight()`, `haptic(_:trigger:)`;
`Haptics.play(_:settings:)` with the events `setDone`, `workoutFinished`, `destructiveConfirm`, `selection`.

- The accent colour is petrol; `workoutColors(_:)` also sets the tint for system controls below it.
- Colour never carries meaning alone: a word, a tick or a number stands with it.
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
- Add strings only with the script: it keeps the file sorted and in one format.
- **Merges of the catalog.** Every feature adds keys to the same file, and git's line merge reports a conflict
  whenever two branches add keys next to each other. `scripts/l10n-merge.py` merges the catalogs key by key
  instead; `.gitattributes` names it for `*.xcstrings`. The clones and worktrees of this project already have
  it switched on (the setting is in the shared `.git/config`). In a fresh clone, once:

  ```
  git config merge.xcstrings.name "String Catalog three-way merge"
  git config merge.xcstrings.driver "python3 scripts/l10n-merge.py %O %A %B"
  ```

  After that `git merge`, `git rebase` and `git cherry-pick` merge `Localizable.xcstrings` on their own: keys
  added on either side are kept, a key removed on one side and untouched on the other is removed, and the file
  stays sorted. A real conflict is left only when both sides changed the **same** key differently (two Hebrew
  texts for one English text): the merge stops, the file is valid JSON with your side in it, and the message
  names the keys. Decide, fix with `scripts/l10n-add.py "<key>" "<Hebrew>" --force`, `git add` the file and
  continue. Without the setting git falls back to its line merge; then resolve a conflict by keeping both
  entries. Either way run `scripts/parse-check.sh` and `python3 scripts/l10n-audit.py` after a merge.
  `python3 scripts/l10n-merge.py --self-test` checks the driver itself (CI runs it in the `l10n` job).
- Hebrew style: no gender. Buttons are nouns or plural verbs ("מחיקה", "מתחילים"), never "מחק" or "התחל"
  (docs/DESIGN.md section 10). The exact words of every drawing stand in section 11: use grep before you
  invent one. Texts of the first design that still say "התחל" go with their screens.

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
        XCTAssertTrue(app.openScreen(.history))                    // tabs are found by position, never by title
        guard require(app.element("history.row.0"), in: app, "first history row") else { return }
        XCTAssertEqual(app.probe()["workouts"], "24")              // what the store holds
        attachScreenshot(named: "history-he")                      // unique, file-name-safe
    }
}
```

1. Give every element the test touches an accessibility identifier that does not depend on the language
   (`history.row.0`, `today.startWorkout`); find elements by identifier, never by a translated title.
2. `launchApp(UITestLaunch(language:appearance:textSize:data:keepsData:showsGallery:now:extraArguments:))`.
   `data`: `.examplePlan` (default), `.onboarding`, `.openWorkout`, `.history`, `.storeFailure`.
   `now: "2026-03-15T09:30:00Z"` freezes the app's clock: set it for every screenshot that shows a date, a
   weekday or "Yesterday", and leave it out in a test that waits for time to pass (13.6).
3. Helpers (`Tests/NextSetUITests/Support/`): `require(_:in:_:timeout:)` (waits, fails with the accessibility
   tree in the log), `app.element(_:)`, `app.openTab(_:)`, `app.openScreen(_:)`, `app.tabButton(_:)`, `app.scrollUp(to:)`,
   `app.flipSwitch(_:)`, `app.probe()` / `app.waitForProbe(_:_:)` (counts and settings: `plans`, `activePlans`,
   `planDays`, `exercises`, `workouts`, `openWorkouts`, `measurements`, `unit`, `firstWeekday`, `timerSound`,
   `haptics`), `attachScreenshot(named:)`, `attachReducedScreenshot(named:)`, `attachHierarchy(of:named:)`.
   The first launch on a runner takes up to a minute: use `Self.launchTimeout` for the first wait.
4. Run **only your class** while you work on it. The branch name chooses the tests; nothing is committed
   for it, so nothing can conflict:

   ```
   git push origin HEAD:ui/HistoryUITests
   scripts/ci-wait.sh ui/HistoryUITests --sha "$(git rev-parse HEAD)"
   scripts/ci-screenshots.sh ui/HistoryUITests        # writes ci-artifacts/screenshots/<name>.png or .jpg
   ```

   | Branch you push to | What runs |
   |---|---|
   | `ui/HistoryUITests` | the class `HistoryUITests`, one job |
   | `ui/HistoryUITests+SeamsUITests` | both classes, one job |
   | `ui/HistoryUITests.testEditInHebrew` | one test |
   | `ui/alex+HistoryUITests` | `HistoryUITests`; `alex` is only a label (not a class name) |
   | `ui/alex-history` (no class name in it) | the whole suite in four parallel jobs, like `main` |
   | `ui/HistoryUITest` (looks like a class, is none) | nothing: the run fails in seconds and lists the classes |

   The class names are read from `Tests/NextSetUITests/*.swift` by `scripts/ci-ui-tests.py`; a new class
   needs no change anywhere. `python3 scripts/ci-ui-tests.py list` prints every test it sees, and
   `python3 scripts/ci-ui-tests.py plan --shards 4 --ref-name ui/HistoryUITests` prints what a push to that
   branch would run. Without pushing to a second branch, a manual run does the same for a branch that is
   already on GitHub: `gh workflow run ci.yml -R almog-sharoni/nextset-ios --ref <branch> -f
   ui_tests="HistoryUITests SeamsUITests"` (it cancels a run of that branch that is still going, and it also
   runs the three jobs every push runs). Before your feature is merged, run the whole suite once
   (`ui/<label>` without a class name): the shell tests and the screenshot tour walk through your screens too.

   A UI test that fails is run a second time by CI and counts as failed only when it fails twice (a fresh
   simulator stalls once for up to 90 seconds; docs/CI.md). Do not lean on it: a test of yours that needs
   the second attempt more than once has a real problem.

5. **Look at every screenshot** (Read tool or image viewer): Hebrew is right to left with numbers left to
   right, nothing is cut off or overlapping, dark mode is readable. Take at least English and Hebrew; add dark
   mode and `textSize: .accessibilityXXXL` for a screen with a dense layout.
6. `ScreenshotTourUITests` already photographs every tab root and every `AppDestination` (en/he, light/dark, largest
   text) on an install without history, so your root appears there without any change. Your own test covers
   what the tour does not reach: the screen with history, sheets, states after an action.
7. The job log carries at most 8 MB of attachments per job (the whole suite runs in four jobs, each with its
   own 8 MB; a run of your class alone has 8 MB to itself). A full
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
| `-uiTestingGallery` | `showsGallery: true` | Adds what no user ever sees: a row in the settings that opens the seam gallery (`open.seams`, 13.7) and a button with chart samples on Progress. |
| `-uiTestingDesign <page>` | `extraArguments:` | Debug builds: a page of the gallery of the design-system parts instead of the app (`DesignGallery.Page`). |
| `-uiTestingNow 2026-03-15T09:30:00Z` | `now: "2026-03-15T09:30:00Z"` | Freezes the clock of the app (`services.now()`) at that instant; also the "today" the fixtures are built around. ISO 8601 with a time zone, or a date alone (`2026-03-15`: 12:00 on that day in the simulator's time zone). Time does not pass in the app: a rest timer stays at its first value. A value that cannot be read is ignored (real clock). |
| `-uiTestingAppearance light` / `dark` | `appearance: .light / .dark` | Forces the appearance. |
| `-uiTestingTimerAlerts system` / `denied` | `extraArguments: ["-uiTestingTimerAlerts", "system"]` | What the rest timer does outside the app. Without it a test launch posts no notification, starts no Live Activity and never asks for a permission. `system`: the real notification centre and ActivityKit (the system's permission prompt appears at the first rest). `denied`: as if the user had refused notifications (the hint in Settings). |
| `-uiTestingVisuals <page>` | `extraArguments:` | Debug builds: the gallery of the exercise figures, thumbnails, badges and muscle map instead of the app (`figures`, `figure/<movement id>`, `thumbnails`, `badges`, `map`, `emptyMap`, `strip`, `contrast`). |
| `-uiTestingFigureMotion moving` / `still` | `extraArguments:` | Whether exercise figures move when they appear. Without it they are still in a test launch, as with Reduce Motion, so that screenshots are the same on every run. |
| `-uiTestingBackupFile <name>` | `extraArguments:` | "Choose a backup file" on the Backup screen opens a built-in test file (`sample`, `newer`, `broken`) instead of the system picker. |
| `-AppleLanguages (he) -AppleLocale he_IL` | `language: .hebrew` (`.english`: `(en)`, `en_US`) | Language and locale (system arguments). |
| `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXXXL` | `textSize: .accessibilityXXXL` | Text size (system argument). |

`-uiTestingSeedHistory` and `-uiTestingOpenWorkout` can be combined (`extraArguments: ["-uiTestingOpenWorkout"]`
with `data: .history`): the open workout is then prefilled from the history. A new argument is added in
`LaunchOptions` only, with a unit test in `Tests/NextSetTests/ShellLaunchTests.swift` and a row in this table.

### 13.7 Seams: shared screens and services with fixed names

Several features use the same screens and the same rest timer. Each has one owner. **The type name, the `init`
signature and the accessibility identifiers below do not change**; the owner may add parameters with default
values. Everyone else only calls them.

| Seam | File (under `App/NextSet/`) | Signature | Identifiers | Owner |
|---|---|---|---|---|
| Rest timer service | `Services/RestTimer/RestTimerController.swift` | `services.restTimer`: `@MainActor @Observable final class RestTimerController` | – | rest timer |
| Rest timer bar | `Features/RestTimer/RestTimerBar.swift` | `RestTimerBar()` | `restTimer.bar`, `restTimer.remaining`, `restTimer.over`, `restTimer.extend`, `restTimer.skip`, `restTimer.dismiss` | rest timer |
| Exercise picker | `Features/Library/ExercisePickerSheet.swift` | `ExercisePickerSheet(title: LocalizedStringResource, excluding: Set<UUID> = [], onPick: @escaping (ExerciseRecord) -> Void)` | `exercisePicker`, `exercisePicker.row.<exercise uuid>`, `exercisePicker.empty`, `exercisePicker.cancel` | exercise library |
| Exercise detail | `Features/Progress/ExerciseDetailView.swift` | `ExerciseDetailView(exerciseID: UUID)` | `screen.exerciseDetail`, `exerciseDetail.name`, `exerciseDetail.session.<workout uuid>`, `exerciseDetail.empty`, `exerciseDetail.missing` | progress |
| Workout detail | `Features/History/WorkoutDetailView.swift` | `WorkoutDetailView(workoutID: UUID)` | `screen.workoutDetail`, `workoutDetail.date`, `workoutDetail.exercise.<workout exercise uuid>`, `workoutDetail.missing` | history |
| Log weight | `Features/Body/LogWeightSheet.swift` | `LogWeightSheet(onSaved: @escaping (BodyMeasurementRecord) -> Void = { _ in })` | `logWeight.sheet`, `logWeight.value`, `logWeight.date`, `logWeight.save`, `logWeight.cancel`, `logWeight.error` | body |
| Workout screen | `Features/Workout/WorkoutRootView.swift` | `WorkoutRootView(workoutID: UUID)` | `screen.workout`, `workout.minimise` (open workout), `workout.done` (finished workout) | workout |

How to use them:

```swift
// Rest timer: after a set is marked done (the workout screen).
let completion = try services.workouts.markSetDone(set.id, in: workout.id, now: services.now())
services.restTimer.start(completion.restDecision, exerciseName: name, exerciseID: exercise.exerciseID,
                         workoutID: workout.id, workoutExerciseID: exercise.id, setID: set.id)
// The bar draws nothing while there is no timer, so it is placed unconditionally:
List { … }.safeAreaInset(edge: .bottom) { RestTimerBar() }

// Exercise picker (it brings its own NavigationStack, search and Cancel; it dismisses itself after a pick):
.sheet(isPresented: $isAdding) {
    ExercisePickerSheet(title: "Add exercise", excluding: Set(day.items.map(\.exerciseID))) { exercise in
        add(exercise)
    }
}

// Detail screens are pushed inside the tab's NavigationStack:
NavigationLink { ExerciseDetailView(exerciseID: exercise.id) } label: { … }
NavigationLink { WorkoutDetailView(workoutID: workout.id) } label: { … }

// Log weight (its own NavigationStack; saves through services.body, then calls onSaved and dismisses itself):
.sheet(isPresented: $isLogging) { LogWeightSheet { _ in } }

// Edit a finished workout (History):
.fullScreenCover(item: $edited) { workout in WorkoutRootView(workoutID: workout.id).undoToastHost() }
```

**`RestTimerController`** (`services.restTimer`; one timer for the whole app, kept in
`SharedSettings.restTimerState`, so it survives a force-quit):

| Member | Meaning |
|---|---|
| `state: RestTimerState?` | The timer (LiftCore). `nil`: none. Observable: a view that reads it redraws. |
| `start(_ decision: RestDecision, exerciseName: String, exerciseID: UUID? = nil, workoutID: UUID? = nil, workoutExerciseID: UUID? = nil, setID: UUID? = nil) -> Bool` | Starts the rest a store decided (`SetCompletion.restDecision`). `.noRest` and `.continueSuperset` start nothing and leave a running timer alone; returns whether a timer was started. |
| `start(seconds: Int, exerciseName: String, exerciseID:workoutID:workoutExerciseID:setID:) -> Bool` | Starts a rest of that length; zero or less starts nothing. Replaces a running timer. |
| `start(_ timer: RestTimerState)` | Takes a prepared state as it is. |
| `extend(by seconds: Int = 30)` | Adds time. On a rest that is over it starts a new rest of that length for the same exercise. |
| `skip()` | Ends the rest now; the state stays with `wasSkipped`, the bar disappears. |
| `clear()`, `clear(ifWorkout: UUID)` | Removes the timer (workout finished or discarded). |
| `remaining(at:) -> TimeInterval`, `secondsRemaining(at:) -> Int`, `isRunning(at:) -> Bool`, `isOver(at:) -> Bool`, `progress(at:) -> Double` | Passthroughs to the state; without a timer 0 / `false`. Pass `services.now()`. |
| `restoreAfterLaunch()` | Called by `AppBootstrap` once: a rest that is still running continues, one that ended while the app was closed is removed. |

`WorkoutRootView` has two modes, chosen by the status of the workout the id names, not by a parameter: an
**open** workout is the logging screen (minimise control `workout.minimise`, rest timer, Finish), a
**finished** one is edit mode (no timer, no minimise, no Finish; **Done**, `workout.done`, dismisses it).

### 13.8 The presentation layer: text from LiftCore values

`App/NextSet/Presentation/` is the **one place** that turns LiftCore values into text, in English and Hebrew.
A feature never writes its own "All sets hit 12 with RIR 2+", "Yesterday" or "RIR 2" strings: it calls a presenter, so
the same value reads the same on Today, in the workout, in History and in a widget. Everything returns a
`String`; show it with `Text(verbatim:)` (or `ReasonLine(_:verbatim:)`). The catalog keys live in the same
String Catalog and were added with `scripts/l10n-add.py`.

Every function that produces words takes `language: DisplayLanguage = .app` (`.app` is the language the app
runs in; `.english` and `.hebrew` are for unit tests, which check both languages in one run). Numbers with
units are left-to-right fragments already (`LTR.isolate`), so they sit correctly in a Hebrew sentence.

| Type (file) | Functions |
|---|---|
| `SuggestionPresenter` (`SuggestionPresenter.swift`) | `headline(for: Suggestion, unit:, language:) -> String` ("42.5 kg × 8–12"); `reason(for: Suggestion, language:) -> String?` and `reason(_ reason: SuggestionReason, kind:, language:)` (one sentence for every `SuggestionReason`); `alternativeLabel(for:unit:language:) -> String?`; `increaseNotice(for:language:) -> String?`; `comparisonNote(for:language:) -> String?`; `spoken(for:unit:language:) -> String` (VoiceOver) |
| `SuggestionDirection` | `init(_ suggestion: Suggestion)`: `.increase / .hold / .decrease / .firstTime`; `reasonKind` (for `ReasonLine`), `symbolName`, `spokenName(in:)` |
| `LastResultPresenter` (`LastResultPresenter.swift`) | `text(for: LastResult?, unit:, includesUnit: Bool = true) -> String` ("40 kg × 12, 12, 11 · RIR 2"; "–" for `nil`); `caption(for: LastResult, now:, calendar:, language:) -> String` (when and where from: "Yesterday", "Nov 14 · another workout"); `lowestRIR(of:) -> Double?`; `spoken(for:unit:language:) -> String` |
| `SetPresenter` | `summary(weightKg:reps:rir:unit:) -> String`, `summary(of: SetRecord, unit:)` ("42.5 kg × 10 · RIR 2", blanks as "–"); `spoken(type:number:weightKg:reps:rir:isDone:unit:language:)`, `spoken(of: SetRecord, number:, includesDoneState:, unit:, language:)` |
| `RecordPresenter`, `TrendPresenter` (`RecordPresenter.swift`) | `valueText(for: PersonalRecord / PersonalRecordEvent, unit:)`; `newRecordLine(for: PersonalRecordEvent, loadType:, language:)`; `TrendPresenter.line(for: WeightTrendSummary, language:)`, `line(for: TrendJudgement, insufficiency:, language:)`, `reasonKind(for:)`, `weeklyRate(_:unit:language:)` |
| Names (`DisplayNames.swift`) | `displayName(in:)` on `MuscleGroup`, `Equipment`, `LoadType` (+ `shortCaption(in:)`), `SetType` (+ `badgeLetter(in:)`, `spokenName(number:in:)`), `CardioType` (+ `CardioType.displayName(ofStoredType:in:)`), `MeasurementKind`, `PersonalRecordKind` (`displayName(loadType:in:)`) |
| `RIRText`, `RepsText` (`ValueText.swift`) | `RIRText.value(_:)` ("2", "2.5", "–"), `.label(_:)` ("RIR 2"), `.spoken(_:language:)`; `RepsText.value(_:)`, `.target(low:high:language:)` ("8–12"), `.count(_:language:)` ("10 reps"), `.spoken(_:language:)`, `.spokenTarget(low:high:language:)` |
| `WeightDisplay` | `text(_ kilograms: Double?, unit:, purpose:)` ("42.5 kg"), `spoken(_:unit:purpose:language:)`, `signedChange(_:unit:)` ("+2.5 kg") |
| `DurationText` | `clock(_ seconds:)` ("1:30"), `short(_:language:)` ("1 hr, 5 min", "45 min"), `spoken(_:language:)` ("1 hour, 5 minutes"), `spokenCountdown(_:language:)` ("1 minute, 30 seconds"), `minutes(_:language:)` |
| `DateText` (`DateText.swift`) | `relativeDay(_:now:calendar:includesWeekday:language:)` ("Today", "Yesterday", "Tomorrow", otherwise the date: "Nov 14", "Nov 14, 2023" in another year), `day(_:relativeTo:calendar:includesWeekday:language:)` (always the date), `fullDay(_:calendar:language:)`, `time(_:calendar:language:)`, `weekdayName(_:style:language:)`, `orderedWeekdays(firstWeekday:)` |
| `NumberInput` | `decimal(_ text: String) -> Double?` ("82.4", "82,4", Arabic-Indic digits; anything else `nil`), `kilograms(_:unit:) -> Double?` (what the user typed in the display unit) |

Rules:

- An unknown value is blank ("–", `Formatting.blank`), never 0. A `nil` goes in, "–" comes out.
- The unit is always passed in: read it from `@Environment(SharedSettings.self)` (`settings.weightUnit`), so a
  change of the setting redraws the screen.
- Exercise names are data: a presenter never translates or changes them.
- Something is missing (a new reason, a new wording)? Add it **here**, with the string through
  `scripts/l10n-add.py` and a test in `Tests/NextSetTests/PresentationTests.swift`, in a commit of its own,
  and say so in your report. `PresentationTests` checks that every `SuggestionReason` and every enum case has
  a non-empty text in both languages: a new case in LiftCore without a text here fails there.
