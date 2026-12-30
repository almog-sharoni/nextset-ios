# NextSet architecture (binding contract for all contributors)

Read `docs/SPEC.md` (product), `docs/DECISIONS.md` (choices) and `docs/DESIGN.md` (the UI design contract:
screens, components, tokens, wording) first. This file fixes module boundaries, names and rules so that work
done in parallel fits together. If you must deviate, change this file in the same commit and write a decision
(`docs/decisions/<your name>.md`). The day-to-day commands are in `docs/CONTRIBUTING.md`.

Every section says what is **built** and what is still the **plan** for the feature work. Names in a "plan"
paragraph are the agreed names: use them when you build the thing.

| Document | What it answers |
|---|---|
| `docs/SPEC.md` | What the product does (owner's text). |
| `docs/DESIGN.md` | What every screen looks like and contains; design tokens and components; RTL and accessibility rules. Wins over this file for anything the user sees (D-224). |
| `docs/ARCHITECTURE.md` | Where code lives, what it is called, how the parts talk. |
| `docs/DECISIONS.md` | Why: every choice made where the spec is silent, numbered `D-nnn`. |
| `docs/CONTRIBUTING.md` | The engineer cheat sheet: worktree, tests, CI, screenshots, commits. |
| `docs/CI.md` | CI jobs, scripts and UI-test helpers in detail. |
| `docs/IMPORT_FORMAT.md` | The JSON backup format and the CSV export. |
| `docs/INSTALL.md` | Installing on an iPhone with Xcode. |

## 1. Repository layout

```
project.yml                 XcodeGen spec: source of truth for NextSet.xcodeproj (generated, not in git)
Config/                     Shared.xcconfig (bundle id prefix, team, iCloud switch, version; reads the optional,
                            git-ignored Local.xcconfig), three entitlements files, two Info.plist files
Packages/LiftCore/          Pure Swift, Foundation only, NO UI/SwiftData. Builds on Linux + Apple. All logic.
Packages/LiftData/          SwiftData @Model classes, ModelContainer factory, record mapping, stores, shared
                            settings. Apple only. Its tests are in Tests/NextSetTests (LiftData*.swift).
App/NextSet/                iOS app (SwiftUI)
  App/                      entry point (NextSetApp), root tabs (RootTabView, AppTab), LaunchEnvironment
  Features/<Feature>/       one folder per feature. Built: Placeholder. Plan: Today, Workout, RestTimer, Plan,
                            Library, History, Progress, Body, Settings, Onboarding, Backup, Nutrition, Review,
                            Tools, Photos
  Resources/                Assets.xcassets (AccentColor, AppIcon), Localizable.xcstrings, InfoPlist.xcstrings
  DesignSystem/             plan: colours, typography, shared components (docs/DESIGN.md section 2)
  Services/                 plan: rest timer controller, notifications, haptics, health, live activity, watch link
  Intents/                  plan: App Intents + Shortcuts
App/Shared/                 sources compiled into app AND widget extension. Built: SharedConstants.swift
                            (AppGroup, AppConfiguration, InfoPlistValue). Plan: ActivityAttributes, timer intents
App/NextSetWidgets/         WidgetKit extension. Built: bundle + one placeholder widget. Plan: widgets, Live Activity UI
App/NextSetWatch/           plan: watchOS app (Release 3; the target is a comment block in project.yml)
Tests/NextSetTests/         unit tests that need Apple frameworks, hosted by the app (Swift Testing)
Tests/NextSetUITests/       XCUITest flows + screenshots; Support/ has the helpers
.github/workflows/ci.yml    CI: core-linux, ios, ui-tests (section 9)
scripts/                    parse-check.sh, ci-wait.sh, ci-screenshots.sh and the scripts CI runs (section 9)
docs/                       the documents listed above; docs/decisions/ takes new decision files
```

XcodeGen globs `App/NextSet`, `App/Shared`, `App/NextSetWidgets`, `Tests/NextSetTests` and `Tests/NextSetUITests`,
so **adding a Swift file never requires editing project.yml**. Targets: `NextSet` (app, iPhone only),
`NextSetWidgets` (embedded extension), `NextSetTests` (hosted by the app; takes LiftCore and LiftData from the app
binary, D-168), `NextSetUITests`. Schemes: `NextSet` (build, run, unit tests) and `NextSetUITests`.

## 2. Language and tooling rules

- Swift 6 language mode, strict concurrency. iOS 26.0 minimum (watchOS 26.0). No third-party dependencies.
- LiftCore: every public type is `Sendable`, value types only, no global mutable state, no `Date()`/`Calendar.current`
  hidden inside logic: callers pass `now: Date` and `calendar: Calendar` so tests are deterministic.
- Tests in LiftCore and in `Tests/NextSetTests` use **Swift Testing** (`import Testing`, `@Test`, `#expect`);
  `Tests/NextSetUITests` uses XCTest. LiftCore runs on Linux with:
  `docker run --rm -v "$PWD":/w -v "$HOME/.cache/swiftbuild/<you>":/b -w /w/Packages/LiftCore swift:6.2 swift test --scratch-path /b`
  (use your own worktree path and your own build folder; never share a build folder between engineers).
- App, widget and LiftData code cannot be compiled on Linux. Before every push run `scripts/parse-check.sh`
  (syntax of `App/`, `Tests/`, `Packages/LiftData`, plus the String Catalogs, asset catalog JSON and property
  lists). Real compilation happens in CI on macOS (section 9). Because nothing is compiled locally, read the
  declaration of every API you call instead of guessing its signature.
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
| `Session` (`Session/`) | The life of one workout as pure functions over `WorkoutRecord`; every function takes `now` (and an `idGenerator` where it creates records) and stamps `updatedAt` on what it changes. `WorkoutBuilder.start(planDay:exercises:history:now:notFeelingWell:isDeload:idGenerator:)` → an open workout: one entry per plan item with the effective rep range, rest, step and planned sets (item overrides win), the remembered machine setting, the suggestion (`ProgressionEngine`, rule 7 included) and sets prefilled from the suggestion (an increase within the recommended two, or a lighter week) or from set *i* of the last session (`ProgressionEngine.referenceSessions`, block by block for an exercise listed twice); an increase flagged `exceedsRecommendedIncreases` is shown but not prefilled until the lifter takes it with `applySuggestion`; RIR is never prefilled. `startEmpty(…)`, `repeatWorkout(past:…)`. `WorkoutEditor`: `addExercise` → `ExerciseAddition`, `swapExercise` → `ExerciseSwap?` (the old exercise stays with its done sets only when it has any), `removeExercise` / `restoreExercise` (undo puts the record back at its old place and renumbers so that `order` stays unique), `moveExercise` / `moveExercises(fromOffsets:toOffset:…)` / `reorderExercises`, `updateExercise`, `addSet` / `removeSet` / `restoreSet` / `updateSet`, `markSetDone` → `SetCompletion` (workout + `RestDecision`, superset rule) / `markSetUndone`, `applySuggestion` / `acceptAlternative`, `setNotFeelingWell` / `setDeload` (recompute every suggestion, also for an exercise missing from the library passed in; they move untouched sets only to conservative values and never write an increase). `SwapCandidates.candidates(forExercise:in:exercises:history:)` → `[SwapCandidate]` (same muscle group first; never archived, `isNeverSuggested` (flag or name), already in the workout, or floor exercises when not feeling well; each with the `LastResult` its prefill would use, lighter weeks left out) and `floorExercises(in:exercises:history:)` → `[FloorExerciseAlternatives]`. `WorkoutFinisher.summary(of:exercises:history:now:)` → `FinishSummary` (duration, done sets by type, volume, new records, sets that will be dropped, exercises without done sets); `finish(_:now:)` → `FinishResult` (the done workout without sets that are not done and without exercises left empty, machine settings to remember per exercise). Editing a done workout uses the same functions. Choices: `docs/DECISIONS.md` D-136 to D-162 and D-197 to D-208. |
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

Built and tested (in CI only: SwiftData does not exist on Linux). Decisions: D-178 to D-196 and D-222.
`Packages/LiftData/README.md` has a short tour.

- `@Model` classes (`Models/`, 13, top-level types, `public init()`): `Exercise`, `Plan`, `PlanDay`, `PlanItem`,
  `Workout`, `WorkoutExercise`, `WorkoutSet`, `CardioEntry`, `BodyMeasurement`, `DailyNutrition`, `NutritionItem`,
  `SavedFood`, `Goal`.
- **CloudKit-compatible from v1:** no `@Attribute(.unique)` (`uuid` is indexed, not unique; every lookup goes by
  `uuid`); every stored property has a default value or is optional; every relationship is optional and has an
  explicit inverse, declared once on the parent side; delete rules `.cascade` (parent→children) or `.nullify`
  (the links to `Exercise` and `PlanDay`); enums are stored as raw `String` (`loadTypeRaw`, `statusRaw`,
  `typeRaw`, `kindRaw`, …) with a typed computed accessor that reads unknown text as LiftCore decodes it
  (an unknown workout status is `.done` when the workout has an end time, an unknown measurement kind is `.other`).
  `Tests/NextSetTests/LiftDataSchemaTests.swift` checks these rules against the compiled schema.
- Each model has `uuid: UUID` and `updatedAt: Date`. References to an exercise or a plan day are stored twice:
  the UUID field (`exerciseID`, `planDayID`: the truth for records and backups) and an optional link for
  navigation, set by `setExercise(_:)` / `setPlanDay(_:)` and repaired by `RecordStore.relinkReferences()`.
- `Workout` keeps `name` and `colorHex` copies so history survives plan edits. `WorkoutExercise` keeps the effective
  rep range/rest/step/planned sets and the shown suggestion (`suggestion: Suggestion?`, stored as JSON in
  `suggestionData`). `Exercise` is archived (never deleted) when it has history.
- **Mapping** (`Mapping/`, protocol `RecordBacked` in `Models/RecordBacked.swift`): each model has
  `var record: XRecord`, `func apply(_ record: XRecord, context: ModelContext) throws`,
  `static func predicate(uuid:)`, `static func insert(_:into:)` and `touch(at:)` (sets `updatedAt`).
  `apply` writes the record as given, `updatedAt` included (it never sets "now"), upserts the children by UUID,
  deletes the children the record does not list and moves a child that is listed under another parent.
  Ordered children are read through `orderedDays`, `orderedItems` (plan day and nutrition day), `orderedExercises`,
  `orderedCardio`, `orderedSets`.
- **Who sets `updatedAt`:** the caller, on every record it changes (LiftCore's `Session` functions stamp what
  they change). Adding, removing or moving a child (a set, a workout exercise, a plan day, a plan item, a
  nutrition item, cardio inside a workout) must also `touch()` its **parent**: `MergePlan` decides which
  children a restore keeps from the parent's `updatedAt`. `RecordStore` does that for changes made through it;
  code that edits models directly must do it itself.
- `AppSchema` (`AppSchemaV1: VersionedSchema` 1.0.0, `AppMigrationPlan` with no stages yet, `AppSchema.schema`).
- `ModelContainerFactory.make(inMemory:cloudSync:bundle:)` (typed `throws(ModelContainerError)`, never traps):
  the store file `NextSet.store` lives in the App Group container (`AppGroup.identifier`, read from the Info.plist
  key `AppGroupIdentifier`), falling back to Application Support when the group is unavailable; CloudKit
  `.private` only when the store is on disk, `cloudSync` is true, the Info.plist flag `ICloudEnabled` is on and
  `ICloudContainerIdentifier` names a container, otherwise `.none`. `make(storeURL:cloudKitContainerIdentifier:)`
  opens a store at a given place (tests, UI-test temp stores). `isCloudSyncAvailable(in:)`, `storeURL(appGroupIdentifier:)`.
- `AppGroup` (`identifier`, `containerURL`, `userDefaults`, each also `(in: Bundle)`); `App/Shared` re-exports it
  with a typealias so that the widget extension uses the same code.
- **Stores** (`Stores/`, thin `@MainActor` structs over a `ModelContext`; they call LiftCore for every decision
  and contain no business rules):
  - `RecordStore`: read models and records by `uuid` (`model`, `models`, `record`, `records`, `count`), the
    typed lists in LiftCore's canonical order (`exerciseRecords()`, `planRecords()`, `workoutRecords(status:)`,
    `cardioRecords()` = stand-alone entries, `bodyMeasurementRecords(kind:)`, `dailyNutritionRecords()`,
    `savedFoodRecords()`, `goalRecords()`, `contents(settings:)` → `BackupContents`), `upsert(_:save:)` for every
    top-level record and `upsert(_:inPlan:)` / `inPlanDay:` / `inWorkout:` / `inWorkoutExercise:` / `inDay:` for
    children (`RecordStoreError.parentNotFound`), `delete(_:uuid:)` / `delete(_:)` (an exercise with history is
    archived instead), `removeExercise(uuid:)` → `ExerciseRemoval`, `deleteAll()`, `relinkReferences()`, `save()`.
    Every write saves at once unless `save: false` is passed.
  - `BackupStore(context:settings:)`: `contents()`, `exportDocument(now:appVersion:)`, `exportData(…)` (the JSON
    of a backup file), `mergePlan(for:)` (changes nothing; the summary to confirm), `apply(_:)` (one save, rolled
    back on failure; writes `upserts`, which include the plans in `deactivatedPlanIDs` and the workouts in
    `closedWorkoutIDs`), `restore(_:)` = both steps.
  - `SeedStore`: `installExerciseLibrary()`, `installExamplePlan(isActive:sortOrder:)`, `install(examplePlan:)`
    → `SeedResult`. Inserts only what is missing by UUID and never overwrites; seed records carry
    `SeedData.seedUpdatedAt` (`SeedStore.seedDate`), never "now", so a restored backup wins over them (D-209,
    D-189). Call it at onboarding, not at every launch: a deleted seed exercise would come back.
  - **Plan (feature work):** `WorkoutStore` (start/resume/finish/delete/repeat, set edits, save on every change),
    `PlanStore`, `ExerciseStore`, `BodyStore`, `NutritionStore`, built on `RecordStore` where a feature needs more
    than it offers. Not built (D-196).
