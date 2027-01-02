# NextSet architecture (binding contract for all contributors)

Read `docs/SPEC.md` (product), `docs/DECISIONS.md` (choices) and `docs/DESIGN.md` (the UI design contract:
screens, components, tokens, wording) first. This file fixes module boundaries, names and rules so that work
done in parallel fits together. If you must deviate, change this file in the same commit and write a decision
(`docs/decisions/<your name>.md`). The day-to-day commands are in `docs/CONTRIBUTING.md`; its section 13,
"How to build a feature", is the page to start a screen from.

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
Packages/MotionKit/         MotionKit, MuscleKit, BodyMapKit: the moving person of each exercise and the muscles of the
                            body, drawn in code. Tested on Linux.
App/NextSet/                iOS app (SwiftUI)
  App/                      the app shell (section 5): NextSetApp, AppModel, AppBootstrap, AppServices,
                            LaunchEnvironment, AppRouter, AppTab, RootView, RootTabView, ActiveWorkoutCoordinator,
                            UndoToastHost, StoreErrorView, PreviewSupport, SeamGalleryView (UI tests only)
  Presentation/             the one place that turns LiftCore values into text, English and Hebrew (5.5)
  Features/<Feature>/       one folder per feature: Onboarding, Today, Workout, RestTimer, History, Progress,
                            Body, Plan, Library, Backup, Settings (with About). Shared screens with fixed
                            names (5.6): Library/ExercisePickerSheet,
                            Progress/ExerciseDetailView, History/WorkoutDetailView, Body/LogWeightSheet,
                            Workout/WorkoutRootView. Release 2 plan: Nutrition, Review, Tools, Photos
  Resources/                Assets.xcassets (AccentColor, AppIcon, ThemeNegative),
                            Localizable.xcstrings, Workout.xcstrings (workout page), InfoPlist.xcstrings
  DesignSystem/             built: Theme, PlateColor, TypeStyle, LTR, Haptics, Components/ (section 5),
                            Parts/ (new design), Gallery/ (UI tests only)
  Services/                 built: RestTimer/ (controller, Live Activity, alarm), Notifications/ (rest over).
                            Plan: health, watch link
  Intents/                  plan: App Intents + Shortcuts
App/Shared/                 sources compiled into app AND widget extension. Built: SharedConstants.swift
                            (AppGroup, AppConfiguration, InfoPlistValue), RestTimer/ (ActivityAttributes, the
                            intents of the Live Activity, notification / activity / alarm helpers)
App/NextSetWidgets/         WidgetKit extension. Built: RestTimerLiveActivity (Lock Screen, Dynamic
                            Island). Release 2 plan: Home and Lock Screen widgets
App/NextSetWatch/           plan: watchOS app (Release 3; the target is a comment block in project.yml)
Tests/NextSetTests/         unit tests that need Apple frameworks, hosted by the app (Swift Testing)
Tests/NextSetUITests/       XCUITest flows + screenshots; Support/ has the helpers
.github/workflows/ci.yml    CI: core-linux, l10n, ios, ui-plan, ui-tests (shards), screenshots (section 9)
.ci/ui-test-seconds.txt     durations of the UI tests, used to balance the shards
.gitattributes              names the merge driver of the String Catalogs (scripts/l10n-merge.py)
scripts/                    parse-check.sh, l10n-add.py, l10n-audit.py, l10n-merge.py, ci-wait.sh,
                            ci-screenshots.sh, ci-ui-tests.py and the scripts CI runs (section 9)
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
- UI: SwiftUI only, `@Observable` (Observation), `NavigationStack`. Screens read and write through the stores
  of `AppServices` and hold LiftCore records; they do not use `@Query`, `ModelContext` or `@Model` classes
  (section 5, D-268, D-269). No UIKit unless an API has no SwiftUI equivalent (then wrap it in `Services/`).
- All user-facing strings are localized through the String Catalog with **English text as the key**
  (`Text("Start workout")`, `String(localized: "…")`). Never concatenate translated fragments; use interpolation.
  Exercise names are data and are shown as entered (not localized). Add a `comment:` when the English is ambiguous.
  Every key needs a Hebrew translation: add it with `scripts/l10n-add.py`, check with `scripts/l10n-audit.py`
  (D-264, D-265, D-276).
- RTL: use leading/trailing, never left/right; numbers with units render LTR (`.environment(\.layoutDirection, …)` only
  where digits+unit pairs need it); SF Symbols that imply direction must flip.
- Accessibility: every control ≥ 44×44 pt, has a VoiceOver label/value, supports Dynamic Type up to AX5
  (`ViewThatFits`/vertical fallbacks), honours Reduce Motion. State is never colour-only: pair with icon or text.
