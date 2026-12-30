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
| `ExerciseRecord` | name, muscleGroup: MuscleGroup, equipment: Equipment, loadType: LoadType, repMin, repMax, stepKg, restSeconds, isFloorExercise, isArchived, isCustom, neverSuggest, machineSetting: String?, formNotes: String?, videoURL: String?. Computed `isNeverSuggested` = `neverSuggest` or the name rule `SeedData.isNeverSuggested(name:)`: this, not the stored flag alone, is what keeps an exercise out of suggestions. |
| `PlanRecord` | name, isActive, sortOrder, days: [PlanDayRecord], blockStartDate: Date?, blockLengthWeeks: Int?, deloadEveryWeeks: Int? |
| `PlanDayRecord` | name, weekday: Int? (1 = Sunday … 7 = Saturday, `Calendar` convention), colorHex: String, sortOrder, items: [PlanItemRecord] |
| `PlanItemRecord` | exerciseID, order, plannedSets, repMinOverride: Int?, repMaxOverride: Int?, restSecondsOverride: Int?, stepKgOverride: Double?, supersetGroup: Int? |
| `WorkoutRecord` | planDayID: UUID?, name, colorHex, startedAt, endedAt: Date?, status: WorkoutStatus (.open/.done), notes, notFeelingWell, isDeload, averageHeartRate: Double?, exercises: [WorkoutExerciseRecord], cardio: [CardioRecord] |
| `WorkoutExerciseRecord` | exerciseID, order, notes, machine: String?, plannedSets, repMin, repMax, restSeconds, stepKg (effective values captured when the workout started), supersetGroup: Int?, isFromPlan, suggestion: Suggestion?, suggestionAccepted: Bool?, sets: [SetRecord] |
| `SetRecord` | order, type: SetType, weightKg: Double?, reps: Int?, rir: Double?, completedAt: Date? (`isDone`) |
| `CardioRecord` | workoutID: UUID?, date, type: String (CardioType raw value or custom name), minutes: Double?, speedKmh: Double?, inclinePercent: Double?, notes |
| `BodyMeasurementRecord` | date, kind: MeasurementKind (.weight/.waist/.other; `.other` = a kind this version does not know, kept through a restore and used by no calculation), value, isApproximate, note |
| `DailyNutritionRecord` | dayKey: String ("yyyy-MM-dd", local day), steps: Int?, items: [NutritionItemRecord] |
| `NutritionItemRecord` | name, proteinGrams: Double?, calories: Double?, loggedAt |
| `SavedFoodRecord` | name, proteinGrams: Double?, calories: Double? |
| `GoalRecord` | startWeightKg: Double?, startDate: Date?, targetMinKg: Double?, targetMaxKg: Double?, targetDate: Date?, dailyProteinGrams: Double?, dailyCalories: Double?, dailySteps: Int?, weeklyCardioMinutes: Int? |

Enums (String raw values, `CaseIterable, Codable, Sendable`): `MuscleGroup` (chest, back, shoulders, sideDelts,
rearDelts, biceps, triceps, forearms, quads, hamstrings, glutes, calves, abs, other), `Equipment` (machine, cable,
dumbbell, barbell, kettlebell, bodyweight, smithMachine, band, other), `LoadType` (total, perHand, perLeg,
platesOnly, assistance), `SetType` (warmup, working, drop, failure), `WorkoutStatus`, `MeasurementKind`,
`CardioType` (walk, treadmill, bike, elliptical, stairs, rower, swim, other), `WeightUnit` (kg, lb).
Decoding unknown raw values must not crash a restore: decode to `.other`/sensible default. A measurement of an
unknown kind decodes to `.other` (a missing `kind` key to `.weight`); a workout with an unknown or missing
status decodes to `.done` when it has an `endedAt`, else `.open`; an exercise without the `neverSuggest` key
gets the name rule's answer.

### 3.2 Modules (one file or folder each; public API documented with doc comments)

Every module is a caseless `enum` used as a namespace (or a value type) in `Sources/LiftCore/`. The table names
the entry points; parameters and rules are in the doc comments. Status: all modules below are built and tested.

