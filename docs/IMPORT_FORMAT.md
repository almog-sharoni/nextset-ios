# The NextSet backup format

This document describes the JSON file that NextSet exports and restores, field by field, and how the old
web log can later be converted into it.

The code is in `Packages/LiftCore/Sources/LiftCore/Backup/`:

| File | What it does |
|---|---|
| `BackupDocument.swift`, `BackupContents.swift` | The document and its normal form. |
| `BackupCoder.swift`, `BackupJSON.swift`, `BackupDate.swift` | Writing and reading the file. |
| `MergePlan.swift` | Comparing a file with the store before anything is saved. |
| `SetsCSV.swift`, `CSVWriter.swift` | The CSV export of sets (a separate file, for spreadsheets). |

The format version described here is **1** (`BackupDocument.currentSchemaVersion`).

## 1. The file

- One JSON object, UTF-8, no byte order mark, pretty printed with two spaces, object keys sorted, one line
  feed at the end. The same records always give the same bytes.
- Reading is more tolerant than writing: a byte order mark is skipped, keys in any order, any white space.
- **Unknown keys are ignored** at every level, so a file from a newer version of the same format still reads.
- **A missing key or `null`** takes a neutral default (`false`, `""`, `[]`, `0` for an order) or means "not
  recorded" for an optional value. The keys marked *required* below must be present.
- A value of the wrong type (`"reps": "ten"`) refuses the whole file, with the place of the error
  (`workouts[3].exercises[0].sets[2].reps`). Nothing is imported from a damaged file.
- A file whose `schemaVersion` is larger than the app supports is refused before anything else is read
  (`BackupError.unsupportedSchemaVersion`); the user has to update the app.

### Values

| Kind | Written as |
|---|---|
| UUID | String, `"8F2C1D9E-0B6A-4C55-9E0D-3A1B7C2D4E5F"`. Upper or lower case is read. |
| Date | String, ISO 8601 in UTC with at least three fractional digits: `"2026-05-28T20:26:40.125Z"`. |
| Weight | Number, always **kg** (the display unit is a setting). Lengths are cm. |
| Not recorded | The key is left out. Never `0`, never an empty string. |
| Enum | String. An unknown value is read as the fallback given below instead of failing. |

Dates: the app writes UTC with a `Z` and as many fractional digits (three to nine) as it takes to read back
exactly the same moment. When reading it also accepts an offset instead of `Z` (`+03:00`, `+0300`, `+03`), a
missing fraction, and `hh:mm` without seconds. A time without a zone, or a date without a time, is refused,
because it does not name one moment. Seconds are `00` to `59` (no leap second).

`updatedAt` is on every record. It is the time the record was last changed and it decides what a restore
does (section 4). It must be written as stored, never as "now".

## 2. Top level

| Key | Type | Required | Meaning |
|---|---|---|---|
| `schemaVersion` | integer | yes | Version of this format. `1`. |
| `exportedAt` | date | yes | When the file was written. |
| `appVersion` | string | no (`""`) | The version of the app or converter that wrote it. Informational. |
| `exercises` | array of Exercise | no (`[]`) | The exercise library, archived exercises included. |
| `plans` | array of Plan | no | Plans with their days and items. |
| `workouts` | array of Workout | no | Workouts with their exercises, sets and cardio. |
| `cardio` | array of Cardio | no | Cardio that belongs to **no** workout. |
| `bodyMeasurements` | array of BodyMeasurement | no | Body weight and waist. |
| `dailyNutrition` | array of DailyNutrition | no | Nutrition days with their items. |
| `savedFoods` | array of SavedFood | no | Saved foods for quick add. |
| `goals` | array of Goal | no | Goals (normally one). |
| `settings` | object, string → string | no (`{}`) | A snapshot of the app settings. Keys and values are the app's own. |

## 3. Records

Every record has `id` (UUID, required) and `updatedAt` (date, required). They are not repeated in the tables.

### Exercise

