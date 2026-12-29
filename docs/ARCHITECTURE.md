# NextSet architecture (binding contract for all contributors)

Read `docs/SPEC.md` (product) and `docs/DECISIONS.md` (choices) first. This file fixes module boundaries, names
and rules so that work done in parallel fits together. If you must deviate, change this file in the same commit
and add a DECISIONS entry.

## 1. Repository layout

```
project.yml                 XcodeGen spec: source of truth for NextSet.xcodeproj (generated, not hand-edited)
Config/                     xcconfig files (bundle id prefix, team, iCloud switch), entitlements, Info.plist files
Packages/LiftCore/          Pure Swift, Foundation only, NO UI/SwiftData. Builds on Linux + Apple. All logic.
Packages/LiftData/          SwiftData @Model classes, ModelContainer factory, record mapping, stores. Apple only.
App/NextSet/                iOS app (SwiftUI)
  App/                      entry point, root tabs, routing, app state
  DesignSystem/             colours, typography, shared components
  Features/<Feature>/       one folder per feature (Today, Workout, RestTimer, Plan, Library, History,
                            Progress, Body, Settings, Onboarding, Backup, Nutrition, Review, Tools, Photos)
  Services/                 rest timer controller, notifications, haptics, health, live activity, watch link
  Intents/                  App Intents + Shortcuts
  Resources/                Assets.xcassets, Localizable.xcstrings, InfoPlist.xcstrings
App/Shared/                 sources compiled into app AND widget extension (ActivityAttributes, timer intents)
App/NextSetWidgets/         WidgetKit extension: widgets + Live Activity UI
App/NextSetWatch/           watchOS app (Release 3)
Tests/NextSetTests/         unit tests that need Apple frameworks (SwiftData mapping, stores)
Tests/NextSetUITests/       XCUITest flows + screenshots
.github/workflows/          CI
docs/                       spec, decisions, architecture, import format
```

XcodeGen globs these folders, so **adding a Swift file never requires editing project.yml**.

## 2. Language and tooling rules

- Swift 6 language mode, strict concurrency. iOS 26.0 minimum (watchOS 26.0). No third-party dependencies.
- LiftCore: every public type is `Sendable`, value types only, no global mutable state, no `Date()`/`Calendar.current`
  hidden inside logic: callers pass `now: Date` and `calendar: Calendar` so tests are deterministic.
- Tests in LiftCore use **Swift Testing** (`import Testing`, `@Test`, `#expect`). Run on Linux with:
  `docker run --rm -v "$PWD":/w -w /w/Packages/LiftCore swift:6.2 swift test --scratch-path /tmp/build`
  (use your own worktree path; never share a `.build` directory between agents).
- App code cannot be compiled on Linux. Before committing app/LiftData Swift, at least syntax-check it:
  `docker run --rm -v "$PWD":/w -w /w swift:6.2 swiftc -parse <files…>` . Real compilation happens in CI (macOS).
- UI: SwiftUI only, `@Observable` (Observation), `NavigationStack`, SwiftData `@Query` for lists. No UIKit unless an
  API has no SwiftUI equivalent (then wrap it in `Services/`).
- All user-facing strings are localized through the String Catalog with **English text as the key**
  (`Text("Start workout")`, `String(localized: "…")`). Never concatenate translated fragments; use interpolation.
  Exercise names are data and are shown as entered (not localized). Add a `comment:` when the English is ambiguous.
- RTL: use leading/trailing, never left/right; numbers with units render LTR (`.environment(\.layoutDirection, …)` only
  where digits+unit pairs need it); SF Symbols that imply direction must flip.
- Accessibility: every control ≥ 44×44 pt, has a VoiceOver label/value, supports Dynamic Type up to AX5
  (`ViewThatFits`/vertical fallbacks), honours Reduce Motion. State is never colour-only: pair with icon or text.
- Never lose data: every edit to a set/workout is written to SwiftData and saved immediately (`try context.save()`),
  no "Save" buttons for logging. Deletes go through the undo service (section 6).
- Never invent data: unknown numeric values are `nil` and shown blank ("–"), never `0`.

## 3. LiftCore (pure logic)