- `SharedSettings` (`Settings/`, `@Observable`, App Group `UserDefaults`; `SharedSettings.shared` on the main
  actor): `weightUnit`, `firstWeekday`, `timerSoundOn`, `onboardingCompleted`, `notFeelingWell`,
  `restTimerState: RestTimerState?`, bar weight and plates per unit (`barWeight`, `plates`, `setBarWeight(_:for:)`,
  `setPlates(_:for:)`, `resetPlateSetup(for:)`), `snapshot()` / `apply(snapshot:)` for the settings part of a
  backup, `reload()` after another process wrote.

## 5. App structure

**Built:** the app shell. `NextSetApp` shows `RootTabView`: a `TabView` with the five tabs of `AppTab`
(`today`, `history`, `progress`, `body`, `more`; titles localized, symbols from DESIGN section 3), each showing
`PlaceholderScreen`. Every root screen carries the accessibility identifier `screen.<name>`
(`AppTab.screenAccessibilityIdentifier`) on one element, and the tabs stay in `AppTab.allCases` order: the UI
tests depend on both (D-173). `LaunchEnvironment` tells the app how it was started: `isUITesting` (launch argument
`-uiTesting`), `isHostingUnitTests`, `usesEphemeralData` (either). The app does not open a `ModelContainer` yet
(D-172). English and Hebrew String Catalogs exist for the app, its Info.plist and the widgets.