| Key | Type | Required | Meaning |
|---|---|---|---|
| `name` | string | yes | Display name. |
| `muscleGroup` | enum | no (`other`) | `chest`, `back`, `shoulders`, `sideDelts`, `rearDelts`, `biceps`, `triceps`, `forearms`, `quads`, `hamstrings`, `glutes`, `calves`, `abs`, `other`. |
| `equipment` | enum | no (`other`) | `machine`, `cable`, `dumbbell`, `barbell`, `kettlebell`, `bodyweight`, `smithMachine`, `band`, `other`. |
| `loadType` | enum | no (`total`) | What the logged weight means: `total`, `perHand`, `perLeg`, `platesOnly`, `assistance`. |
| `repMin`, `repMax` | integer | yes | The rep range. |
| `stepKg` | number | yes | Smallest weight step in kg. |
| `restSeconds` | integer | yes | Default rest. |
| `isFloorExercise`, `isArchived`, `isCustom` | boolean | no (`false`) | Flags. |
| `neverSuggest` | boolean | no (by name) | Never offered as a swap or an alternative. Left out: `true` when the name is a deadlift or a hip abduction / adduction machine (`SeedData.isNeverSuggested(name:)`), else `false`. Such a name is never suggested even when the flag is `false`. |
| `machineSetting` | string | no | Remembered machine name or seat setting. |
| `formNotes` | string | no | Form notes. |
| `videoURL` | string | no | Link to a video. |
| `movementID` | string | no | The figure picked for an own exercise: the id of a MotionKit movement (`leg-press`). An unknown id is kept and shows the muscle badge. |

### Plan

| Key | Type | Required | Meaning |
|---|---|---|---|
| `name` | string | yes | |
| `isActive` | boolean | no (`false`) | The plan in use. |
| `sortOrder` | integer | no (`0`) | Place in the list of plans. |
| `days` | array of PlanDay | no | |
| `blockStartDate` | date | no | Start of the training block. |
| `blockLengthWeeks`, `deloadEveryWeeks` | integer | no | Block length and deload rhythm. |

**PlanDay**

| Key | Type | Required | Meaning |
|---|---|---|---|
| `name` | string | yes | "Upper A". |
| `weekday` | integer | no | 1 = Sunday … 7 = Saturday. Left out: no fixed weekday. |
| `colorHex` | string | no (`""`) | `"#C8202F"`. |
| `sortOrder` | integer | no (`0`) | Place within the plan. |
| `items` | array of PlanItem | no | |

**PlanItem**

| Key | Type | Required | Meaning |
|---|---|---|---|
| `exerciseID` | UUID | yes | An Exercise of `exercises`. |
| `order` | integer | no (`0`) | Place within the day. |
| `plannedSets` | integer | yes | |
| `repMinOverride`, `repMaxOverride`, `restSecondsOverride` | integer | no | Overrides of the exercise's values for this day. |
| `stepKgOverride` | number | no | |
| `supersetGroup` | integer | no | Items of a day with the same number form a superset. |

### Workout

| Key | Type | Required | Meaning |
|---|---|---|---|
| `startedAt` | date | yes | The workout's day is the local day of this moment. |
| `endedAt` | date | no | Left out while the workout is open. |
| `status` | enum | no | `open` or `done`. Left out or unknown: `done` when the workout has an `endedAt`, else `open`. |
| `planDayID` | UUID | no | The PlanDay it was started from. |
| `name`, `colorHex` | string | no (`""`) | Copies taken from the plan day, so history survives plan edits. |
| `notes` | string | no (`""`) | Free text. |
| `notFeelingWell`, `isDeload` | boolean | no (`false`) | |
| `averageHeartRate` | number | no | Beats per minute. |
| `exercises` | array of WorkoutExercise | no | |
| `cardio` | array of Cardio | no | Cardio done during this workout. |

**WorkoutExercise**