### 3.1 Records (canonical value types, all `Codable, Hashable, Sendable, Identifiable`)
Every record has `id: UUID` and `updatedAt: Date`. Weights are kg, lengths cm. These records are used for
logic input, JSON backup, and phone↔watch transfer. File: `Sources/LiftCore/Records.swift`.

| Type | Fields (besides id, updatedAt) |
|---|---|
| `ExerciseRecord` | name, muscleGroup: MuscleGroup, equipment: Equipment, loadType: LoadType, repMin, repMax, stepKg, restSeconds, isFloorExercise, isArchived, isCustom, neverSuggest, machineSetting: String?, formNotes: String?, videoURL: String? |
| `PlanRecord` | name, isActive, sortOrder, days: [PlanDayRecord], blockStartDate: Date?, blockLengthWeeks: Int?, deloadEveryWeeks: Int? |
| `PlanDayRecord` | name, weekday: Int? (1 = Sunday … 7 = Saturday, `Calendar` convention), colorHex: String, sortOrder, items: [PlanItemRecord] |
| `PlanItemRecord` | exerciseID, order, plannedSets, repMinOverride: Int?, repMaxOverride: Int?, restSecondsOverride: Int?, stepKgOverride: Double?, supersetGroup: Int? |
| `WorkoutRecord` | planDayID: UUID?, name, colorHex, startedAt, endedAt: Date?, status: WorkoutStatus (.open/.done), notes, notFeelingWell, isDeload, averageHeartRate: Double?, exercises: [WorkoutExerciseRecord], cardio: [CardioRecord] |
| `WorkoutExerciseRecord` | exerciseID, order, notes, machine: String?, plannedSets, repMin, repMax, restSeconds, stepKg (effective values captured when the workout started), supersetGroup: Int?, isFromPlan, suggestion: Suggestion?, suggestionAccepted: Bool?, sets: [SetRecord] |
| `SetRecord` | order, type: SetType, weightKg: Double?, reps: Int?, rir: Double?, completedAt: Date? (`isDone`) |
| `CardioRecord` | workoutID: UUID?, date, type: String (CardioType raw value or custom name), minutes: Double?, speedKmh: Double?, inclinePercent: Double?, notes |
| `BodyMeasurementRecord` | date, kind: MeasurementKind (.weight/.waist), value, isApproximate, note |
| `DailyNutritionRecord` | dayKey: String ("yyyy-MM-dd", local day), steps: Int?, items: [NutritionItemRecord] |
| `NutritionItemRecord` | name, proteinGrams: Double?, calories: Double?, loggedAt |
| `SavedFoodRecord` | name, proteinGrams: Double?, calories: Double? |
| `GoalRecord` | startWeightKg: Double?, startDate: Date?, targetMinKg: Double?, targetMaxKg: Double?, targetDate: Date?, dailyProteinGrams: Double?, dailyCalories: Double?, dailySteps: Int?, weeklyCardioMinutes: Int? |

Enums (String raw values, `CaseIterable, Codable, Sendable`): `MuscleGroup` (chest, back, shoulders, sideDelts,
rearDelts, biceps, triceps, forearms, quads, hamstrings, glutes, calves, abs, other), `Equipment` (machine, cable,
dumbbell, barbell, kettlebell, bodyweight, smithMachine, band, other), `LoadType` (total, perHand, perLeg,
platesOnly, assistance), `SetType` (warmup, working, drop, failure), `WorkoutStatus`, `MeasurementKind`,
`CardioType` (walk, treadmill, bike, elliptical, stairs, rower, swim, other), `WeightUnit` (kg, lb).
Decoding unknown raw values must not crash a restore: decode to `.other`/sensible default.

### 3.2 Modules (one file or folder each; public API documented with doc comments)