- Never lose data: every edit to a set/workout is written to SwiftData and saved immediately (the stores save
  on every call), no "Save" buttons for logging. Deletes go through the undo service (section 6).
- Never invent data: unknown numeric values are `nil` and shown blank ("–"), never `0`.

## 3. LiftCore (pure logic)

### 3.1 Records (canonical value types, all `Codable, Hashable, Sendable, Identifiable`)
Every record has `id: UUID` and `updatedAt: Date`. Weights are kg, lengths cm. These records are used for
logic input, JSON backup, and phone↔watch transfer. File: `Sources/LiftCore/Records.swift`.

| Type | Fields (besides id, updatedAt) |
|---|---|
| `ExerciseRecord` | name, muscleGroup: MuscleGroup, equipment: Equipment, loadType: LoadType, repMin, repMax, stepKg, restSeconds, isFloorExercise, isArchived, isCustom, neverSuggest, machineSetting: String?, formNotes: String?, videoURL: String?, movementID: String? (figure of an own exercise). Computed `isNeverSuggested` = `neverSuggest` or the name rule `SeedData.isNeverSuggested(name:)`: this, not the stored flag alone, is what keeps an exercise out of suggestions. |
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
`CardioType` (walk, run, treadmill, bike, elliptical, stairs, rower, swim, other), `WeightUnit` (kg, lb).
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
| `Session` (`Session/`) | The life of one workout as pure functions over `WorkoutRecord`; every function takes `now` (and an `idGenerator` where it creates records) and stamps `updatedAt` on what it changes. `WorkoutBuilder.start(planDay:exercises:history:now:notFeelingWell:isDeload:idGenerator:)` → an open workout: one entry per plan item with the effective rep range, rest, step and planned sets (item overrides win), the remembered machine setting, the suggestion (`ProgressionEngine`, rule 7 included) and sets prefilled from the suggestion (an increase within the recommended two, or a lighter week) or from set *i* of the last session (`ProgressionEngine.referenceSessions`, block by block for an exercise listed twice); an increase flagged `exceedsRecommendedIncreases` is shown but not prefilled until the lifter takes it with `applySuggestion`; RIR is never prefilled. `startEmpty(…)`, `repeatWorkout(past:…)`. `WorkoutEditor`: `addExercise` → `ExerciseAddition`, `swapExercise` → `ExerciseSwap?` (the old exercise stays with its done sets only when it has any), `removeExercise` / `restoreExercise` (undo puts the record back at its old place and renumbers so that `order` stays unique), `moveExercise` / `moveExercises(fromOffsets:toOffset:…)` / `reorderExercises`, `updateExercise`, `addSet` / `removeSet` / `restoreSet` / `updateSet`, `markSetDone` → `SetCompletion` (workout + `RestDecision`, superset rule) / `markSetUndone`, `applySuggestion` / `acceptAlternative`, `setNotFeelingWell` / `setDeload` (recompute every suggestion, also for an exercise missing from the library passed in; they move untouched sets only to conservative values and never write an increase). `SwapCandidates.candidates(forExercise:in:exercises:history:)` → `[SwapCandidate]` (same muscle group first; never archived, `isNeverSuggested` (flag or name), already in the workout, or floor exercises when not feeling well; each with the `LastResult` its prefill would use, lighter weeks left out) and `floorExercises(in:exercises:history:)` → `[FloorExerciseAlternatives]`. `WorkoutFinisher.summary(of:exercises:history:now:)` → `FinishSummary` (duration, done sets by type, volume, new records, sets that will be dropped, exercises without done sets); `finish(_:now:)` → `FinishResult` (the done workout without sets that are not done and without exercises left empty, machine settings to remember per exercise). Editing a done workout uses the same functions. Choices: `docs/DECISIONS.md` D-136 to D-162 and D-197 to D-208. `WorkoutLog` with `LoggedWorkout`: the open question and up to 10 undo steps (`logSet`, `answerQuestion`, `changeLoggedSet`, `reopenSet`, `deleteSet`, `undoLastStep`), saved by `WorkoutStore+Log` in `Workout.logData`, not in `WorkoutRecord` and not in a backup; `WorkoutRecord.unansweredSets`. **Rests** (`WorkoutRests`, `LateLog`, `WorkoutNext`): the rest of an exercise follows from its newest logged set and is not stored: `LoggedWorkout.rest(of:now:name:)`, `restToShow(on:afterLogging:instead:now:name:)` (the one that sounds), `upcomingSet(after:)`, `waitingSet(now:)`, `turns`, `lateLog(now:)`; `WorkoutEditor.setEnded`, `setRest`, `setRestForGood`, `keepRest`, `stopTakingTurns`. |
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