**Plan (feature work; what the screens contain is in `docs/DESIGN.md` section 4):**

- Tabs: **Today**, **History**, **Progress** (exercise progress + records), **Body**, **More** (Plan, Library, Tools, Settings, Backup…).
  Release 2 adds Nutrition (inside Body/More as designed by the feature owner) and Weekly review.
- The code that opens the store checks `LaunchEnvironment.usesEphemeralData` first: UI tests and the unit-test
  host get an in-memory (or temporary) store and never touch the real one, permissions or notifications
  (section 7).
- An open workout is global: `ActiveWorkoutCoordinator` finds the single `.open` workout at launch (crash recovery)
  and presents the logging screen; a persistent mini-bar on every tab returns to it.
- Design system (`DesignSystem/`): `Theme`, `PlateColor`, the type scale and the components named in DESIGN
  section 2. Liquid Glass is used via standard iOS 26 system components only (tab bar, toolbars, sheets); no
  custom glass effects on content.
- Logging screen rules: weight and reps are the largest text; one tap on the done mark logs a set that matches the
  prefill; steppers move by the exercise's step; primary controls sit in the lower two thirds of the screen.

## 6. Cross-cutting services

**Built:** configuration only. `Config/Shared.xcconfig`: `BUNDLE_ID_PREFIX` (placeholder `com.example`),
`DEVELOPMENT_TEAM`, `ICLOUD_ENABLED`, the version, and the identifiers derived from the prefix (`APP_BUNDLE_ID`
= `<prefix>.nextset`, `WIDGETS_BUNDLE_ID`, `APP_GROUP_ID` = `group.<prefix>.nextset`, `ICLOUD_CONTAINER_ID`).
Personal values go in `Config/Local.xcconfig` (git-ignored, read last). Entitlements: `NextSet.entitlements`
(App Group), `NextSet-iCloud.entitlements` (adds CloudKit and push; chosen when `ICLOUD_ENABLED = YES`),
`NextSetWidgets.entitlements` (App Group). HealthKit is added with the Health feature (Release 2). The Info.plist files pass `AppGroupIdentifier`, `ICloudEnabled` and
`ICloudContainerIdentifier` to the code (`AppGroup`, `AppConfiguration` in `App/Shared`).
`scripts/ci-check-config.sh` checks all of this in CI.

