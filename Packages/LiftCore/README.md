# LiftCore

The pure-logic core of NextSet: value types and rules, with no UI, no SwiftData and no third-party
dependencies. It uses Foundation only, so it builds and is tested on Linux as well as on Apple platforms.

Everything that decides something (progression, records, trends, schedule, backup merge) belongs here. The
app, the widgets and the watch app call it; they contain no business rules of their own. See
`docs/ARCHITECTURE.md` section 3 for the list of modules.

## What is here

| File or folder | Content |
|---|---|
| `Sources/LiftCore/Enums.swift` | `MuscleGroup`, `Equipment`, `LoadType`, `SetType`, `WorkoutStatus`, `CardioType`, `MeasurementKind`, `WeightUnit`, and the `LenientStringEnum` protocol they share. |
| `Sources/LiftCore/Records.swift` | The canonical records (`ExerciseRecord`, `PlanRecord`, `WorkoutRecord`, `SetRecord`, …) and the `LiftRecord` protocol. |
| `Sources/LiftCore/Units.swift` | `Units`: kg↔lb, rounding to a step, display rounding, weight comparison. |
| `Sources/LiftCore/RIR.swift` | `RIR`: allowed values, display text, parsing. |
| `Sources/LiftCore/E1RM.swift` | `E1RM`: the Epley estimate and where it is not defined. |
| `Sources/LiftCore/Formatting.swift` | `Formatting`: locale-independent text for numbers, weights, durations, rep ranges. |
| `Sources/LiftCore/Volume.swift` | `Volume`, `SetCounts`, `LoadType.table(for:)`. |
| `Sources/LiftCore/History.swift` | `History`: sessions of an exercise, last result, chart series, the one workout order. |
| `Sources/LiftCore/PersonalRecords.swift` | `PersonalRecords`: standing records and the new records of a workout. |
| `Sources/LiftCore/Progression/` | `ProgressionEngine` (SPEC progression rules) and `Suggestion`, `SuggestionKind`, `SuggestionReason`: what to lift next and why. |
| `Sources/LiftCore/Schedule/` | `DayKey`, `CalendarWeek`, `Schedule` (today, week status, next workout), training blocks. |
| `Sources/LiftCore/Trend/` | `Trend`: body-weight averages, weekly rate, judgement; waist check. |
| `Sources/LiftCore/Nutrition/` | `Nutrition`: daily totals against targets, averages. |
| `Sources/LiftCore/RestTimer/` | `RestTimerState` and `RestTimerRules` (superset rule). |
| `Sources/LiftCore/Session/` | `WorkoutBuilder` (start a plan day, start empty, repeat a past workout: prefilled sets and suggestions), `WorkoutEditor` (exercises, sets, done / undone with the rest decision, suggestions), `SwapCandidates`, `WorkoutFinisher` (`FinishSummary`, `finish`). |
| `Sources/LiftCore/WeeklyReview/` | `WeeklyReview`: sets per muscle group, workouts done against the plan, cardio minutes, weight trend and stalled lifts of one week. |
| `Sources/LiftCore/Backup/` | `BackupDocument`, `BackupContents`, `BackupCoder`, `BackupDate`, `MergePlan`, `CSVWriter`, `SetsCSV`. Format: `docs/IMPORT_FORMAT.md`. |
| `Sources/LiftCore/Seed/` | `SeedData`: the exercise library, the example plan, stable identifiers, plate colours. |
| `Sources/LiftCore/PlateCalculator/` | `PlateCalculator`: plates per side for a target weight. |
| `Sources/LiftCore/DecodingSupport.swift` | Internal helpers for tolerant decoding and stable sorting. |
| `Sources/LiftCore/CivilDate.swift` | Internal Gregorian day arithmetic shared by `DayKey` and `BackupDate`. |

New modules get their own file or folder under `Sources/LiftCore/`. SwiftPM picks up new files by itself:
`Package.swift` does not need to change.

## Running the tests

Tests use Swift Testing (`import Testing`).

**Linux (Docker, Swift 6.2)**, from the repository root:

```sh
docker run --rm \
  -v "$PWD":/w \
  -v "$HOME/.cache/swiftbuild/<your-name>":/b \
  -w /w/Packages/LiftCore \
  swift:6.2 swift test --scratch-path /b
```

Use a scratch directory of your own, so that parallel builds never share one.

**macOS (Xcode 26 or a Swift 6 toolchain)**:

```sh
cd Packages/LiftCore
swift test
```

## Rules for code in this package

- Swift 6 language mode. Every public type is a `Sendable` value type and has doc comments.
- No hidden clock or calendar: functions take `now: Date` and `calendar: Calendar`. For the same reason the
  record initializers give `id` a default (`UUID()`) but **not** `updatedAt`: the caller passes it.
- Weights are kg and lengths cm. Unknown numeric values are `nil`, never `0`.

### Records and JSON

The records are the backup format, so their JSON shape is a contract (pinned by `RecordsTests`):

- Keys are the property names. `nil` optionals are left out of the JSON.
- Enums are written as their raw string. An unknown raw value never fails decoding: it becomes the enum's
  `unknownFallback` (`.other`, `.total`, `.working`, `.open`, `.weight`, `.kg`, `.hold`).
- A missing key (or an explicit `null`) takes the default documented on the property: `false`, `""`, `[]`,
  `0` for an order, `nil` for an optional. Only keys that identify a record or have no neutral value are
  required; each record's doc comment lists them. Unknown keys are ignored.
- A value of the wrong type (for example `"reps": "twelve"`) still throws: refusing a corrupt file is safer
  than silently dropping a logged value. The one exception is `WorkoutExerciseRecord.suggestion`, which
  becomes `nil` when unreadable, because it is advice and not logged data.
- `SuggestionReason` is written as a flat object with a stable `code`, for example
  `{"code":"missingSets","done":2,"planned":3}`; an unknown code decodes to `.unspecified`.

When you add a field to a record: add it to `CodingKeys`, decode it with `container.optional(_:)` or
`container.decode(_:or:)` (never `require`), give the initializer parameter a default, and extend the
key-list test and the missing-key test of that record.