Built and tested (in CI only: SwiftData does not exist on Linux). Decisions: D-178 to D-196, D-222 and, for
the feature stores, D-225 to D-248.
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
  - **Feature stores** (what screens use; `init(context:)`, every method `throws(StoreError)`, takes and
    returns LiftCore records, saves at once and moves a counter of `StoreChanges`; the doc comments are the
    reference):
    - `WorkoutStore`: `openWorkout()`, `resume()`, `workout(id:)`, `history()` (cached per container),
      `standaloneCardio()`; `start(planDay:notFeelingWell:isDeload:now:idGenerator:)` (throws
      `openWorkoutExists` when one is open), `startEmpty(…)`, `repeatWorkout(…)`; `preview(planDay:…)` /
      `previews(…)` (what Today shows: the workout that would be started), `lastResult(…)`,
      `swapCandidates(…)`, `floorExercises(in:)`; `finishSummary(of:)`, `finish(_:)`, `discard(_:undo:)` (the
      open workout), `deleteWorkout(_:undo:)` (a finished one), `restoreWorkout(_:)`. `WorkoutStore+Editing`:
      every edit of `WorkoutEditor` (exercises: add, swap, remove, move, update; sets: add, remove, update,
      mark done / undone and restore; suggestions; "not feeling well" and lighter week; notes, name, times,
      heart rate; cardio: add, update, remove, restore). `WorkoutStore+Rest`: `logged(_:)` (workout and log),
      `setEnded`, `setRest` (only now), `setRestForGood` (exercise, today and plans, one save, one Undo),
      `keepRest`, `stopTakingTurns`.
    - `PlanStore`: plans (`plans()`, `activePlan()`, `createPlan`, `renamePlan`, `setActivePlan`, `setBlock`,
      `reorderPlans`, `deletePlan`, `restorePlan`), days (`addDay`, `renameDay`, `setWeekday`, `setColor`,
      `updateDay`, `moveDays`, `reorderDays`, `deleteDay`, `restoreDay`), items (`addItem`, `setPlannedSets`,
      `setOverrides`, `setSupersetGroup`, `replaceExercise`, `updateItem`, `moveItems`, `reorderItems`,
      `deleteItem`, `restoreItem`).
    - `ExerciseStore`: `exercises(search:muscleGroup:equipment:archived:)`, `exercise(id:)`, `exercisesByID()`,
      `usage(of:)`, `duplicate(…)`, `create(…)`, `update(…)`, `setArchived(…)`, `remove(…)` (deletes an unused
      exercise, archives one with history), `restore(_:)`.
    - `BodyStore`: `measurements(kind:)`, `logWeight`, `logWaist`, `log`, `update`, `delete(_:undo:)`,
      `restore`, `goal()`, `setGoal`, `dailyWeights`, `weightSeries`, `weightSummary`, `waistSeries`,
      `waistSummary`.
    - `StoreError`: `notFound`, `openWorkoutExists`, `workoutNotOpen`, `duplicateExercise`, `invalidValue`,
      `storage` (D-225).
    - `StoreChanges` (`@Observable`, one per container: `StoreChanges.shared(for:)`, also `store.changes`):
      counters `openWorkout`, `history`, `cardio`, `plans`, `exercises`, `body`; `invalidateAll()`. A save that
      did not come from these stores (restore, seed) moves all of them. Changes that arrive without a save in
      this process (iCloud) are not seen until someone calls `invalidateAll()` (D-227).
    - `UndoService` (`@Observable`): the last delete, as LiftCore records. A store's delete takes
      `undo: UndoService?` and registers what it removed; `pending: PendingUndo?` (with its `UndoKind`),
      `duration`, `performUndo()`, `dismiss()` (D-235 to D-237).
    - `TestFixtures`: `syntheticHistory(now:calendar:weeks:)` and `install(in:now:calendar:weeks:)`, six weeks
      of workouts produced by LiftCore itself, for tests and screenshots only (D-248, section 7).
  - **Plan:** `NutritionStore` (Release 2). Not built.
- `SharedSettings` (`Settings/`, `@Observable`, App Group `UserDefaults`; `SharedSettings.shared` on the main
  actor): `weightUnit`, `firstWeekday`, `timerSoundOn` and `restSound`, `hapticsOn`, `onboardingCompleted`, `notFeelingWell`,
  `restTimerState: RestTimerState?`, bar weight and plates per unit (`barWeight`, `plates`, `setBarWeight(_:for:)`,
  `setPlates(_:for:)`, `resetPlateSetup(for:)`), `snapshot()` / `apply(snapshot:)` for the settings part of a
  backup, `reload()` after another process wrote.

