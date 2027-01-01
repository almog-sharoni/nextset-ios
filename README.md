# NextSet

A calm, native SwiftUI iPhone app that logs strength training: one exercise and one set at a time, one tap per set, and it says
what to lift next.
Hebrew (right to left) and English, kg or lb, offline, no account, no analytics, no server.
iOS 26, Swift 6, SwiftData, no third-party dependencies.

## What the app does today

Release 1 of `docs/SPEC.md` is built, except the web-log import (postponed by the owner, D-003).

The app has three tabs.

- **Today**: one sentence and one button. The workout that is due, a rest day, or what was done today; the week as a row of
  plates; walks, runs and weigh-ins; "take it easy today". The gear leads to settings and backup.
- **Workout**: the exercise with a moving picture and one large number on a block of colour. A tap saves the set with it, a slide
  changes it. The number is printed on the page, the block becomes the clock of the rest, and one question stands between them
  ("How many more could you do?"). Swap, skip, reorder, add sets, notes, walks from one list; Undo for every step; survives a
  force-quit.
- **Rest timer**: starts with the set; notification, Lock Screen and Dynamic Island with +30 and Skip; an optional alarm.
- **Plan**: workouts with their days and colours, exercises, sets and reps; several plans; the exercise library with filters and
  own exercises.
- **Progress**: "How am I doing?" in one sentence, the sets of last week on a body, each exercise with its chart and results;
  past workouts as list and calendar, which can be changed or repeated; body weight with average and goal, waist.
- **Backup**: a copy as a file, a spreadsheet, restore with a summary before anything is changed.

Release 2 (Home Screen widgets, Apple Health, shortcuts, weekly review and more) is not started.

### Release 1 acceptance

| Condition (`docs/SPEC.md`) | Status |
|---|---|
| A full seven-exercise workout can be logged in airplane mode | CI logs all seven exercises (17 sets) with one tap per set (`WorkoutUITests`); the app contains no network code. Airplane mode itself: **needs the phone** (A1). |
| Force-quitting mid-workout loses nothing | Verified in CI (`WorkoutUITests.testNothingIsLostWhenTheAppIsClosed`). Try it once on the phone (A2). |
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
| `Packages/MotionKit` | The moving person for each exercise and the muscles of the body, drawn in code. |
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
