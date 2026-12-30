# Decisions: session (LiftCore Session and WeeklyReview modules)

## Starting a workout

### The prefill uses the same session as the suggestion
**Question:** "Prefilled from the last session" - which one, when the last time was a planned lighter week?
**Choice:** The reference is the one `ProgressionEngine` uses (`ProgressionEngine.referenceSessions`): the
last session of the exercise on the same plan day, else the last one anywhere, lighter-week sessions left
out. An exercise that was only ever done in lighter weeks starts blank. An exercise that the workout lists
more than once is compared block by block (see `corefix.md`).
**Why:** The card shows "last time" and the suggestion side by side; they must talk about the same session.
A lighter week is not a level to return to.

### What the working sets are prefilled with
**Question:** Which values go into the planned working sets?
**Choice:** Suggestion is an increase within the two recommended per workout, or the workout is a lighter
week: every working set gets the suggested weight and the bottom of the rep range. Otherwise set *i* gets the
weight and reps of working set *i* of the reference session; that includes an increase flagged
`exceedsRecommendedIncreases` (rule 7), which is shown with its notice and written only by
`WorkoutEditor.applySuggestion` (changed after review, see `corefix.md`). Fewer sets last time than planned: the extra sets repeat the last working set. More sets
last time: only the first planned number. No reference: weight and reps are `nil`. RIR is never prefilled and
`completedAt` is `nil`.
**Why:** A set that matches last time needs one tap (RIR, done). After an increase the old reps do not apply.
Nothing is invented when there is no history.

### Warm-ups come back, drop and failure sets do not
**Question:** The reference session had warm-up, drop or failure sets. Are they recreated?
**Choice:** Warm-up sets are recreated first, as warm-ups, with their weight and reps (also when the
suggestion is an increase or a lighter week: a warm-up is not scaled). Drop and failure sets are not
recreated when starting from the plan.
**Why:** Warm-ups are a routine that repeats. A drop or failure set is a decision of the moment; prefilled
it would be saved by one accidental tap. Repeating a past workout is different, see below.

### A plan item whose exercise is missing is skipped
**Question:** A plan item (or an exercise of a past workout) points at an exercise that is not in the
library given to the builder.
**Choice:** It is skipped; the other exercises keep their order. Archived exercises are still started (the
plan names them).
**Why:** Without the exercise there is no load type, rep range or name. A workout entry that the screen
cannot show is worse than a missing one.

### Captured values are made safe
**Question:** What if the plan holds 0 planned sets, a reversed rep range or a negative rest?
**Choice:** Planned sets are at least 1, a reversed rep range is swapped, rest is at least 0, a machine text
of only spaces is `nil`. With no planned number at all the default is `WorkoutBuilder.defaultPlannedSets` (3).
**Why:** The builder must not produce a record the screens or the engine cannot handle.

### Repeating a past workout
**Question:** What does "the same exercises, prefilled from that past workout" copy?
**Choice:** A new open workout with the past one's plan day, name and colour. Each exercise keeps its
captured planned sets, rep range, rest, step, superset group and `isFromPlan`. Its sets are the **done** sets
of the past workout, all types, with weight and reps, not done, no RIR; an exercise that had no done sets
gets its planned number of blank sets. The machine is the exercise's remembered setting, else the past
entry's. A suggestion is computed and stored but not applied to the sets. Notes, cardio, heart rate and the
two condition flags are not copied (the flags are parameters).
**Why:** "Repeat" means the same session again, drop sets included. The suggestion stays visible and
"apply" is one tap.

## Editing a workout

### Swap: keep the old exercise if it has done sets
**Question:** What happens to the exercise being replaced mid-workout?
**Choice:** If it has at least one done set it stays, with its done sets as they are, and the new exercise
is inserted right after it (`ExerciseSwap.keptOriginal == true`); its sets that are not done are removed
(changed after review: in a superset the rounds that are left belong to the new entry, so "continue with"
names the new exercise). Otherwise it is replaced in place. The new entry takes the old
one's position, planned set count and superset group, the new exercise's own rep range, rest, step and
machine, `isFromPlan == false`, and is prefilled like any started exercise. Values typed but not marked done
do not keep the old exercise. The plan is never changed.
**Why:** Logged sets are never lost. Numbers that were only typed belong to an exercise the user is leaving.

### An added exercise
**Question:** How many sets, and which values, for an exercise added outside the plan?
**Choice:** It goes last, `isFromPlan == false`, with the exercise's own rep range, rest and step. Planned
sets: the caller's number, else the planned number of its last session, else 3. Prefill and suggestion as
for a started exercise.
**Why:** The exercise has no plan item; its own history is the best source.