## 5. App structure

**Built:** the app shell, the design system and every screen of Release 1. Decisions: D-249 to D-437 (the table
at the top of `docs/DECISIONS.md` gives the numbers of each feature).

### 5.1 Launch

- `NextSetApp` owns `AppModel`. `AppModel` reads `LaunchOptions` (the launch arguments, `LaunchEnvironment.swift`)
  and asks `AppBootstrap.start(options:)` for the `AppServices`; when the store cannot be opened it shows
  `StoreErrorView` (reason, Try again, share the raw store files; D-254), never an empty store.
- A normal launch opens the App Group store and `SharedSettings.shared`. A UI-test launch (`-uiTesting`) opens
  a temporary store on disk and settings in their own `UserDefaults` suite, seeded as section 7 describes. The
  unit-test host gets an in-memory store. Anything done at launch checks `LaunchEnvironment.usesEphemeralData`
  first and then stays away from the real store, permission prompts and notifications.
- `RootView` shows `OnboardingView` until `SharedSettings.onboardingCompleted`, then `RootTabView`.

### 5.2 How a screen reaches the data: `AppServices`

One `@Observable` object per launch, in the environment (D-268, D-269):

```swift
@Environment(AppServices.self) private var services
```

| Member | What it is |
|---|---|
| `services.workouts`, `.plans`, `.exercises`, `.body`, `.backup` | the stores of section 4, on the main context |
| `services.changes` | `StoreChanges`: read a counter in `.task(id:)` to load again when that area changed |
| `services.undo` | the one `UndoService`: pass it as `undo:` to every delete |
| `services.settings` | `SharedSettings`, also available as `@Environment(SharedSettings.self)` |
| `services.now()`, `services.clock` | the clock (`AppClock`): every feature reads the current time here, never from `Date()`. The system clock in a normal launch; frozen by `-uiTestingNow <ISO date>` in a UI test; `AppClock.fixed(_:)` or a closure in unit tests (`AppServices(container:settings:clock:)`) |
| `services.restTimer` | `RestTimerController`: the one rest timer (section 6) |
| `services.context`, `services.container`, `services.seed` | for the shell (bootstrap, onboarding, previews); features do not need them |

Also in the environment: `AppRouter`, `ActiveWorkoutCoordinator`, and the `ModelContainer` (for the UI-test
probe only). Previews get all of it from `shellPreviewEnvironment()`.

A screen keeps records in `@State` and loads them in `.task(id: services.changes.<area>)`. It never holds a
`@Model` object. A store error is caught where the store is called and shown by the screen: `ErrorState`
(design system) when a failed read leaves nothing to show, an alert or an inline line for a failed write.

### 5.3 Navigation

- `AppTab`: `today`, `plan`, `progress`, in this order. `RootTabView` gives every tab a
  `NavigationStack` bound to `AppRouter` (`router[path: tab]`, `selectedTab`, `popToRoot(_:)`). Every root
  screen carries `screen.<tab>` (`AppTab.screenAccessibilityIdentifier`) on one element, and the tabs stay in
  `AppTab.allCases` order: the UI tests depend on both (D-173).
- `AppDestination`: the screens that are not a tab. `history` and `body` are pushed on Progress, `library` on
  Plan, `settings` on Today (the gear), `reminders`, `backup` and `about` on top of the settings. `RootTabView` registers them in
  every stack; entries carry `open.<name>`, screens `screen.<name>`.
- `DeepLink` (scheme `nextset`, D-262): `.tab`, `.screen`, `.activeWorkout`, `.startTodaysWorkout`,
  `.logBodyWeight`, `.weighIn`. `AppRouter.open(_:)` selects the tab and builds its path; a link that needs a feature stays in
  `pendingLink` until that feature calls `router.consume(_:)`. The URLs of the version with five tabs go on
  working. The scheme is not registered in the Info.plist.
- **Reminders** (`Services/Reminders`). LiftCore `ReminderSchedule` says which day gets which reminder;
  `ReminderController` (`services.reminders`) hands them to the notification centre, one request per kind and day
  for 14 days (`reminder.<kind>.<day>`, at most 28). `reminderLifecycle()` refreshes it when the open workout, the
  history, a plan, a body measurement, the first weekday or the language changes, on leaving and entering the app
  and when the time zone or the day changes. `ReminderTapHandler` is the notification centre's delegate.
