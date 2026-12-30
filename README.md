# NextSet

A native SwiftUI iPhone app that logs strength training faster than a notes app and says what to lift next.
Hebrew (right to left) and English, kg or lb, offline, no account, no analytics, no server.
iOS 26, Swift 6, SwiftData, no third-party dependencies.

## State

| Part | State |
|---|---|
| `Packages/LiftCore` | Built and tested on Linux and macOS: all logic (progression, records, schedule, trend, backup, session, seed data, plate calculator, nutrition, weekly review). |
| `Packages/LiftData` | Built and tested in CI: SwiftData models, record mapping, `RecordStore`, `BackupStore`, `SeedStore`, `SharedSettings`, and the stores the screens use: `WorkoutStore`, `PlanStore`, `ExerciseStore`, `BodyStore`, `UndoService`. |
| App | Foundation: app shell (five tabs, open-workout cover and mini bar, undo toast, store error screen), design system, onboarding, More, Settings, About, in English and Hebrew. Today, History, Progress, Body, Plan, Library, Backup and the workout screen are placeholders: the features are next (`docs/CONTRIBUTING.md` section 13). |
| Widgets | Extension with one placeholder widget. |
| CI | GitHub Actions: LiftCore on Linux, localization audit, app build and unit tests on the iPhone simulator, UI tests with screenshots. |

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
