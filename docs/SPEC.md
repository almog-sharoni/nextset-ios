# Product spec (as given by the owner)

> The seeded plan below is the owner's personal training and is treated as an **example**. The app must let any
> user modify it or add new workouts/exercises (see docs/DECISIONS.md).

## Brief
Build a native SwiftUI iPhone app that logs strength training faster than a notes app and says what to lift next.
It replaces the current web log, יומן אימונים ומשקל, and must keep its history.

- User: one lifter on a four-day Upper/Lower split, losing weight while keeping strength. No accounts, social features or ads.
- Where it is used: in the gym, one-handed, between sets, often with poor signal.
- Languages: Hebrew with full right-to-left layout, and English. Exercise names stay in English in both. Units are kg, with lb as a setting.
- Main measure of success: logging a set that matches the last one takes one tap.

## Rules for the building agent
1. Finish and test Release 1 before starting Release 2.
2. Never lose a logged set. Save each change at once, and restore an open workout after a crash or restart.
3. Everything in Release 1 works offline.
4. Do not invent history, weights or results. Missing values stay blank.
5. Where this spec is silent, choose the simpler behaviour and record the choice in the README.

## Release 1: replaces the web log

### Today
- Opens on the workout due today, or on a rest-day view that names the next one.
- Shows the week's four workouts as done or open. Any of them can be started on any day.
- Lists each exercise with its last result and the suggested weight and reps.

### Workout logging
- Each set has its own weight, reps, RIR (0 to 4+, half steps allowed) and a done mark, prefilled from last time.
- Set types: warm-up, working, drop and failure. Only working sets count towards progression.
- Add, remove, reorder and swap exercises mid-workout. Swap offers the same muscle group first, with the last result for each option.
- Add an exercise that is not in the plan, without changing the plan.
- Notes per exercise and per workout, plus an optional machine name or seat setting that is remembered.
- Cardio entry: type, minutes, speed and incline.
- Undo for every delete. Leaving the app keeps the workout open.
- The finish screen shows duration, sets, volume and new records. Sets not marked done are not saved, and the screen says so.

### Rest timer
- Starts when a set is marked done, using that exercise's rest time.
- Runs as a Live Activity on the Lock Screen and in the Dynamic Island, with +30 seconds and skip.
- Alerts with sound and vibration while the phone is locked.

### Plan and exercises
- Edit the plan: workouts, weekdays, exercises, order, sets, rep range, rest time and weight step.
- Exercise library with search, muscle group, equipment and custom exercises. Seed only the exercises listed in this spec.
- Load type per exercise: total, per hand, per leg, plates only, or assistance. For assistance, less weight is progress.
- Machines that differ stay separate, such as the regular and 45° leg press.

### History and progress
- Workout history as a list and a calendar. Past workouts can be edited, deleted or repeated.
- Per exercise: a chart of top weight, estimated one-rep max and volume, plus the full set history.
- Records for heaviest weight, best reps at a weight and best estimated one-rep max.

### Body weight
- Log weight with a date, and mark a value as approximate.
- Chart with a seven-day average, goal range, goal date, current weekly rate and the rate needed.
- Judge the trend on averages, never on one weigh-in.
- Waist measurement, once a week.

### Data safety
- Import the web log and show a summary to confirm before saving.
- Export everything as JSON, and sets as CSV. A JSON export can be restored in full.

### Release 1 is accepted when
- [ ] A full seven-exercise workout can be logged in airplane mode.
- [ ] Force-quitting mid-workout loses nothing.
- [ ] The rest alert fires on time with the phone locked.
- [ ] Imported workouts match the web log set by set.
- [ ] Export, delete the app, reinstall and restore gives identical data.
- [ ] Every screen works in Hebrew and English, in light and dark mode, and at large text sizes.

## Release 2: connected
- Widgets: today's workout, the week's progress and body weight, for the Home and Lock Screen, reading the app's own data.
- Apple Health: write workouts, read and write body weight, and read steps. Ask for each permission only when it is first needed.
- iCloud sync as an automatic backup.
- Nutrition: daily protein, calories and steps against targets, with saved foods and quick add.
- Plate calculator with the bar weight and the plates available.
- Supersets that share one rest timer.
- Weekly review: sets per muscle group, workouts done, cardio, weight trend and lifts that have stalled.
- Reminders for training days and weigh-ins, off by default.
- Siri and Shortcuts: start today's workout, log weight and start the rest timer.