- **The open workout is global.** `ActiveWorkoutCoordinator` holds `openWorkoutID` and whether the workout is
  in front (`open(workoutID:)`, `minimise()`, `restore()`, `close()`). `RootTabView` shows
  `WorkoutRootView(workoutID:)` in a full-screen cover and, on Plan and Progress, `WorkoutMiniBar` in the tab view's bottom accessory
  (D-261). The coordinator follows the store (D-272): at launch it presents the open workout (crash recovery),
  and whenever `changes.openWorkout` moves it presents a workout it does not know and removes the mini bar of
  one that is gone. Starting a workout is therefore one store call; closing the screen after finish or discard
  is the workout screen's `close()`.

### 5.4 Design system (`DesignSystem/`)

How everything looks is DESIGN sections 2 to 4; the list with signatures is in `docs/CONTRIBUTING.md` 13.3.

- `App/Shared/Design/` (app and widget): `RGB`, `ColorPair` (light, dark, Increase Contrast), `Neutrals`,
  `WorkoutColors` (nine roles from the plate colour of a workout, fixed for the ten offered colours, derived for
  others). Colours are numbers in code because figures are drawn away from the main thread.
- `DesignSystem/Theme.swift`, `TypeStyle.swift`: neutral colours as `Color`, spacing, sizes, motion, type styles.
- `DesignSystem/Parts/`: the parts of the new design. `Components/`: error state, undo message, adaptive row. `Visuals/`: drawing of figures and body map from MotionKit. `Gallery/`: every part on a page
  (debug builds, UI tests only).
- Liquid Glass comes from standard iOS 26 system components only (tab bar, toolbars, sheets).

**The features** (what the screens contain is in `docs/DESIGN.md` section 4):

| Feature | Root and main types | How it reads the data |
|---|---|---|
| Today | `TodayRootView`, `TodayController` → `TodayContent` (value for the whole screen), `TodayPreviewSheet` | reads again on every counter of `StoreChanges`, on return to the foreground and at midnight; consumes `.startTodaysWorkout` |
| Workout | `WorkoutRootView(workoutID:)` (the open workout, then its end), `WorkoutModel`, `WorkoutScreen`, `FinishedView`, `WalkRunSheet`, `WorkoutMiniBar` | the model holds the `WorkoutRecord` the store returned from the last call; `WorkoutLogic` is the pure part |
| Rest timer | `RestTimerLifecycle`, `RestTimerSettingsRows` | `services.restTimer` (section 6) |
| History | `HistoryRootView` (list and calendar), `HistoryIndex` (one pass over the history), `WorkoutDetailView` | `.task(id: services.changes.history)`; Edit presents `WorkoutEditView`, Repeat starts a workout and the shell presents it |
| Progress | `ProgressRootView`, `ExerciseDetailView`, `ProgressOverview`, `ExerciseProgress`, `ExerciseChartCard` | records and series come from LiftCore (`History`, `Records`) |
| Body | `BodyRootView`, `BodySnapshot`, `BodyChartView`, `LogWeightSheet`, `GoalEditorSheet` | the judgement is `Trend.weightSummary`; consumes `.logBodyWeight` |
| Plan | `PlanRootView`, `PlanDayView`, `PlanItemCard`, `PlanBuilder`, `PlansListView` | every edit is one call of `PlanStore` |
| Library | `LibraryRootView`, `LibraryExerciseView`, `NewExerciseView`, `ExercisePickerSheet` | `ExerciseStore`; `ExerciseDraft` validates |
| Backup | `BackupRootView`, `RestoreModel`, `RestoreSheet` | `BackupStore` + `SharedSettings.snapshot()`; files are read and decoded off the main actor |

Rules of the logging screen: weight and reps are the largest text; one tap on the done mark logs a set that
matches the prefill; steppers move by the exercise's step; primary controls sit in the lower two thirds.

### 5.5 Presentation layer (`Presentation/`)

One place turns LiftCore values into display text, in English and Hebrew (with `WorkoutWords` of the workout screen:
results, answers, reasons, records):
localized names of the LiftCore enums (`displayName(in:)` on `MuscleGroup`, `Equipment`, `LoadType`, `SetType`,
`CardioType`, `MeasurementKind`, `PersonalRecordKind`), `RepsText`, `WeightDisplay`, `DurationText`,
`DateText` and `NumberInput` (what the user typed, as a number). Everything is a pure function that returns a
`String`; words come from the String Catalog through `DisplayLanguage` (`.app`, or `.english` / `.hebrew` so
that a unit test can check both languages in one run). A number with its unit reads from the left in English and from
the right in Hebrew (`LTR.measure`). A
feature calls a presenter instead of writing its own strings for these values, so a value reads the same on
every screen. Unknown values are "–", never 0. Signatures: `docs/CONTRIBUTING.md` 13.8; tests:
`Tests/NextSetTests/PresentationTests.swift`.