### History for later additions is read before the workout's start
**Question:** An exercise is added 40 minutes into the workout. Which history counts?
**Choice:** Workouts that started before this workout's `startedAt`, as for the exercises it started with.
**Why:** One reference point per workout; a workout never refers to itself.

### "At most two increases" is re-applied after every structural change
**Question:** Rule 7 depends on the order of the exercises. What when the order changes?
**Choice:** After add, swap, remove, restore, reorder and the two condition switches,
`ProgressionEngine.limitIncreases` runs again. An exercise whose flag changes gets a new `updatedAt`. Add and
swap (which read the history anyway) also move the untouched sets of an exercise whose increase has just
become the third one back to last time's values. Remove, restore and reorder only move the flag; they cannot
raise the number of increases the app wrote by itself above two (see `corefix.md`).
**Why:** The flag is stored on the record; it must not go stale.

### Removing leaves gaps in `order`, inserting renumbers
**Question:** Are `order` values renumbered after a removal?
**Choice:** No. A removal leaves the gap, so `restoreExercise` / `restoreSet` put the removed record back
exactly where it was: undo. When something else has taken that `order` in the meantime (an add, a swap or a
move between the removal and the undo), the record is inserted before the first record whose `order` is not
smaller than its own and the list is renumbered 0…n-1 (changed after review: `order` values stay unique).
Inserting or moving renumbers 0…n-1 and stamps only the records whose order changed.
**Why:** Fewer changed records means smaller sync and merge differences, and undo is exact. Two records
with one `order` would leave their sequence to the array order, which a backup does not promise to keep.

### What gets a new `updatedAt`
**Question:** "Bump updatedAt on everything they change" - how far up?
**Choice:** A record whose own fields change is stamped. Adding or removing a child stamps the parent
(set → its exercise, exercise → the workout). Editing a set stamps only the set. A call that changes
nothing (unknown id, already in that state) returns the workout exactly as it was given.
**Why:** `updatedAt` decides merges per record; stamping the whole tree on every tap would make every
record look changed.

### A new set copies the type too
**Question:** `addSet` "copies the previous set's weight/reps/type".
**Choice:** It copies weight, reps and type of the last set in order (or takes the given type); RIR is `nil`
and it is not done. With no sets it is a blank working set.
**Why:** As specified; adding after a drop set most often means another drop set, and the type is one tap
to change.

### Edited values are cleaned
**Question:** What does `updateSet` do with impossible values?
**Choice:** RIR is normalized (`RIR.normalized`); a weight that is not finite or is negative becomes `nil`;
negative reps become `nil`. The closure cannot change `id`, `order` or `updatedAt`. `updateExercise` protects
`id`, `exerciseID`, `order`, `sets` and `updatedAt` the same way.
**Why:** Unknown is `nil`; structure changes go through the functions that keep order and stamps right.

### Marking a done set done again does nothing
**Question:** `markSetDone` on a set that is already done or does not exist.
**Choice:** The workout is returned unchanged with `.noRest`; `completedAt` is not moved.
**Why:** A double tap must not restart the rest timer or change the time of the set.

### Applying a suggestion and `suggestionAccepted`
**Question:** What do `applySuggestion` and `acceptAlternative` change?
**Choice:** `applySuggestion` writes the suggested weight into the working sets that are not done (and the
bottom of the range as reps when it is an increase or a lighter week) and sets `suggestionAccepted = true`.
It is the one way an increase beyond the recommended two gets into the sets.
`acceptAlternative` writes the alternative weight (the previous one), leaves reps, and sets
`suggestionAccepted = false`. Done sets are never touched. If `suggestionAccepted` is still `nil` at finish,
`finish` derives it: `true` when a done working set is at the suggested weight, `false` when none is, `nil`
when there is no suggested weight or no done working set with a weight.
**Why:** The field records what the user did about the suggestion even if they just typed the weight.

### Switching "not feeling well" or the lighter week mid-workout
**Question:** The suggestions change. What happens to the sets?
**Choice:** The suggestion of every exercise is recomputed, also of one that is missing from the library
passed in (it is read as `LoadType.total`). A working or warm-up set that is not done and still holds a value
the app put there moves to the conservative value for the new suggestion: the lighter weight in a lighter
week, otherwise the weight and reps of last time. A switch never writes an increase: switching "not feeling
well" off brings the increase back as a suggestion, and the lifter takes it with `applySuggestion`. Anything
the user typed, and every done set, stays. `suggestionAccepted` goes back to `nil` when the suggestion
changes materially. (Changed after review, see `corefix.md`.)
**Why:** The switch must be useful mid-workout without overwriting input, and it cannot tell a set it moved
to last time's values from one the lifter typed.