| Key | Type | Required | Meaning |
|---|---|---|---|
| `exerciseID` | UUID | yes | An Exercise of `exercises`. |
| `order` | integer | no (`0`) | Place within the workout. |
| `notes` | string | no (`""`) | Notes for this exercise in this workout. |
| `machine` | string | no | Machine name or seat setting used. |
| `plannedSets`, `repMin`, `repMax`, `restSeconds` | integer | yes | The values in effect in this workout. |
| `stepKg` | number | yes | |
| `supersetGroup` | integer | no | |
| `isFromPlan` | boolean | no (`true`) | `false` for an exercise added during the workout. |
| `suggestion` | object | no | The suggestion that was shown: `kind` (`increase`, `hold`, `firstTime`), `weightKg`, `repsLow`, `repsHigh`, `reason` (an object with a `code` and the numbers behind it), `alternativeWeightKg`, `exceedsRecommendedIncreases`, `basedOnWorkoutID`, `comparedSameDay`. A suggestion that cannot be read is dropped, it never fails the file. A converter leaves it out. |
| `suggestionAccepted` | boolean | no | |
| `sets` | array of Set | no | |

**Set**

| Key | Type | Required | Meaning |
|---|---|---|---|
| `order` | integer | no (`0`) | Place within the exercise. |
| `type` | enum | no (`working`) | `warmup`, `working`, `drop`, `failure`. |
| `weightKg` | number | no | Left out: not recorded. |
| `reps` | integer | no | Left out: not recorded. |
| `rir` | number | no | Reps in reserve, 0 to 4 in steps of 0.5. `2.5` means "2–3", `3.5` means "3–4", `4` means "4 or more". **Left out: not recorded. A blank RIR is never written as `0`.** |
| `completedAt` | date | no | When the set was marked done. A set without it counts as not done. |

### Cardio

| Key | Type | Required | Meaning |
|---|---|---|---|
| `date` | date | yes | |
| `workoutID` | UUID | no | Inside a workout it is that workout's id. In the top-level `cardio` array it is left out. |
| `type` | string | no (`other`) | `walk`, `run`, `treadmill`, `bike`, `elliptical`, `stairs`, `rower`, `swim`, `other`, or any custom text. |
| `minutes`, `speedKmh`, `inclinePercent` | number | no | |
| `notes` | string | no (`""`) | |

### BodyMeasurement

| Key | Type | Required | Meaning |
|---|---|---|---|
| `date` | date | yes | |
| `kind` | enum | no (`weight`) | `weight` (kg) or `waist` (cm). An unknown value is read as `other`: the record is kept and written back as `other`, and no calculation uses it. |
| `value` | number | yes | |
| `isApproximate` | boolean | no (`false`) | The value or its date is an estimate. |
| `note` | string | no (`""`) | |

### DailyNutrition

| Key | Type | Required | Meaning |
|---|---|---|---|
| `dayKey` | string | yes | The local day, `"2026-05-28"`. |
| `steps` | integer | no | |
| `items` | array of NutritionItem | no | |

**NutritionItem:** `name` (string, `""`), `proteinGrams` (number, optional), `calories` (number, optional),
`loggedAt` (date, required).

### SavedFood

`name` (string, required), `proteinGrams` (number, optional), `calories` (number, optional).

### Goal

All optional: `startWeightKg`, `startDate`, `targetMinKg`, `targetMaxKg`, `targetDate`, `dailyProteinGrams`,
`dailyCalories`, `dailySteps`, `weeklyCardioMinutes`.

## 4. A small example

Synthetic data. One exercise, one workout with two sets (the second without an RIR) and one approximate
weight. This is exactly what the app writes for these records.