## Release 3: later
- Apple Watch app that logs sets without the phone and records heart rate.
- Several saved plans, training blocks and planned lighter weeks.
- Private progress photos, stored only on the device and behind Face ID.
- Short form notes or video links per exercise.

Out of scope: social feed, coaching marketplace, barcode food database, Android and subscriptions.

## Progression rules
The app suggests and the user decides. Each suggestion shows its reason in one short line.

1. Compare with the last time the exercise was done in the same workout. If there is none, use the last time it was done anywhere.
2. Suggest one weight step up only if every planned working set reached the top of the rep range and the lowest RIR was 2 or more.
3. After an increase, aim for the bottom of the rep range.
4. If the lowest RIR was below 2, keep the weight.
5. If RIR or a set is missing, keep the weight and say what is missing.
6. If the last session was itself an increase and RIR fell below 2, offer the previous weight as well.
7. Recommend at most two increases per workout. Allow more, with a notice.
8. With no history, leave the weight blank and advise starting light.
9. A "not feeling well" switch hides increases and offers alternatives that need no lying on the floor.

## Starting plan (example plan)
The week starts on Sunday. Tuesday, Friday and Saturday are rest or walking days.

| Workout | Day | Exercises and sets |
|---|---|---|
| Upper A | Sunday | Chest Press 3, Wide Grip Lat Pulldown 3, One-Arm DB Row 3, Seated DB Shoulder Press 2, Standing Lateral Raises 2, DB Biceps Curl 2, Triceps Pushdown (bar) 2 |
| Lower A | Monday | 45° Incline Leg Press 3, Seated Leg Curl 3, Leg Extension 2, Goblet Squat 2, Standing Calf Raises 3, Total Abdominal 3 |
| Upper B | Wednesday | Incline Chest Press 3, Neutral Grip Lat Pulldown 2, Seated Cable Row 3, Shoulder Press Machine 2, Standing Lateral Raises 2, Hammer Curl 2, Triceps Rope Pushdown 2 |
| Lower B | Thursday | Goblet Squat 2, Leg Press 3, Seated Leg Curl 3, Leg Extension 2, Standing Calf Raises 3, Total Abdominal 3 |

These defaults are editable. The weight steps are estimates and should be matched to the gym's machines.

| Exercise | Reps | Step, kg | Rest, sec | Load |
|---|---|---|---|---|
| Chest Press Machine | 10–12 | 2.5 | 150 | Total |
| Incline Chest Press Machine | 12–15 | 2.5 | 150 | Total |
| Wide Grip Lat Pulldown | 10–12 | 5 | 150 | Total |
| Neutral Grip Lat Pulldown | 12–15 | 5 | 150 | Total |
| Seated Cable Row | 12–15 | 5 | 150 | Total |
| One-Arm DB Row | 10–12 | 2 | 120 | Per hand |
| Shoulder Press Machine | 10–12 | 2.5 | 120 | Total |
| Seated DB Shoulder Press | 10–15 | 2 | 120 | Per hand |
| Standing Lateral Raises | 15–18 | 1 | 90 | Per hand |
| DB Biceps Curl | 12–15 | 2 | 90 | Per hand |
| Hammer Curl | 10–12 | 2 | 90 | Per hand |
| Triceps Pushdown (bar) | 10–15 | 2.5 | 90 | Total |
| Triceps Rope Pushdown | 10–12 | 2.5 | 90 | Total |
| Leg Press | 12–15 | 5 | 180 | Total |
| 45° Incline Leg Press | 12–15 | 5 | 180 | Plates only |
| Goblet Squat | 10–15 | 2 | 120 | Total |
| Seated Leg Curl | 10–12 | 2.5 | 120 | Total |
| Leg Extension | 12–15 | 2.5 | 90 | Total |
| Standing Calf Raises | 15–18 | 4 | 90 | Total |
| Total Abdominal | 10–15 | 5 | 90 | Total |