### 5.6 Seams

Screens and services that several features use have a fixed type name, `init` signature and accessibility
identifiers, and one feature that owns each
(`docs/CONTRIBUTING.md` 13.7): `RestTimerController`,
`ExercisePickerSheet(title:excluding:onPick:)`, `ExerciseDetailView(exerciseID:)`,
`WorkoutDetailView(workoutID:)`, `LogWeightSheet(onSaved:)`, `WalkRunSheet(workoutID:editing:)` and
`WorkoutRootView(workoutID:)`. `SeamGalleryView` lets the UI tests reach what no real screen shows; like the design-system
gallery it is reachable only in a UI-test launch with `-uiTestingGallery`.

## 6. Cross-cutting services

**Built: configuration.** `Config/Shared.xcconfig`: `BUNDLE_ID_PREFIX` (placeholder `com.example`),
`DEVELOPMENT_TEAM`, `ICLOUD_ENABLED`, the version, and the identifiers derived from the prefix (`APP_BUNDLE_ID`
= `<prefix>.nextset`, `WIDGETS_BUNDLE_ID`, `APP_GROUP_ID` = `group.<prefix>.nextset`, `ICLOUD_CONTAINER_ID`).
Personal values go in `Config/Local.xcconfig` (git-ignored, read last). Entitlements: `NextSet.entitlements`
(App Group), `NextSet-iCloud.entitlements` (adds CloudKit and push; chosen when `ICLOUD_ENABLED = YES`),
`NextSetWidgets.entitlements` (App Group). HealthKit is added with the Health feature (Release 2). The Info.plist files pass `AppGroupIdentifier`, `ICloudEnabled` and
`ICloudContainerIdentifier` to the code (`AppGroup`, `AppConfiguration` in `App/Shared`).
`scripts/ci-check-config.sh` checks all of this in CI.

**Built: undo.** Every delete in the app goes through LiftData's `UndoService` (one per launch,
`AppServices.undo`): the store's delete takes `undo: services.undo`, keeps what it removed as LiftCore records
and can put it back with the same UUIDs. Only the last delete can be undone (D-235). The shell draws the
toast: `undoToastHost()` on the tabs and on the workout cover shows `UndoToast` while `undo.pending` is set,
with the text of `UndoKind.toastMessage`, for 6 seconds (20 while VoiceOver runs), announces it to VoiceOver
once, and shows an alert when the undo fails (D-260, D-270, D-271). A sheet that deletes and stays open adds
its own `undoToastHost()`.

**Built: haptics.** `Haptics.play(_:settings:)` and the `haptic(_:trigger:)` modifier, silent when
`SharedSettings.hapticsOn` is off.

**Built: the clock.** `AppServices.now()` (`AppClock`) is the only source of the current time in app code;
the stores and LiftCore take `now:` as a parameter. `-uiTestingNow` freezes it for UI tests.

**Built: rest timer, in the app.** `RestTimerController` (`services.restTimer`, `@MainActor @Observable`) owns
a `RestTimerState` persisted in `SharedSettings.restTimerState` (an end date, never a countdown): `start` (a
`RestDecision` from `markSetDone`, or seconds), `extend(by:)`, `skip()`, `clear()`, the `remaining(at:)`
passthroughs, and `restoreAfterLaunch()`, which `AppBootstrap` calls once: a rest that is still running
continues after a force-quit, one that ended while the app was closed is removed. The workout screen shows it.
It is the ONE rest that sounds. The rests of all exercises follow from the workout (LiftCore, `WorkoutRests`):
`WorkoutModel.syncRest` hands the right one to the controller after every step, and the controller reports "+30 s"
and "Skip", also from the Lock Screen, through `didChange`, which `AppServices` saves with `WorkoutStore.keepRest`.

**Built: rest timer, outside the app.** Everything outside the controller is behind four protocols in
`Services/RestTimer/RestTimerEnvironment.swift` (real in the product, inert in a test launch unless
`-uiTestingTimerAlerts system`, fakes in `RestTimerControllerTests`). On every start, +30 s, skip, clear and
when the app comes to the front the controller brings them in line with the timer:

- `RestTimerNotifying` (`Services/Notifications/RestTimerSystemNotifier`): ONE local notification at the end
  date (identifier `nextset.restTimer.end`; the sound chosen under "Sound", a silent file for None). The permission is asked at
  the first rest, never earlier. The app sets no notification delegate, so nothing is presented in the
  foreground; there `RestTimerFeedbackPlaying` plays the haptic and, through `RestSoundPlayer`, the chosen sound.