| Module | Responsibility |
|---|---|
| `Units` | kg↔lb conversion, rounding to a step, display rounding rules, `WeightUnit`. |
| `RIR` | allowed values 0…4 in 0.5 steps (4 means "4+"), display tokens: 2.5 → range "2–3", 4 → "4+", nil → blank. |
| `E1RM` | Epley estimate `w·(1+reps/30)`, reps==1 → w; not defined for assistance or reps > 15 (returns nil). |
| `Progression` | `ProgressionEngine.suggest(...)` implementing SPEC rules 1–9 → `Suggestion` (weightKg?, repsLow?, repsHigh?, kind, reason: SuggestionReason with data for a localized one-line reason, alternativeWeightKg?, basedOnWorkoutID?, comparedSameDay). `ProgressionEngine.limitIncreases(_:max:)` flags increases beyond two per workout (rule 7). |
| `Records` (PRs) | per exercise: heaviest weight, best reps at each weight, best e1RM; `newRecords(in workout:, history:)`. Assistance exercises invert "heaviest". |
| `Volume` | set/exercise/workout volume (rule in DECISIONS), set counts by type. |
| `History` | queries over `[WorkoutRecord]`: last session of an exercise (same plan day first, else anywhere), per-exercise series for charts (top weight, e1RM, volume per session). |
| `Session` | workout construction from a plan day (`WorkoutBuilder.start(...)` prefilled from last time + suggestions), repeat a past workout, swap candidates ordered (same muscle group first, never `neverSuggest`, no floor exercises when not feeling well) with last result, `FinishSummary` (duration, done sets, volume, new records, count of unsaved sets), strip not-done sets on finish. |
| `RestTimer` | `RestTimerState` value type: endDate based, start/extend(+30)/skip/remaining(at:)/isFinished(at:); superset rule (rest starts after the last exercise of the group round). |
| `Schedule` | week math with configurable first weekday (default Sunday): workout due today, next workout, week status per plan day (done/open), workout's day = local day of `startedAt` (midnight-crossing safe), DST-safe day keys. Training blocks/deload week computation (Release 3). |
| `Trend` | body weight: 7-day rolling average series, current weekly rate (from averages only), needed rate to reach goal range by goal date, `TrendJudgement`; waist weekly due check. Approximate values are included in averages but flagged. |
| `Backup` | `BackupDocument` (schemaVersion, exportedAt, appVersion, all record arrays, settings snapshot) JSON encode/decode (ISO-8601 dates, sorted keys, stable output); CSV export of sets (RFC 4180 quoting); `MergePlan` = diff of a document against existing records by UUID + updatedAt → counts new/updated/unchanged/older-skipped per entity (the confirm summary) and the list of upserts. Restoring the same file twice yields zero changes. |
| `Seed` | `SeedData.exerciseLibrary` (exactly the SPEC exercises + alternatives, stable hard-coded UUIDs) and `SeedData.examplePlan` (4 days, colours, weekdays). Reverse Crunch `isFloorExercise = true`. No deadlifts/hip abduction/adduction. |
| `PlateCalculator` | bar weight + available plate pairs → plates per side for a target, closest achievable below/above. kg and lb sets. |
| `Nutrition` | daily totals vs targets, remaining, weekly averages. |
| `WeeklyReview` | sets per muscle group, workouts done vs planned, cardio minutes vs target, weight trend, stalled lifts (no top-weight/e1RM/rep improvement across the last 3 sessions). |
| `Formatting` | locale-independent helpers: weight to string with unit rounding ("42.5", "40"), duration "1:05:30", reps range "10–12". |

## 4. LiftData (SwiftData)

- `@Model` classes: `Exercise`, `Plan`, `PlanDay`, `PlanItem`, `Workout`, `WorkoutExercise`, `WorkoutSet`,
  `CardioEntry`, `BodyMeasurement`, `DailyNutrition`, `NutritionItem`, `SavedFood`, `Goal`.
- **CloudKit-compatible from v1:** no `@Attribute(.unique)`; every stored property has a default value or is optional;
  every relationship is optional and has an explicit inverse; delete rules `.cascade` (parent→children) or `.nullify`;
  enums are stored as raw `String` (`loadTypeRaw`) with a typed computed accessor. Each model has `uuid: UUID` and
  `updatedAt: Date`. A `touch()` helper sets `updatedAt`.
- `Workout` keeps `name` and `colorHex` copies so history survives plan edits. `WorkoutExercise` keeps the effective
  rep range/rest/step/planned sets. `Exercise` is archived (never deleted) when it has history.