```json
{
  "appVersion": "1.0 (1)",
  "bodyMeasurements": [
    {
      "date": "2026-05-28T04:30:00.000Z",
      "id": "00000000-0000-0000-0000-000000000800",
      "isApproximate": true,
      "kind": "weight",
      "note": "",
      "updatedAt": "2026-05-28T04:30:05.000Z",
      "value": 92.4
    }
  ],
  "cardio": [],
  "dailyNutrition": [],
  "exercises": [
    {
      "equipment": "machine",
      "id": "00000000-0000-0000-0000-000000000500",
      "isArchived": false,
      "isCustom": false,
      "isFloorExercise": false,
      "loadType": "total",
      "muscleGroup": "chest",
      "name": "Synthetic Press",
      "neverSuggest": false,
      "repMax": 12,
      "repMin": 10,
      "restSeconds": 150,
      "stepKg": 2.5,
      "updatedAt": "2026-05-01T08:00:00.000Z"
    }
  ],
  "exportedAt": "2026-05-28T21:00:00.000Z",
  "goals": [],
  "plans": [],
  "savedFoods": [],
  "schemaVersion": 1,
  "settings": {
    "weightUnit": "kg"
  },
  "workouts": [
    {
      "cardio": [],
      "colorHex": "#C8202F",
      "endedAt": "2026-05-28T18:10:00.000Z",
      "exercises": [
        {
          "exerciseID": "00000000-0000-0000-0000-000000000500",
          "id": "00000000-0000-0000-0000-000000000200",
          "isFromPlan": true,
          "notes": "",
          "order": 0,
          "plannedSets": 3,
          "repMax": 12,
          "repMin": 10,
          "restSeconds": 150,
          "sets": [
            {
              "completedAt": "2026-05-28T17:05:10.250Z",
              "id": "00000000-0000-0000-0000-000000000101",
              "order": 0,
              "reps": 12,
              "rir": 2.5,
              "type": "working",
              "updatedAt": "2026-05-28T17:05:10.250Z",
              "weightKg": 40.0
            },
            {
              "completedAt": "2026-05-28T17:08:02.000Z",
              "id": "00000000-0000-0000-0000-000000000102",
              "order": 1,
              "reps": 10,
              "type": "working",
              "updatedAt": "2026-05-28T17:08:02.000Z",
              "weightKg": 42.5
            }
          ],
          "stepKg": 2.5,
          "updatedAt": "2026-05-28T17:08:02.000Z"
        }
      ],
      "id": "00000000-0000-0000-0000-000000000001",
      "isDeload": false,
      "name": "Upper A",
      "notFeelingWell": false,
      "notes": "אימון טוב",
      "startedAt": "2026-05-28T17:00:00.000Z",
      "status": "done",
      "updatedAt": "2026-05-28T18:10:00.000Z"
    }
  ]
}
```

The smallest file that restores is `{"schemaVersion": 1, "exportedAt": "2026-05-28T21:00:00Z"}`.

## 5. Normal form

The order of the arrays in a file carries no meaning. Before a document is written or compared it is put
in normal form (`BackupContents.canonicalized()`):

1. **One record per UUID and kind.** If a UUID occurs twice, the occurrence with the newer `updatedAt` is
   kept (equal times: the first one read). Children follow the newer occurrence of their parent, as in a
   restore (section 6, rule 4): when a parent occurs twice and one occurrence is strictly newer, its list
   of children stands and a child that only the older occurrence lists is dropped; with equal times the
   children of both are kept.
2. **Cardio sits where it belongs.** An entry inside a workout gets that workout's id as `workoutID`. An
   entry of the top-level array whose `workoutID` names a workout of the same file moves into that workout;
   any other top-level entry has no `workoutID`.
3. **Fixed order.** Exercises and saved foods by name (by UTF-8 bytes), plans by `sortOrder`, workouts by
   `startedAt`, cardio and measurements by `date`, nutrition days by `dayKey`, nutrition items by
   `loggedAt`, goals by UUID; ties by UUID. Plan days, plan items, workout exercises and sets by
   `sortOrder` / `order`; children with the same value keep the order of their array.
4. **The order is stored in the records.** When two children of one parent have the same `sortOrder` /
   `order`, all children of that parent are numbered 0, 1, 2, … in the order of rule 3. `updatedAt` is not
   changed. Lists without a tie keep their numbers, gaps included.

So a converter may write its top-level arrays in any order, and `order` values need not be 0, 1, 2 … as long
as they sort the way the sets were done. A converter that leaves `order` / `sortOrder` out (every child
reads 0) gets the order of its arrays, written into the records by rule 4; then the order of the children
inside their parent does carry meaning.

## 6. What a restore does