- `RestSound` (LiftData `Settings`) names the sounds and their files; `RestSoundRoute.of` is the rule for
  silent mode; `scripts/make-rest-sounds.py` makes the files.
- `RestTimerActivityDriving` (`RestTimerLiveActivityDriver`): the Live Activity. `App/Shared/RestTimer` holds
  what the app and the widget extension share: `RestTimerAttributes` (content: start, end, exercise, over),
  `RestTimerActivityCenter` (update / end), `RestTimerNotificationCenter` (move / remove the notification) and
  the `LiveActivityIntent`s of the buttons (`RestTimerIntents.swift`: +0:30, Skip, Done). The intents run in
  the app's process and reach the controller through `RestTimerIntentBridge`; without services they change the
  App Group state directly (`RestTimerHeadless`). The stale date of the activity is the end of the rest, so
  the widget (`App/NextSetWidgets/RestTimerLiveActivity.swift`) says "Rest over" without the app running.
- `RestTimerAlarming` (`RestTimerSystemAlarm`, `App/Shared/RestTimer/RestTimerAlarmCenter`): the opt-in
  "Loud alert (alarm)" through AlarmKit; while it is on and allowed, an alarm at the end date replaces the
  notification.
- `restTimerLifecycle()` on the root view removes a timer whose workout is no longer the open one, and
  `RestTimerSettingsRows()` in Settings shows the loud-alert switch and the hints when notifications, Live
  Activities or alarms are off. Decisions: D-300 to D-321; what only a phone can show:
  `docs/DEVICE_CHECKLIST.md`.

**Plan (Release 2):**

- **Health (R2):** `HealthService`, each permission requested when first needed.

## 7. Testing

- **LiftCore** (`Packages/LiftCore/Tests/LiftCoreTests`, Linux and macOS): exhaustive unit tests (every
  progression rule, blank RIR, missing sets, assistance, first-ever exercise; averages, trend, records, units;
  backup round trip + double import; midnight crossing and Israel DST with `TimeZone(identifier: "Asia/Jerusalem")`;
  the regression tests of the three reviews).
- **`Tests/NextSetTests`** (Swift Testing, loaded into the app on the simulator): LiftData mapping round trips
  (model → record → model), `RecordStore`, `BackupStore` (export → wipe → restore equality, merges), `SeedStore`,
  schema and container rules, `SharedSettings`; the feature stores (`Stores*Tests.swift`: workout flow and
  editing compared with the LiftCore calls they stand for, plans, exercises, body, undo, fixtures); the shell
  (`Shell*Tests.swift`: launch options and what each launch seeds, router and deep links, the workout
  coordinator on the real store, undo texts, onboarding and settings); the design system (plate contrast,
  weight formatting); bundle configuration and package linking. LiftData tests use `TestStore` (an in-memory
  container per test), the fixed records of `Sample` (`LiftDataFixtures.swift`) and `StoreWorld` (every store
  on one seeded test store, `StoresSupport.swift`).
- **`Tests/NextSetUITests`** (XCTest, a separate process: it cannot import app modules). Built: `TabsUITests`,
  `OnboardingUITests`, `ScreensUITests`, `DesignGalleryUITests`, `SettingsUITests`, `ShellUITests` (open workout restored, minimised,
  reopened and kept across a relaunch; seeded history; store failure screen; undo toast on a real delete),
  `ScreenshotTourUITests` (every tab and every other screen in English and Hebrew, light and dark, and once at
  the largest text size), one class per feature (`TodayUITests`, `WorkoutUITests`, `RestTimerUITests`,
  `HistoryUITests`, `ProgressUITests`, `BodyUITests`, `PlanUITests`, `LibraryUITests`, `BackupUITests`), and
  `JourneyUITests` (from the first start through a whole workout of seven exercises to Today and Progress, and from the
  start link to History and Progress, in English and Hebrew).
- **How UI tests start the app:** `launchApp(UITestLaunch(…))` passes `-uiTesting` and the arguments of the
  wanted language, appearance, text size and data. With `-uiTesting` the app opens a temporary store on disk
  (`NextSetUITests/NextSet.store` in the temporary directory, wiped at every launch unless `-uiTestingKeepData`
  is passed; D-251), seeds it with `SeedStore.install(examplePlan: true)`, marks the onboarding as done, and
  uses a `SharedSettings` on its own `UserDefaults` suite. `-uiTestingSeedHistory` adds the synthetic history
  of `TestFixtures` (24 finished workouts over six weeks, cardio, 21 body weights, a waist value, a goal),
  which LiftCore itself produces from the example plan and which can only reach a UI-test store (D-248,
  D-274). Nothing else is seeded: a user's store never receives invented data. The arguments are parsed in
  `LaunchOptions` only and are listed in `docs/CONTRIBUTING.md` section 13; the probe element `uitest.probe`
  tells a test what the store and the settings hold (D-253).