- Each model exposes `var record: XRecord` and `func apply(_ record: XRecord)`; `RecordStore` upserts by `uuid`.
- `AppSchema` (`VersionedSchema` V1 + `SchemaMigrationPlan`), `ModelContainerFactory.make(inMemory:cloudSync:)`:
  store file lives in the App Group container (`AppGroup.identifier` read from Info.plist key `AppGroupIdentifier`),
  falling back to Application Support when the group is unavailable; CloudKit `.private` only when the Info.plist
  flag `ICloudEnabled` is true, otherwise `.none`.
- `Stores` (thin, `@MainActor`, take a `ModelContext`): `WorkoutStore` (start/resume/finish/delete/repeat, set edits,
  save-on-every-change), `PlanStore`, `ExerciseStore`, `BodyStore`, `NutritionStore`, `BackupStore`
  (export document, apply merge plan), `SeedStore` (install library/example plan once). Stores build LiftCore
  records and call LiftCore for every decision; they contain no business rules themselves.
- `SharedSettings`: App Group `UserDefaults` wrapper (unit, first weekday, timer sound, onboarding done, not-feeling-well, etc.).

## 5. App structure

- Tabs: **Today**, **History**, **Progress** (exercise progress + records), **Body**, **More** (Plan, Library, Tools, Settings, Backup…).
  Release 2 adds Nutrition (inside Body/More as designed by the feature owner) and Weekly review.
- An open workout is global: `ActiveWorkoutCoordinator` finds the single `.open` workout at launch (crash recovery)
  and presents the logging screen; a persistent mini-bar on every tab returns to it.
- Design system (`DesignSystem/`): `Theme` (semantic colours, light/dark), `PlateColor` (workout colours from the
  spec, with accessible foreground), type scale built on Dynamic Type text styles, components (`PrimaryButton`,
  `StatTile`, `SetRowField`, `Chip`, `EmptyState`, `UndoToast`, `WeightText`). Liquid Glass is used via standard
  iOS 26 system components only (tab bar, toolbars, sheets); no custom glass effects on content.
- Logging screen rules: weight and reps are the largest text; one tap on the done mark logs a set that matches the
  prefill; steppers move by the exercise's step; primary controls sit in the lower two thirds of the screen.

## 6. Cross-cutting services

- **Undo:** `UndoService` keeps the last deleted object(s) as LiftCore records and shows `UndoToast` (≥ 5 s, VoiceOver
  announcement); undo re-inserts the records with the same UUIDs. Every delete in the app goes through it.
- **Rest timer:** `RestTimerController` owns a `RestTimerState` persisted in `SharedSettings` (end date, never a
  countdown). On start/extend/skip it (1) schedules/replaces a local notification at the end date (sound + default
  haptics), (2) starts/updates/ends the Live Activity (`RestTimerAttributes` in `App/Shared`), whose buttons run
  `LiveActivityIntent`s (+30 s, Skip) that mutate the shared state and reschedule. In-app finish plays a haptic.
- **Notifications:** one `NotificationService`; permission requested the first time a timer starts.
- **Health (R2):** `HealthService`, each permission requested when first needed.
- **Config:** `Config/Shared.xcconfig`: `BUNDLE_ID_PREFIX`, `DEVELOPMENT_TEAM`, `ICLOUD_ENABLED`. Entitlements:
  `NextSet.entitlements` (App Group, HealthKit) and `NextSet-iCloud.entitlements` (adds CloudKit).

## 7. Testing

- LiftCore: exhaustive unit tests on Linux and macOS (every progression rule, blank RIR, missing sets, assistance,
  first-ever exercise; averages, trend, records, units; backup round trip + double import; midnight crossing and
  Israel DST with `TimeZone(identifier: "Asia/Jerusalem")`).
- `Tests/NextSetTests`: SwiftData mapping round trips (model → record → model), stores (start/finish/resume, undo),
  backup export → wipe → restore equality, in-memory containers.
- `Tests/NextSetUITests`: log a workout, swap an exercise, force-quit and resume, plus screenshot tours in
  he/en × light/dark × large text. Launch arguments: `-uiTesting` (in-memory or temp store, seeded example plan),
  `-AppleLanguages (he)`, `-AppleLocale he_IL`.

## 8. Git workflow for parallel agents

- `main` must stay consistent. Work in your own worktree/branch when told to; touch only the files you own.
- Small commits with clear messages. Never commit build output (`.build/`, `DerivedData/`, `*.xcodeproj`).