("Chest Press" in the plan table is "Chest Press Machine"; "Incline Chest Press" is "Incline Chest Press Machine".)

### Alternatives for swapping
- Chest: DB Bench Press, Incline DB Press
- Back: Assisted Pull-up, Chest-Supported DB Row
- Side delts: Seated Lateral Raises, Cable Lateral Raises
- Biceps: Seated Curl, Cable Curl
- Triceps: Overhead DB Extension
- Quads: Hack Squat, Single-Leg Extension
- Hamstrings: Lying Leg Curl
- Calves: Seated Calf Raises, Calf Raises on the leg press
- Abs: Cable Crunch, Reverse Crunch (lying on the floor)

Never suggest deadlifts or the hip abduction and adduction machines.

## Data model
| Entity | Main fields |
|---|---|
| Exercise | name, muscle group, equipment, load type, rep range, step, rest, floor exercise, archived |
| Plan and PlanDay | name, weekday, ordered exercises with planned sets and optional overrides |
| Workout | plan day, start, end, status (open or done), notes |
| WorkoutExercise | exercise, order, notes, machine, suggestion shown, whether it was accepted |
| WorkoutSet | order, type, weight in kg, reps, RIR (may be blank), completed at |
| Cardio | workout (optional), date, type, minutes, speed, incline |
| BodyMeasurement | date, weight or waist, approximate |
| DailyNutrition | date, items with protein and calories, steps |
| Goal | start weight, target range, target date, daily targets, weekly cardio |

- Give each record a stable UUID and an updated-at time, so import and sync never create duplicates.
- Store weights in kg and convert only for display.
- Archive an exercise that has history. Do not delete it.

## Importing the web log
The existing data sits in the database of the web log, in four collections: workouts, weights, days and meta.
- An RIR of 2.5 means "2–3" and 3.5 means "3–4". Keep the half value and show the range.
- A blank RIR means it was not recorded. Do not turn it into 0.
- Weights marked approx have estimated dates and stay marked as approximate.
- Import the notes as they are. Several explain sets that were not recorded.
- Read the log again just before the final import, because it is still in use.

(Owner decision: the web-log import is deferred; see docs/DECISIONS.md. JSON backup/restore is still built.)

## Technical choices
- App: Swift and SwiftUI, for iPhone only, with iOS 26 as the minimum.
- Storage: SwiftData on the device, in an App Group so that widgets can read it. Keep the models compatible with CloudKit from the first version.
- Apple frameworks: Swift Charts, ActivityKit, WidgetKit, App Intents, HealthKit and UserNotifications.
- Dependencies: none from third parties unless the README gives a reason.
- Structure: keep progression, records and trend calculations in a separate Swift package with no UI code.
- Privacy: no analytics, tracking or server. Health data stays on the device and in the user's own iCloud.
- Timer: store the end time, not a running count, so it stays right after the app is suspended.

## Design
- Each workout keeps its weight-plate colour: Upper A red #C8202F, Lower A blue #1550C0, Upper B yellow #F4B400, Lower B green #0B7A3E.
- Weight and reps are the largest things on the logging screen. Controls are at least 44 pt and sit within thumb reach.
- The owner changed the colours on 1 Jan 2027: the values above stay as the stored identity of a plate, what is drawn is docs/DESIGN.md section 2.
- Colour never carries a state alone. Support VoiceOver, Dynamic Type and Reduce Motion.

## Build order
1. Models, plan seed, and the progression package with its tests.
2. Today, workout logging and crash recovery.
3. Rest timer with Live Activity and alerts.
4. Import, export and restore.
5. History, records, charts and body weight.
6. Plan editor, Hebrew and accessibility.
7. A week of real use on the phone, then Release 2.

## Tests
- Unit tests for each progression rule, including blank RIR, missing sets, assisted exercises and a first-ever exercise.
- Unit tests for weekly averages, weight trend, records and unit conversion.
- Import tests that compare every set with the source, and check that importing twice adds nothing.
- UI tests for logging a workout, swapping an exercise, and force-quitting then resuming.
- Date tests for a workout that crosses midnight and for clock changes in Israel.
