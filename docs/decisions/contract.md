# Decisions: contract (LiftCore package skeleton and canonical value types)

### Which keys are required when decoding a record
**Question:** Backups from older versions must restore, so decoding has to tolerate missing keys. Which keys
may be missing?
**Choice:** A missing key (or an explicit `null`) takes a neutral default: `false`, `""`, `[]`, `0` for
`order`/`sortOrder`, `nil` for optionals, the enum's fallback for enums. Required are only `id` and
`updatedAt` on every record, plus the keys that identify the record or have no neutral value:
`ExerciseRecord` name, repMin, repMax, stepKg, restSeconds; `PlanRecord`, `PlanDayRecord`, `SavedFoodRecord`
name; `PlanItemRecord` exerciseID, plannedSets; `WorkoutRecord` startedAt; `WorkoutExerciseRecord`
exerciseID, plannedSets, repMin, repMax, restSeconds, stepKg; `CardioRecord` date; `BodyMeasurementRecord`
date, value; `DailyNutritionRecord` dayKey; `NutritionItemRecord` loggedAt.
**Why:** "Never invent data": LiftCore does not make up an identity, a time stamp, a rep range, a weight step
or a measured value. All of these have existed since the first version, so no real backup lacks them.

### No default rep range, step or rest time in the initializers
**Question:** Should `ExerciseRecord.init` default repMin/repMax/stepKg/restSeconds for custom exercises?
**Choice:** No. They are required parameters, like muscleGroup, equipment and loadType. Only flags (`false`),
notes (`""`), lists (`[]`) and optionals (`nil`) have defaults. The screen that creates a custom exercise
chooses its own starting values.
**Why:** A silent default in the value type would be invented data that nobody chose on purpose.

### A value of the wrong type still fails decoding
**Question:** Should `"reps": "twelve"` be dropped quietly or refuse the file?
**Choice:** It throws. Leniency covers missing keys, unknown keys and unknown enum values only.
**Why:** Simpler, and refusing a corrupt file is safer than silently losing a logged value.

### An unreadable suggestion becomes nil
**Question:** `WorkoutExerciseRecord.suggestion` is a nested object whose shape may still change. What if it
cannot be decoded?
**Choice:** It becomes `nil`; the rest of the workout exercise (sets included) decodes normally.
**Why:** The suggestion is advice shown at the time, not logged data. "Never lose a logged set" outranks it.

### Unknown workout status decodes to open
**Question:** What is the fallback for an unknown `WorkoutStatus`?
**Choice:** `WorkoutStatus.unknownFallback` is `.open`, as the task brief lists. When a workout is decoded,
an unknown or missing `status` becomes `.done` if the workout has an `endedAt`, and `.open` otherwise
(changed after review: a finished workout with a status this version does not know was read as open).
**Why:** An open workout is offered again for finishing, so nothing is hidden; a workout that has an end was
finished, whatever a newer version calls its state. A merge keeps at most one workout open (`backup.md`,
"One active plan and one open workout after a merge").

### Unknown measurement kind decodes to other
**Question:** What is the fallback for an unknown `MeasurementKind`?
**Choice:** `MeasurementKind.other` (changed after review: it was `.weight`, so a body-fat value written by
a newer version would have entered the body-weight averages). A measurement of kind `.other` is kept through
a restore and an export and is used by no calculation. A **missing** `kind` key still decodes to `.weight`,
the kind of a plain weigh-in row.
**Why:** "Do not invent history, weights or results." A number of an unknown kind is not a body weight.

### Unknown set type decodes to working
**Question:** What is the fallback for an unknown `SetType`?
**Choice:** `.working`, as the task brief lists.
**Why:** A set of a type this version does not know is kept and shown as a normal set. Known side effect: it
then counts towards progression.

### LiftRecord protocol
**Question:** ARCHITECTURE 3.1 lists the records but no common protocol. Backup merge, sync and undo all need
"any record with id and updatedAt".
**Choice:** Added `public protocol LiftRecord: Codable, Hashable, Sendable, Identifiable where ID == UUID`
with `id` and `updatedAt` (both settable). All thirteen records conform.
**Why:** Lets generic code be written once. It adds no field and changes no JSON.

### LenientStringEnum protocol
**Question:** Nine enums need the same "unknown raw value does not throw" decoding.
**Choice:** One public protocol `LenientStringEnum` with `static var unknownFallback`, a shared
`init(from:)` and `init(lenient: String?)` (for raw strings read from SwiftData).
**Why:** One implementation, one place to test, and LiftData gets the same rule for stored raw strings.

### JSON shape of SuggestionReason
**Question:** Swift's synthesized Codable for enums with associated values is verbose
(`{"missingSets":{"done":2,"planned":3}}`) and throws on unknown cases.
**Choice:** Hand-written flat format with a stable `code`: `{"code":"missingSets","done":2,"planned":3}`.
An unknown code, or a known code with missing values, decodes to `.unspecified` (UI shows no reason line).
**Why:** Stable in backups, tolerant of reasons added later, easy to read in an exported file.

### SuggestionKind.increase for assistance exercises
**Question:** For assistance exercises progress means less weight. Is that a separate kind?
**Choice:** No. `.increase` means "one progression step"; for `LoadType.assistance` the suggested weight is
one step lower. `LoadType.lessWeightIsProgress` tells the two apart.
**Why:** Simpler: rule 7 (at most two increases per workout) then counts both the same way.

### Rule 6 keeps the previous weight in one place
**Question:** Should `SuggestionReason.increaseTooHard` also carry the previous weight?
**Choice:** No. It is only in `Suggestion.alternativeWeightKg`.
**Why:** One source of truth; the UI line reads both from the same `Suggestion`.

### Ordering helpers sort by the order field, stably
**Question:** Arrays inside records (`sets`, `exercises`, `days`, `items`) have an array order and an
`order`/`sortOrder` field. Which one counts?
**Choice:** The field. `orderedSets`, `orderedExercises`, `orderedDays` and `orderedItems` sort by it and
keep the array order for equal values; `doneSets`, `workingSets`, `doneWorkingSets` and `notDoneSets` build
on `orderedSets`. The stored arrays are never reordered.
**Why:** SwiftData relationships are unordered, so the field is the only reliable order; a stable sort keeps
records that have no order (all `0`) as they were written.

### Workout duration is never negative
**Question:** What is `WorkoutRecord.duration` when `endedAt` is before `startedAt` (clock changed)?
**Choice:** `0`. It is `nil` while there is no end time. `elapsed(at:)` follows the same rule.
**Why:** A negative duration has no meaning on any screen.

### Dates are encoded by the encoder's strategy
**Question:** Should records format their own dates?
**Choice:** No. Records use `Date` and leave the format to the `JSONEncoder`/`JSONDecoder` strategy chosen by
the Backup module.
**Why:** Simpler, and phone to watch transfer can use a different strategy. Note for the Backup module: the
built-in `.iso8601` strategy drops fractions of a second, so a restored record only equals the original if
time stamps are whole seconds or the strategy keeps fractions.