**Plan (feature work):**

- **Undo:** `UndoService` keeps the last deleted object(s) as LiftCore records and shows `UndoToast` (≥ 5 s, VoiceOver
  announcement); undo re-inserts the records with the same UUIDs. Every delete in the app goes through it.
- **Rest timer:** `RestTimerController` owns a `RestTimerState` persisted in `SharedSettings.restTimerState` (end
  date, never a countdown). On start/extend/skip it (1) schedules/replaces a local notification at the end date
  (sound + default haptics), (2) starts/updates/ends the Live Activity (`RestTimerAttributes` in `App/Shared`),
  whose buttons run `LiveActivityIntent`s (+30 s, Skip) that mutate the shared state and reschedule. In-app finish
  plays a haptic.
- **Notifications:** one `NotificationService`; permission requested the first time a timer starts.
- **Health (R2):** `HealthService`, each permission requested when first needed.

## 7. Testing

- **LiftCore** (`Packages/LiftCore/Tests/LiftCoreTests`, Linux and macOS): exhaustive unit tests (every
  progression rule, blank RIR, missing sets, assistance, first-ever exercise; averages, trend, records, units;
  backup round trip + double import; midnight crossing and Israel DST with `TimeZone(identifier: "Asia/Jerusalem")`;
  the regression tests of the three reviews).