A restore never writes blindly. `MergePlan.make(document:existing:)` compares the file with the records
in the store and returns the counts the user confirms (per kind: new, updated, unchanged, skipped because
the local record is newer, removed) and the exact records to write. The rule:

1. Records are matched by **kind and UUID**, at every depth. Contents are never compared, only `updatedAt`.
2. Not in the store: **added**.
3. In both: the version with the newer `updatedAt` wins. The file's version wins only when it is strictly
   newer (**updated**); equal times mean **unchanged**; a newer record in the store is kept (**skipped**).
   Which parent a record belongs to is part of its version, so a set that was moved to another exercise
   follows its newer version and never exists twice.
4. **Children follow their newer parent.** A plan owns its days, a day its items, a workout its exercises
   and cardio, a workout exercise its sets, a nutrition day its items.
   - The file's version of the parent is newer: children that the file no longer lists are **deleted from
     the store together with the parent update**, with everything below them.
   - The store's version of the parent is newer: children that only the file has are not added.
   - Both have the same `updatedAt`: nothing is deleted, children that only the file has are added.
5. **Top-level records are never deleted** by a restore. A workout deleted in the app after the backup
   was made comes back as *new*; the summary shows it before anything is saved.
6. **Settings** have no time stamps: a value of the file replaces a different value in the store; settings
   only the store has are left alone.
7. **At most one plan is active afterwards.** When the merged records hold more than one active plan, the
   one with the newest `updatedAt` stays active (equal times: the one that is active in the store, then the
   smaller UUID) and the others are written with `isActive: false`. A restore never makes a plan active.
8. **At most one workout is open afterwards.** When the merged records hold more than one open workout,
   the one that is open in the store stays open (several: the one started last); when none was open in the
   store, the one started last stays. The others are written as `done`, with `endedAt` = the time their
   last set was marked done, or `startedAt` when no set is done. Their sets are not changed.

Rules 7 and 8 do not change `updatedAt`. The plans and workouts they change are among the records to write
and are named in `MergePlan.deactivatedPlanIDs` and `MergePlan.closedWorkoutIDs`, so the confirmation
screen can say so.

Two consequences:

- **Restoring the same file twice changes nothing the second time**, and restoring into an empty store
  and exporting again gives the same bytes apart from `exportedAt` (for a file that is in normal form and
  holds at most one active plan and one open workout).
- **The built-in exercises and the example plan** are seeded with the fixed time stamp
  `1970-01-01T00:00:00Z` (`SeedData.seedUpdatedAt`), so every version of them in a file that was ever
  edited is newer and wins over a freshly seeded install.
- Whoever writes records must **set `updatedAt` on a record when one of its own fields changes, and on the
  parent when a child is added to it or removed from it** (and on a child that is moved to another parent).
  Without the second part, rule 4 cannot tell "deleted on purpose" from "not there yet".

Records are matched by UUID only. Two nutrition days with the same `dayKey` but different UUIDs, or two
goals, are two records to a restore.

## 7. The CSV export of sets

Separate from the backup and not importable: one row per set for a spreadsheet, RFC 4180 quoting, UTF-8
with an optional byte order mark (on by default, so that Excel shows Hebrew correctly), CRLF line ends.
Columns: workout date (local, `2026-05-28T20:26:40`), workout, exercise, set number, type, weight in kg,
reps, RIR, completed at (local), exercise notes, workout notes, machine. A value that was not recorded is
an empty cell, never `0`; a blank RIR stays blank and `2.5` stays `2.5`.

## 8. Converting the old web log (deferred)

The owner deferred the web-log import (docs/DECISIONS.md, D-003). Nothing of the web log is in the app or
in this repository, and its data could not be read while the app was built. **The schema of the web log is
therefore not described here and must not be guessed.** What is known comes from docs/SPEC.md:

- the data sits in the web log's database in four collections: `workouts`, `weights`, `days` and `meta`;
- an RIR of 2.5 means "2–3" and 3.5 means "3–4";
- a blank RIR means it was not recorded;
- weights marked approx have estimated dates;
- several notes explain sets that were not recorded;
- the log is still in use.