## 8. Git workflow for parallel engineers

- `main` must stay consistent and green. Work in your own worktree and branch; touch only the files you own.
- Small commits with clear messages. Never commit build output (`.build/`, `DerivedData/`, `*.xcodeproj`,
  `ci-artifacts/`) or `Config/Local.xcconfig`.
- Decisions go to `docs/decisions/<your name>.md`; only an integrator edits `docs/DECISIONS.md`.
- The step-by-step commands are in `docs/CONTRIBUTING.md`.

## 9. CI and scripts

Built. Details: `docs/CI.md`; decisions D-173 to D-177, D-264, D-265.

`.github/workflows/ci.yml` runs on every push to any branch and on manual dispatch; a newer push to the same
branch cancels the older run.

| Job | Runner | What it does | When |
|---|---|---|---|
| `core-linux` | ubuntu, container `swift:6.2` | `swift test` in `Packages/LiftCore` | always |
| `l10n` | ubuntu | `scripts/l10n-audit.py`: every localizable literal of the sources is in the String Catalog with a Hebrew translation (and the self-tests of the Python scripts) | always |
| `ios` | `macos-26` | `xcodegen generate`, `scripts/ci-check-config.sh`, `build-for-testing` and `test-without-building` of scheme `NextSet` (app + widgets + `Tests/NextSetTests`) on the iPhone 17 simulator, then `scripts/ci-l10n-export.sh`: Xcode's own localization export must hold a Hebrew text for every string | always |
| `ui-plan` | ubuntu | `scripts/ci-ui-tests.py plan`: which UI tests run, in how many jobs | `main`, manual runs, branches named `ui/<something>` |
| `ui-tests` | `macos-26`, a matrix | scheme `NextSetUITests`: the whole suite in 4 parallel shards (`main`, manual runs, `ui/<label>`), or only the classes named by the branch (`ui/<Class>`, `ui/<label>+<Class>`) or by the manual run's input `ui_tests`, in one job; then exports the screenshots | after `ui-plan` |
| `screenshots` | ubuntu | merges the screenshots of all UI-test jobs into one artifact `screenshots` | after `ui-tests` |

| Script | Runs on | Use |
|---|---|---|
| `scripts/parse-check.sh [paths]` | Linux (Docker) | Syntax check of everything only CI can compile; run before every push. |
| `scripts/l10n-add.py "<English>" "<Hebrew>" --comment "…"` | Linux | Adds a string and its Hebrew translation to the String Catalog in the repository's format (`--widgets`, `--remove`, `--force`). |
| `scripts/l10n-audit.py` | Linux | Lists localizable literals that are missing from the catalog or have no Hebrew (exit 1); unused keys are warnings. Run before every push that touches strings. |
| `scripts/ci-wait.sh <branch>` | Linux | Waits for the CI run of the pushed commit; prints jobs, URL and the `error:` lines of failed steps. Exit 0 green, 1 failed, 2 not found or timeout, 3 still running (`--no-wait`). |
| `scripts/ci-screenshots.sh <branch>` | Linux | Rebuilds the UI-test screenshots and text attachments from the logs of all UI-test jobs into `ci-artifacts/screenshots/` (`--artifact` downloads the artifact instead, where the network allows it). |
| `scripts/ci-ui-tests.py list / plan / args / timings` | Linux, CI | Reads the UI-test classes from the sources; plans the shards or the chosen classes of a run; prints the `-only-testing:` arguments of a job; extracts durations from job logs. |
| `scripts/l10n-merge.py %O %A %B` | Linux | Git merge driver of the String Catalogs: merges key by key, keeps the file sorted; a conflict only when both sides changed the same key (`docs/CONTRIBUTING.md` 13.4). |
| `scripts/ci-run.sh`, `ci-wait-simulator.sh`, `ci-warm-simulator.sh`, `ci-error-summary.sh`, `ci-export-attachments.sh`, `ci-check-config.sh`, `ci-l10n-export.sh`, `l10n-xliff-check.py` | CI (macOS) | Run a step with a full log and an error summary; export attachments of a result bundle; check identifiers and the iCloud switch; export the localizations and check them; wait until the simulator the tests use is listed; boot it and start the app once before the UI tests (D-177). |
| `scripts/make-app-icon.py` | anywhere with PIL | Draws the app icon (D-263). |

The job log carries everything an engineer needs (test output, error summary, screenshots as text): the sandboxes
this project is built in cannot download artifacts (D-176).