- **`Tests/NextSetTests`** (Swift Testing, loaded into the app on the simulator): LiftData mapping round trips
  (model → record → model), `RecordStore`, `BackupStore` (export → wipe → restore equality, merges), `SeedStore`,
  schema and container rules, `SharedSettings`; bundle configuration, app shell, package linking. LiftData tests
  use `TestStore` (an in-memory container per test) and the fixed records of `Sample`
  (`LiftDataFixtures.swift`). Plan: feature stores (start/finish/resume, undo).
- **`Tests/NextSetUITests`** (XCTest, a separate process: it cannot import app modules). Built: `TabsUITests`
  (five tabs, titles, order and layout direction in English and Hebrew, one screenshot each). Plan: log a
  workout, swap an exercise, force-quit and resume, plus screenshot tours in he/en × light/dark × large text.
- **How UI tests start the app:** `launchApp(language:extraArguments:)` passes `-uiTesting`,
  `-AppleLanguages (he)` and `-AppleLocale he_IL` (or the English pair). Contract for the code that opens the
  store: with `-uiTesting` the app uses `ModelContainerFactory.make(inMemory: true)` (or a temporary store made
  with `make(storeURL:)` when a test must survive a relaunch), seeds it with
  `SeedStore(context:).install(examplePlan: true)`, marks onboarding as done, and uses a `SharedSettings` on its
  own `UserDefaults` suite. Nothing is seeded that `SeedData` does not hold: no invented history. A test that
  needs another start state passes its own launch argument through `extraArguments`; every such argument is
  read in `LaunchEnvironment` and documented in `docs/CONTRIBUTING.md`. None exists yet, and the seeding itself
  is not built yet (the shell opens no store).