## Swap candidates

### Order and exclusions
**Question:** How are alternatives ordered, and what is left out?
**Choice:** Same muscle group first, by name; then the other groups in `MuscleGroup` order, by name. Left
out: archived, never-suggested (`ExerciseRecord.isNeverSuggested`: the stored flag **or** the name rule
`SeedData.isNeverSuggested(name:)`; changed after review, the flag alone let a deadlift created by hand or
restored from an older file through), exercises already in the workout, floor exercises when the workout is
marked not feeling well. Each carries its last result (same plan day first, lighter weeks left out: the
session the swapped-in exercise is then prefilled from). If the exercise
itself is not in the library, no candidate counts as the same muscle group.
**Why:** SPEC wording; a stable order so the list does not jump.

### Floor exercises are flagged only when not feeling well
**Question:** When does `floorExercises` report anything?
**Choice:** Only when `workout.notFeelingWell`. Each floor exercise in the workout is listed in workout order
with its same-muscle-group, non-floor candidates. The list of alternatives may be empty; the exercise is
flagged anyway, with `hasDoneSets` so the screen can word it.
**Why:** The warning matters even when the library has no replacement.

## Finishing

### Exercises left without sets are removed
**Question:** After dropping the sets that are not done, an exercise has no sets.
**Choice:** It is removed from the workout and reported in `FinishResult.removedWorkoutExerciseIDs`. Kept
sets keep their order numbers. `FinishSummary` announces both numbers before the user confirms.
**Why:** SPEC: a set that is not marked done is not saved. An exercise with nothing saved is noise in history.

### Finishing a workout that is already done keeps its end time
**Question:** Editing a past workout re-uses `finish`. Does `endedAt` move to now?
**Choice:** No: a done workout with an `endedAt` keeps it. Otherwise `endedAt = max(now, startedAt)`.
**Why:** Fixing a typo next week must not turn a one-hour workout into a week-long one.

### Machine settings to remember
**Question:** Which machine texts does `finish` return?
**Choice:** For each exercise that stays in the workout and has a non-empty machine text; when an exercise
appears twice, the later entry wins. An empty text never erases a remembered setting.
**Why:** Remember what was used; forgetting needs an explicit action elsewhere.

## Weekly review

### What counts
**Question:** Which workouts and sets does a week contain?
**Choice:** Done workouts whose start is on a local day of the week (the caller's calendar). "Working sets"
are done sets of type `working`; warm-up, drop and failure sets are not counted. All muscle groups are
listed, zeros included. Sets of an exercise that is not in the library are reported apart
(`unattributedWorkingSets`), not guessed into a group.
**Why:** SPEC says "working sets"; a fixed list keeps the screen stable.

### Done versus planned
**Question:** What is "planned" for a week?
**Choice:** The days of the given plan: each plan day is done when a done workout of that plan day started
in the week. A workout outside the plan, or a second workout of the same plan day, counts in `workoutsDone`
only. No plan: nothing planned.
**Why:** The plan is a list of workouts per week, not of dates.

### Cardio
**Question:** Which entries, and what about entries without minutes?
**Choice:** Standalone entries and the entries inside workouts, counted once per id (the newest `updatedAt`
wins), by the local day of the entry's own date. Missing, negative or non-finite minutes are not summed and
are counted in `entriesWithoutMinutes`. No known minutes at all: `minutes` is `nil`. No goal, or a target of
0 or less: no target.
**Why:** Unknown is not zero; the same entry can reach the review through both lists.

### Weight trend of a past week
**Question:** At which moment is the trend read?
**Choice:** At `now` when today is inside or before the week's last day, otherwise at noon of the week's
last day.
**Why:** The review of a past week must not change when later weigh-ins arrive.

### Stalled lifts
**Question:** What exactly is "no improvement in the last 3 sessions"?
**Choice:** Sessions are the chart points of `History.series` up to the week's last day, without lighter
weeks and without sessions that have no top weight or reps. The last three are taken; the oldest is the
baseline. The lift is stalled when neither later session improves on the baseline: a better top weight
(lower for assistance), more reps at the same top weight (in the best set, or in all sets at that weight
together: `ExerciseSeriesPoint.totalRepsAtTopWeight`), or a higher estimated one-rep max. Adding reps on the
later sets at the same weight is the normal state between two weight steps and is not a stall (changed after
review). An improvement
in the middle session counts as improvement. Fewer than three such sessions: never stalled. The newest of
them must be inside the review week or the three weeks before it. Archived exercises and exercises missing
from the library are not reported. Order: most recently trained first, then name.
**Why:** The simplest reading of the SPEC sentence that does not flag a lift for one bad day after a good one.
