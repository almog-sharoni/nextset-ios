# NextSet

A native SwiftUI iPhone app that logs strength training faster than a notes app and says what to lift next.
Hebrew (right to left) and English, kg or lb, offline, no account, no analytics, no server.
iOS 26, Swift 6, SwiftData, no third-party dependencies.

## What the app does today

Release 1 of `docs/SPEC.md` is built, except the web-log import (postponed by the owner, D-003).

- **Today**: the workout that is due with last results, suggested weight and reps and the reason; the week; rest
  days; start or resume; quick weight and cardio entries; "not feeling well".
- **Workout**: one tap logs a set; set editor with weight, reps, RIR and set type; add, delete, reorder, swap;
  cardio, notes, machine setting; finish summary with new records; survives a force-quit.
- **Rest timer**: starts with the set; notification, Lock Screen and Dynamic Island with +30 s and Skip; an
  optional loud alarm.
- **History**: list and calendar; edit, repeat, delete with Undo.
- **Progress**: per exercise a chart of top weight, estimated 1RM and volume, records and the full set history.
- **Body**: weight with 7-day average, goal range and rates; waist.
- **More**: plan editor, exercise library, settings, backup (JSON and CSV export, restore with a summary).

Release 2 (Home Screen widgets, Apple Health, shortcuts, weekly review and more) is not started.

### Release 1 acceptance

| Condition (`docs/SPEC.md`) | Status |
|---|---|
| A full seven-exercise workout can be logged in airplane mode | CI logs all seven exercises (17 sets) with one tap per set (`WorkoutUITests`); the app contains no network code. Airplane mode itself: **needs the phone** (A1). |
| Force-quitting mid-workout loses nothing | Verified in CI (`WorkoutUITests.testEverySetSurvivesAForceQuit`). Try it once on the phone (A2). |
| The rest alert fires on time with the phone locked | **Needs the phone** (A3). CI verifies the timer logic and one scheduled notification in the simulator. |
| Imported workouts match the web log set by set | **Open**: the importer is postponed (D-003). |
| Export, delete the app, reinstall and restore gives identical data | Export and restore into an empty store give equal data in unit tests; the screens are UI-tested with built-in files. The real Files round trip: **needs the phone** (A5). |
| Every screen works in Hebrew and English, light and dark, at large text sizes | Screenshots of every feature in CI, looked at by hand; not every state in every combination. Daily use: **needs the phone** (A6). |

The rows A1 to A6 and everything else that only a phone can show are in `docs/DEVICE_CHECKLIST.md`.

### Parts

| Part | State |
|---|---|
| `Packages/LiftCore` | All logic, tested on Linux and macOS: progression, records, schedule, trend, backup, session, seed data (and, for Release 2, plate calculator, nutrition, weekly review). |
| `Packages/LiftData` | SwiftData models, stores, settings, undo, backup. Tested in CI. |
| `App/NextSet` | The app, English and Hebrew. |
| `App/NextSetWidgets` | The Live Activity of the rest timer. |
| CI | GitHub Actions: LiftCore on Linux, localization audit, app build and unit tests on the iPhone simulator, UI tests with screenshots. |

## Install

`docs/INSTALL.md`: a Mac with Xcode 26, an iPhone on iOS 26 and a free Apple ID are enough.

## Documents

| File | Contents |
|---|---|
| `docs/SPEC.md` | The product spec, as given by the owner. |
| `docs/DESIGN.md` | The UI design contract: screens, components, tokens, RTL and accessibility. |
| `docs/ARCHITECTURE.md` | Modules, names, rules; what is built and what is planned. |
| `docs/DECISIONS.md` | Every choice made where the spec is silent, numbered `D-nnn`. |
| `docs/CONTRIBUTING.md` | The engineer cheat sheet: worktree, tests, CI, screenshots, commits. |
| `docs/CI.md` | CI jobs, scripts and UI-test helpers. |
| `docs/IMPORT_FORMAT.md` | The JSON backup format and the CSV export. |
| `docs/DEVICE_CHECKLIST.md` | What to check on a real iPhone, step by step. |
| `docs/INSTALL.md` | Installing on your own iPhone with Xcode and a free Apple ID (not yet tried on a device). |

## Build

On a Mac with Xcode 26 and XcodeGen:

```
brew install xcodegen
xcodegen generate
open NextSet.xcodeproj
```

The Xcode project is generated from `project.yml` and is not in git. Without a Mac, see `docs/CONTRIBUTING.md`:
LiftCore is tested in Docker (`swift:6.2`), everything else in CI.