## 8. Git workflow for parallel engineers

- `main` must stay consistent and green. Work in your own worktree and branch; touch only the files you own.
- Small commits with clear messages. Never commit build output (`.build/`, `DerivedData/`, `*.xcodeproj`,
  `ci-artifacts/`) or `Config/Local.xcconfig`.
- Decisions go to `docs/decisions/<your name>.md`; only an integrator edits `docs/DECISIONS.md`.
- The step-by-step commands are in `docs/CONTRIBUTING.md`.

## 9. CI and scripts

Built. Details: `docs/CI.md`; decisions D-173 to D-177.

`.github/workflows/ci.yml` runs on every push to any branch and on manual dispatch; a newer push to the same
branch cancels the older run.

| Job | Runner | What it does | When |
|---|---|---|---|
| `core-linux` | ubuntu, container `swift:6.2` | `swift test` in `Packages/LiftCore` | always |
| `ios` | `macos-26` | `xcodegen generate`, `scripts/ci-check-config.sh`, `build-for-testing` and `test-without-building` of scheme `NextSet` (app + widgets + `Tests/NextSetTests`) on the iPhone 17 simulator | always |
| `ui-tests` | `macos-26` | the same for scheme `NextSetUITests`, then exports the screenshots | `main`, manual runs, branches named `ui/<anything>` |

| Script | Runs on | Use |
|---|---|---|
| `scripts/parse-check.sh [paths]` | Linux (Docker) | Syntax check of everything only CI can compile; run before every push. |
| `scripts/ci-wait.sh <branch>` | Linux | Waits for the CI run of the pushed commit; prints jobs, URL and the `error:` lines of failed steps. Exit 0 green, 1 failed, 2 not found or timeout, 3 still running (`--no-wait`). |
| `scripts/ci-screenshots.sh <branch>` | Linux | Rebuilds the UI-test screenshots and text attachments from the job log into `ci-artifacts/screenshots/` (`--artifact` downloads the artifact instead, where the network allows it). |
| `scripts/ci-run.sh`, `ci-error-summary.sh`, `ci-export-attachments.sh`, `ci-check-config.sh` | CI (macOS) | Run a step with a full log and an error summary; export attachments of a result bundle; check identifiers and the iCloud switch. |

The job log carries everything an engineer needs (test output, error summary, screenshots as text): the sandboxes
this project is built in cannot download artifacts (D-176).