Because the restore path is keyed by UUID and shows a summary before saving, the later import needs no new
code in the app: only a converter that reads the four collections and writes one file in the format above.
The app then restores that file like any backup.

### Mapping rules

These are the rules the converter has to follow. Where a rule says "the log's …", the actual field has to
be looked up in the log when the converter is written.

| From the web log | Into the backup | Rule |
|---|---|---|
| `workouts` | `workouts`, with nested `exercises` and `sets`; the exercises they use in `exercises` | One Workout per logged workout, sets in the order they were done. |
| `weights` | `bodyMeasurements` with `kind: "weight"` | One record per logged weight, in kg. |
| `days`, `meta` | not decided | The specification names these collections but not their content. Decide when the content is known, and do not create records for content that is not there. |

**RIR.** Keep the half value: the log's 2–3 is `"rir": 2.5` and 3–4 is `"rir": 3.5`. The app shows them as
the ranges "2–3" and "3–4". A blank RIR is written by **leaving the `rir` key out**. It is never `0`: zero
means "no reps left" and would change what the progression rules do.

**Values that were not recorded.** The same holds for a weight or a rep count that is missing: leave the
key out. Do not copy a value from a neighbouring set and do not write `0`. Do not create sets that the log
does not have; where a note explains that sets were not recorded, the note is the record of it.

**Approximate weights.** A weight marked approx becomes a BodyMeasurement with `"isApproximate": true`
and keeps the value and the (estimated) date the log gives it. The app includes such values in averages
and marks them.

**Notes.** Import them as they are, into `notes` of the workout or of the workout exercise they belong
to: the same characters, Hebrew included, no trimming, no translation, no splitting into fields.

**Exercises.** Every `exerciseID` must point to an Exercise in the file's `exercises` array. For an
exercise that is in the app's built-in library, use the library's UUID (`SeedData.exerciseLibrary`), so
that history lands on the exercise the plan uses. For any other exercise write a new Exercise record with
`"isCustom": true`. `repMin`, `repMax`, `stepKg` and `restSeconds` are required and are settings, not
history; take them from the plan the log describes, and where the log does not say, they have to be chosen
with the owner, not made up by the converter.

**Stable UUIDs.** Derive each record's UUID from the identity the record has in the web log (for example
a name-based UUID over the collection name and the log's own key), not from a random generator. Converting
the log twice must give the same UUIDs; then importing twice adds nothing.

**`updatedAt`.** Required on every record, and it decides who wins (section 6). Use the log's own
modification time if it has one; otherwise a time taken from the record itself (the workout's date for a
workout and everything in it, the weight's date for a weight). **Do not use the time of the conversion**: a
second conversion would then look newer than everything edited in the app since the first import and
would overwrite it.

**Reading the log again before the final import.** The log is still in use, so the converter has to run
once more just before the switch. With stable UUIDs the restore summary then shows new workouts as *new*.
A record that was *changed* in the log after a first import is only taken if its `updatedAt` is newer than
the one imported before; if the log keeps no modification times, either do the final import into a store
that has no earlier import, or have the converter give changed records a later `updatedAt` by comparing
with its previous output.

**Times.** Every date in the file is a moment in UTC. Convert the log's local times with the time zone
the log was kept in. If the log has only a calendar day for a workout, a time of day has to be chosen;
noon local time keeps the workout on the right day in every season, and the choice belongs in the
converter's notes. `completedAt` marks a set as done: for a logged set without a time of its own, use the
workout's time, so that the set counts as done.

**Weights.** kg. If the log holds another unit anywhere, convert before writing.

### Checking a conversion

The checks the specification asks for (docs/SPEC.md, "Tests"), done on the converted file:

1. `BackupCoder.decode` reads it without error.
2. Every set of the log is compared with its Set record: weight, reps, RIR (blank stays blank), order,
   notes of its exercise and workout.
3. `MergePlan.make(document:existing:)` against an empty store counts every record as new; applying it and
   making the plan again counts zero changes.