| Module (file or folder) | Responsibility and entry points |
|---|---|
| `Units` (`Units.swift`) | kg↔lb conversion (`pounds(fromKilograms:)`, `kilograms(fromPounds:)`, `convert(_:from:to:)`), `round(_:toStep:direction:)`, display rounding (`displayIncrement(for:purpose:)`, `displayValue(kilograms:in:purpose:)`, `kilograms(fromDisplayValue:in:)`; `WeightPurpose` .load/.body), weight equality with a tolerance (`isSameWeight`, `gramKey`). `WeightUnit` itself is in `Enums.swift`. |
| `RIR` (`RIR.swift`) | allowed values 0…4 in 0.5 steps (4 means "4+"); `normalized`, `stepped(up:)`/`stepped(down:)` for steppers; `display(_:)`: 2.5 → "2–3", 4 → "4+", nil → `""` (not recorded; never 0); `parse(_:)` → `.blank`/`.value`/`.invalid` for typed or imported text. |
| `E1RM` (`E1RM.swift`) | Epley estimate `w·(1+reps/30)`, reps==1 → w; `nil` for assistance exercises, reps > 15, reps < 1 or a weight that is not positive. `estimate(weightKg:reps:loadType:)`, `estimate(for:loadType:)`. |
| `Progression` (`Progression/`) | `ProgressionEngine.suggest(for:planDayID:history:before:notFeelingWell:isDeload:)` implements SPEC rules 1–6, 8, 9 and the lighter week for one `ProgressionTarget` (exercise id, load type, planned sets, rep range, step) → `Suggestion` (kind, weightKg?, repsLow?, repsHigh?, reason: `SuggestionReason` with the data for a localized one-line reason, alternativeWeightKg?, exceedsRecommendedIncreases, basedOnWorkoutID?, comparedSameDay). `suggestions(for:…:maxIncreases:)` does a whole workout including rule 7 and judges an exercise that is listed more than once block by block; `referenceSessions(for:planDayID:history:before:)` → `[SessionMatch?]` is the session each entry is compared with (rule 1, lighter weeks left out), the one the prefill reads too; `limitIncreases(_:max:)` / `limitIncreases(in:max:)` flag increases beyond two per workout (rule 7 counts entries). `assess(_:against:)` → `SessionAssessment` (the numbers behind a suggestion; `lowestRIR` is the lowest of every done working set, at any weight; a value that is not finite counts as missing). `increasedWeight` / `deloadWeight` always return finite weights. `SuggestionReason` cases: allSetsAtTop, repsBelowTop, lowRIR, missingRIR, missingSets, missingWeight, missingReps, increaseTooHard, noHistory, notFeelingWell, deloadWeek, unspecified (JSON: flat object with a stable `code`). |
| `PersonalRecords` (`PersonalRecords.swift`) | per exercise (`ExercisePersonalRecords`): heaviest weight, best reps at each weight, best e1RM. `records(of:loadType:in:before:)`, `allRecords(in:loadTypes:)`, `newRecords(in:history:loadTypes:)` → `[PersonalRecordEvent]`. Assistance exercises invert "heaviest" (least assistance) and have no e1RM. |
| `Volume` (`Volume.swift`) | set/exercise/workout volume (rule in DECISIONS) `volume(of:loadType:)`, `volume(of:loadTypes:)`; set counts by type `setCounts(of:doneOnly:)` → `SetCounts`. `LoadType.table(for:)` builds the `[exercise id: LoadType]` table that `Volume` and `PersonalRecords` take. |
| `History` (`History.swift`) | queries over `[WorkoutRecord]`: `sessions(of:in:before:)` → `[ExerciseSession]`, `lastSession(of:planDayID:in:before:includeDeloads:)` (same plan day first, else anywhere) → `SessionMatch`, `lastResult(…:includeDeloads:)` → `LastResult` (default: what was done last, lighter weeks included; `includeDeloads: false` is the session the engine and the prefill build on), `blocks(of:in:)` (one `ExerciseSession` per entry when an exercise is in a workout more than once), `series(of:loadType:in:)` → chart points (top weight, best and total reps at it, e1RM, volume per session; an unknown figure is `nil`, never 0), `setHistory(of:in:)`. `isOrderedBefore(_:_:)` is **the** chronological order of workouts (start, then end, then id) that every module sorts by; `chronological(_:before:)` lists done workouts in it. |
| `Session` (`Session/`) | The life of one workout as pure functions over `WorkoutRecord`; every function takes `now` (and an `idGenerator` where it creates records) and stamps `updatedAt` on what it changes. `WorkoutBuilder.start(planDay:exercises:history:now:notFeelingWell:isDeload:idGenerator:)` → an open workout: one entry per plan item with the effective rep range, rest, step and planned sets (item overrides win), the remembered machine setting, the suggestion (`ProgressionEngine`, rule 7 included) and sets prefilled from the suggestion (an increase within the recommended two, or a lighter week) or from set *i* of the last session (`ProgressionEngine.referenceSessions`, block by block for an exercise listed twice); an increase flagged `exceedsRecommendedIncreases` is shown but not prefilled until the lifter takes it with `applySuggestion`; RIR is never prefilled. `startEmpty(…)`, `repeatWorkout(past:…)`. `WorkoutEditor`: `addExercise` → `ExerciseAddition`, `swapExercise` → `ExerciseSwap?` (the old exercise stays with its done sets only when it has any), `removeExercise` / `restoreExercise` (undo puts the record back at its old place and renumbers so that `order` stays unique), `moveExercise` / `moveExercises(fromOffsets:toOffset:…)` / `reorderExercises`, `updateExercise`, `addSet` / `removeSet` / `restoreSet` / `updateSet`, `markSetDone` → `SetCompletion` (workout + `RestDecision`, superset rule) / `markSetUndone`, `applySuggestion` / `acceptAlternative`, `setNotFeelingWell` / `setDeload` (recompute every suggestion, also for an exercise missing from the library passed in; they move untouched sets only to conservative values and never write an increase). `SwapCandidates.candidates(forExercise:in:exercises:history:)` → `[SwapCandidate]` (same muscle group first; never archived, `isNeverSuggested` (flag or name), already in the workout, or floor exercises when not feeling well; each with the `LastResult` its prefill would use, lighter weeks left out) and `floorExercises(in:exercises:history:)` → `[FloorExerciseAlternatives]`. `WorkoutFinisher.summary(of:exercises:history:now:)` → `FinishSummary` (duration, done sets by type, volume, new records, sets that will be dropped, exercises without done sets); `finish(_:now:)` → `FinishResult` (the done workout without sets that are not done and without exercises left empty, machine settings to remember per exercise). Editing a done workout uses the same functions. Choices: `docs/decisions/session.md`. |
| `RestTimer` (`RestTimer/`) | `RestTimerState` value type (`Codable`): end-date based, `start(duration:now:…)`, `extend(by:now:)` (+30 s default; a timer that runs again is no longer `wasSkipped`), `skip(now:)`, `remaining(at:)`, `isFinished(at:)`, `isRunning(at:)`, `progress(at:)`. `RestTimerRules.decision(afterCompletingSet:in:)` → `RestDecision` (.start(seconds:) / .continueSuperset(nextWorkoutExerciseID:) / .noRest): the superset rule (rest starts after the last exercise of the group round); `timer(afterCompletingSet:in:exerciseName:now:)` builds the state. |
| `Schedule` (`Schedule/`) | `DayKey` ("yyyy-MM-dd" local day, always Gregorian, DST-safe day arithmetic) and `CalendarWeek` (configurable first weekday, default Sunday). `Schedule.today(plan:workouts:now:calendar:firstWeekday:)` → `TodaySchedule` (kind: workoutDue/workoutDone/restDay, week status per plan day as `PlanDayStatus` open/inProgress/done, due today, `next: UpcomingWorkout?`, `block: BlockStatus?`); also `weekStatus`, `dueToday`, `nextWorkout`, `workouts(_:in:calendar:)`, `workouts(_:on:calendar:)`, `day(of:calendar:)` (a workout's day = local day of `startedAt`, midnight-crossing safe). Training blocks: `blockStatus(plan:now:calendar:firstWeekday:)`, `isDeloadWeek(…)`. |
| `Trend` (`Trend/`) | body weight: `dailyWeights(_:calendar:)`, 7-day rolling averages `rollingAverages(…)` → `[WeightTrendPoint]`, `weightSummary(measurements:goal:now:calendar:)` → `WeightTrendSummary` (current weekly rate from averages only = change between the two 7-day averages divided by the distance between the mean weigh-in days of the two windows, × 7; needed rate to reach the goal range by the goal date, `nil` like `kgToGoal` until the current window has 2 days with data; weigh-ins that are not positive finite numbers are left out; `TrendJudgement` onTrack/fasterThanNeeded/slowerThanNeeded/inRange/insufficientData with a `TrendInsufficiency` saying what is missing). Waist: `waistSummary(measurements:now:calendar:)` → `WaistSummary` (weekly due check). Approximate values are included in averages but flagged. |
| `Backup` (`Backup/`) | `BackupDocument` (schemaVersion, exportedAt, appVersion, `contents: BackupContents` = all record arrays + settings snapshot). `BackupCoder.encode`/`decode` (typed `BackupError`): byte-stable pretty JSON written by LiftCore's own writer, keys sorted, dates ISO 8601 UTC with fractional seconds (`BackupDate`), canonical order (`canonicalized()`). `SetsCSV` + `CSVWriter`: CSV export of sets (RFC 4180 quoting, optional BOM). `MergePlan.make(document:existing:)` = diff of a document against existing records by UUID + `updatedAt` → `MergeSummary` (per `MergeEntity`: new / updated / unchanged / skippedLocalNewer / removed), `upserts: BackupContents`, `deletedStandaloneCardioIDs`, plus `deactivatedPlanIDs` and `closedWorkoutIDs`: after a merge at most one plan is active and at most one workout is open, and the records changed for that are among the upserts; `applying(to:)` is the reference for applying it. Restoring the same file twice yields zero changes. File format: `docs/IMPORT_FORMAT.md`. |
| `Seed` (`Seed/`) | `SeedData.exerciseLibrary(updatedAt:)`: exactly the SPEC exercises (20 of the exercise table + 16 swap alternatives = 36), stable hard-coded UUIDs (`SeedData.ExerciseID`, `SeedData.PlanID`). `SeedData.examplePlan(isActive:sortOrder:updatedAt:)` (4 days, colours, weekdays, 26 items). `emptyPlan(…)` and `newPlanDay(…)` for "build my own"; `exercisesMissing(from:updatedAt:)` for seeding again; every seed function defaults `updatedAt` to `SeedData.seedUpdatedAt` (1970-01-01, older than any edit) and first launch must use that default, so that a restore over a freshly seeded install lets the backup's edited seed records win; plate-colour palette (`defaultPlateColors`, `nextPlateColor(avoiding:)`); `isNeverSuggested(name:)` (deadlift / hip abduction / hip adduction by name, English and Hebrew spellings, `RDL`/`SLDL` as whole words). Reverse Crunch `isFloorExercise = true`. No deadlifts/hip abduction/adduction. |
| `PlateCalculator` (`PlateCalculator/`) | `calculate(target:barWeight:plates:)` / `calculate(target:unit:barWeight:plates:)` / `platesOnly(target:plates:)` → `PlateResult` (`exact`, closest achievable `below` / `above`, `closest`), each a `PlateLoad` (plates per side, heaviest first). `PlateStock` = plate weight + available pairs (nil = unlimited). Fewest plates, exact with limited pairs. Unit-agnostic; standard kg and lb bar and plate sets. |
| `Nutrition` (`Nutrition/`) | `daySummary(…)` / `today(records:goal:now:calendar:)` → `NutritionDaySummary` (protein, calories, steps as `NutritionProgress`: total vs target, remaining); `averages(records:from:through:)`, `weekAverages`, `lastSevenDaysAverages` → `NutritionAverages`. Negative protein, calories or steps count as not recorded; duplicate items are resolved the same way whatever the order of the records. |
| `WeeklyReview` (`WeeklyReview/`) | `WeeklyReview.review(plan:workouts:exercises:cardio:measurements:goal:now:calendar:firstWeekday:)` (the week of `now`) and `review(week:…)` (any `CalendarWeek`) → `WeeklyReviewSummary`: done working sets per muscle group (`[MuscleGroupSets]`, all groups listed), done workouts and plan days done / still open, `WeeklyCardio` (minutes vs `GoalRecord.weeklyCardioMinutes`), the weight trend (`Trend.weightSummary`, read on the week's last day for a past week) and `[StalledLift]`: exercises whose last 3 sessions (lighter weeks left out) show no better top weight, best or total reps at that weight or e1RM (assistance inverted), trained in the last 4 weeks; fewer than 3 sessions is never stalled. The parts are callable alone: `setsPerMuscleGroup`, `cardio`, `stalledLifts`, `isStalled`, `isImprovement`. |
| `Formatting` (`Formatting.swift`) | locale-independent helpers: `number`, `weight` ("42.5", "40"; unknown → `blank` "–"), `duration` "1:05:30", `repRange` "10–12", `lastResult(_:in:)` "40 × 12, 12, 11". `rangeSeparator` is the one en dash for ranges (RIR uses it too). No unit names: the app localizes them. |

Internal helpers shared by modules: `DecodingSupport.swift` (tolerant decoding, `stableSorted`) and `CivilDate.swift`
(proleptic-Gregorian day arithmetic used by `DayKey` and `BackupDate`). Use these instead of writing a second copy.

Conventions across modules: functions take `now: Date` / `calendar: Calendar` / `firstWeekday: Int` explicitly;
history parameters accept workouts in any order and use only finished ones unless stated; a per-exercise function
takes the exercise's `loadType`, a per-workout function takes `loadTypes: [UUID: LoadType]`.

## 4. LiftData (SwiftData)

- `@Model` classes: `Exercise`, `Plan`, `PlanDay`, `PlanItem`, `Workout`, `WorkoutExercise`, `WorkoutSet`,
  `CardioEntry`, `BodyMeasurement`, `DailyNutrition`, `NutritionItem`, `SavedFood`, `Goal`.
- **CloudKit-compatible from v1:** no `@Attribute(.unique)`; every stored property has a default value or is optional;
  every relationship is optional and has an explicit inverse; delete rules `.cascade` (parent→children) or `.nullify`;
  enums are stored as raw `String` (`loadTypeRaw`) with a typed computed accessor. Each model has `uuid: UUID` and
  `updatedAt: Date`. A `touch()` helper sets `updatedAt`. Adding, removing or moving a child (a set, a workout
  exercise, a plan day, a plan item, a nutrition item, cardio inside a workout) must also `touch()` its **parent**:
  `MergePlan` decides which children a restore keeps from the parent's `updatedAt`.
- `Workout` keeps `name` and `colorHex` copies so history survives plan edits. `WorkoutExercise` keeps the effective
  rep range/rest/step/planned sets. `Exercise` is archived (never deleted) when it has history.
- Each model exposes `var record: XRecord` and `func apply(_ record: XRecord)`; `RecordStore` upserts by `uuid`.
- `AppSchema` (`VersionedSchema` V1 + `SchemaMigrationPlan`), `ModelContainerFactory.make(inMemory:cloudSync:)`:
  store file lives in the App Group container (`AppGroup.identifier` read from Info.plist key `AppGroupIdentifier`),
  falling back to Application Support when the group is unavailable; CloudKit `.private` only when the Info.plist
  flag `ICloudEnabled` is true, otherwise `.none`.
- `Stores` (thin, `@MainActor`, take a `ModelContext`): `WorkoutStore` (start/resume/finish/delete/repeat, set edits,
  save-on-every-change), `PlanStore`, `ExerciseStore`, `BodyStore`, `NutritionStore`, `BackupStore`
  (export document, apply merge plan: write `upserts`, which include the plans in `deactivatedPlanIDs` and the workouts in `closedWorkoutIDs`), `SeedStore` (install library/example plan once, with the seed functions' default `updatedAt` = `SeedData.seedUpdatedAt`, never "now": see `docs/decisions/seedtools.md`). Stores build LiftCore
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
