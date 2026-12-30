# Decisions: corefix (fixes after the three LiftCore reviews)

Choices made where SPEC is silent, while fixing the findings of the reviews of progression, time
calculations and data. Entries in the other files of this folder that these fixes changed are marked
"changed after review" there.

## Progression and session

### The third increase is shown, not prefilled
**Question:** Rule 7 says "Recommend at most two increases per workout. Allow more, with a notice." The
third increase was flagged and still written into the sets, so the one tap that confirms a set logged it.
What do the sets of such an exercise hold?
**Choice:** Last time's weight and reps, like any exercise without an increase. The suggestion keeps kind
`increase`, its weight and `exceedsRecommendedIncreases == true`; `WorkoutEditor.applySuggestion` writes it
into the sets when the lifter takes it.
**Why:** "Allow" is the lifter's decision. A value the app writes by itself is a recommendation, and the
app recommends two.

### Rule 7 counts entries, and edits only move the notice
**Question:** What does rule 7 count when an exercise is listed twice, and what happens to the sets when a
reorder, a removal or an undo changes which increase is the third?
**Choice:** It counts the entries of the workout in workout order; an exercise listed twice that earns a
step in both blocks uses both recommended increases. Add and swap, which read the history anyway, move the
untouched sets of an entry whose increase has just become the third back to last time's values. Reorder,
remove and undo only move the flag and write no sets.
**Why:** The simple count. Reorder, remove and undo take no history and cannot compute last time's values;
they also cannot raise the number of increases the app wrote into the sets above two, because the entry
that held the third increase never had it written. The notice can then stand on an entry whose sets hold an
increase while an entry without the notice holds last time's values; the lifter sees both and decides.

### The switches never write an increase
**Question:** "Not feeling well" on replaces a prefilled increase with last time's values. What does
switching it off again do, and what about the lighter-week switch?
**Choice:** Both switches recompute every suggestion and move a set that is not done and still holds a value
the app put there to the conservative value for the new state: the lighter weight in a lighter week,
otherwise last time's weight and reps. Neither writes an increase. After switching off, the increase is back
as a suggestion and `applySuggestion` takes it.
**Why:** A set that holds last time's values may have been put there by the switch or typed by the lifter;
the two cannot be told apart, and overwriting what the lifter typed is the worse mistake. One extra tap on
the suggestion is the cost.

### The switches work on every exercise
**Question:** The switches take the exercise library for the load types. What about an exercise of the
workout that is not in the library passed in?
**Choice:** It is treated as `LoadType.total` (`LoadType.unknownFallback`) and switched like the others.
**Why:** Rule 9 "hides increases" for the workout, not for the exercises the caller happened to load.

### The lowest RIR is the lowest of the session
**Question:** Rules 2 and 4 speak of "the lowest RIR". Of which sets?
**Choice:** Of every done working set of the session, at any weight.
**Why:** SPEC does not limit it to the heaviest sets, and a working set taken to failure says the session
was at its limit even when it was a lighter back-off set. Warm-up, drop and failure sets still do not count
(SPEC: only working sets count towards progression).

### An exercise listed twice is compared block by block
**Question:** A plan day lists an exercise twice (a heavy block and a back-off block). What is each block
compared with and prefilled from?
**Choice:** Occurrence *k* is compared with occurrence *k* of the exercise in the reference workout, when
the exercise was done there as many times as it is listed now. When the counts differ, every occurrence is
compared with the merged session, as before.
**Why:** With equal counts the pairing is unambiguous and the back-off block gets its own weight back.
With different counts any pairing would be a guess.

### A value that is not a number is missing
**Question:** A stored RIR or weight can be NaN or infinite (a damaged file). How is it judged?
**Choice:** As missing: rule 5 keeps the weight and says what is missing. A suggested weight is always
finite; when one step up gives no different finite number, the weight is kept.
**Why:** "Missing values stay blank": a value that is not a number says nothing.

### Unknown volume is nil
**Question:** `History.series` reported volume 0 for a session whose weights were left blank.
**Choice:** `nil`, as for the top weight and the estimated one-rep max of such a session.
**Why:** SPEC: "Do not invent history, weights or results. Missing values stay blank." A chart must not drop
to 0.

## Swap

### The name rule cannot be switched off
**Question:** "Never suggest deadlifts or the hip abduction and adduction machines" was enforced only
through a stored flag that is `false` for an exercise made by hand or restored from a file without the key.
**Choice:** `ExerciseRecord.isNeverSuggested` is the flag **or** the name rule, and suggestions use it. The
flag can add an exercise to the forbidden ones; it cannot take a deadlift out. A record decoded without the
key gets the name rule's answer as its flag.
**Why:** The SPEC sentence has no exception. The names are matched in English and Hebrew because the app is
bilingual; a spelling the rule does not know is still covered by the flag.

### The swap list shows the session the prefill uses
**Question:** After a lighter week the swap list showed the lighter result while the swapped-in exercise
was prefilled from the session before it.
**Choice:** The swap list leaves lighter weeks out (`History.lastResult(…, includeDeloads: false)`). The
history view keeps showing what was really done last.
**Why:** The number next to a candidate is read as "this is what you will get".

### A swap in a superset takes the open sets with it
**Question:** A superset member with a done set is swapped: the old entry stays. Does it keep its open sets?
**Choice:** No. The old entry keeps its done sets only; its sets that are not done are removed.
**Why:** The rounds that are left belong to the new exercise. With the open sets kept, the rest timer rules
sent the lifter back to the exercise that was just replaced. No logged set is lost: only sets that were
never done are removed, as at finish.

## Undo

### Undo keeps `order` unique
**Question:** An exercise or set is removed, something else takes its `order`, then the removal is undone.
**Choice:** The record goes back before the first record whose `order` is not smaller than its own, and the
list is renumbered 0…n-1. Without such a clash it returns with its old `order` and nothing else is touched.
**Why:** Two records with one `order` leave their sequence to the array order, which a database and a
backup do not keep.

## Backup and restore

### Seed records are older than any edit
**Question:** Seeded exercises and the example plan have fixed UUIDs. Seeded with "now" on a reinstall,
they were newer than the backup's edited versions, and the restore skipped the user's edits.
**Choice:** Seed functions default `updatedAt` to `SeedData.seedUpdatedAt`, 1970-01-01T00:00:00Z.
**Why:** A record nobody edited must lose against every edited version. The SPEC acceptance path is
delete, reinstall, restore.

### One active plan after a restore: the one changed last
**Question:** After a merge two plans can be active. Which one stays?
**Choice:** The one with the newest `updatedAt`; equal times: the one that is active in the store, then the
smaller UUID. The others are written with `isActive == false`, without a new `updatedAt`, and are named in
`MergePlan.deactivatedPlanIDs`. A merge never makes a plan active.
**Why:** Which plan is active is a choice, and the merge already lets the latest change win everywhere
else. The backup's plan beats a seeded example plan (1970); a plan the user built after the backup beats the
backup's.

### One open workout after a restore: the one on this device
**Question:** After a merge two workouts can be open. Which one stays open, and what becomes of the other?
**Choice:** The one that is open in the store stays (several: the one started last); when none was open in
the store, the one started last. The others become done, ending at their last done set, or at their start
when no set is done. They are named in `MergePlan.closedWorkoutIDs`; their sets are not touched.
**Why:** The workout open in the store may be the session in progress, and SPEC says "Never lose a logged
set": nothing is deleted, the older workout is only closed. A workout without an end would otherwise stay
open for ever behind the one the app resumes.

### A finished workout with an unknown status is done
**Question:** An unknown `status` decodes to `open`. What if the workout has an `endedAt`?
**Choice:** Then it decodes to `done`.
**Why:** A workout with an end was finished. Read as open, an old workout from a newer version could come
up as the session to resume.

### A measurement of an unknown kind is not a body weight
**Question:** An unknown `MeasurementKind` decoded to `weight`.
**Choice:** It decodes to the new case `other`, which is kept and exported and used by no calculation. A
missing `kind` key still means `weight`.
**Why:** A body-fat percentage from a newer version must not enter the weight trend.

### Duplicates inside one file follow the merge rule
**Question:** A file holds the same parent twice with different children. Which children remain?
**Choice:** Those of the strictly newer occurrence; with equal times, the children of both.
**Why:** The same rule a restore uses between file and store, so a set deleted in the newer copy stays
deleted.

### Tied `order` values are numbered in the normal form
**Question:** A file that leaves out `order` is read with every child at 0. Where does the order live?
**Choice:** In the records: when two children of a parent tie, all children of that parent are numbered
0…n-1 in array order by `canonicalized()`. `updatedAt` is not changed.
**Why:** The array order of a file is the only information there is; after the restore a database does not
keep it.

## Time calculations

### The weekly rate is divided by the real distance between the averages
**Question:** The difference of two 7-day averages is a weekly rate only when the weigh-ins are spread
evenly.
**Choice:** Divide by the distance between the mean weigh-in days of the two windows, times 7.
**Why:** An average of weigh-ins stands for the weight at their mean day. This keeps the SPEC rule (averages
only) and stays explainable; a regression line would not be simpler.

### Not moving towards the goal is never "on track"
**Question:** With a needed rate below 0.1 kg/week the tolerance band reached past zero.
**Choice:** When a rate is needed and the weight stands still or moves away from the goal, the judgement is
`slowerThanNeeded`, before the band is looked at.
**Why:** The band exists to absorb noise around the needed rate, not to call the wrong direction right.

### No goal number from a single weigh-in
**Question:** `kgToGoal` and the needed rate were computed from a current "average" of one day.
**Choice:** Both are `nil` until the last 7 days hold at least 2 days with a weigh-in.
**Why:** SPEC: "Judge the trend on averages, never on one weigh-in."

### Impossible values are left out
**Question:** A body weight or waist of 0 or less, or negative protein, calories or steps.
**Choice:** Left out of every calculation, like a value that is not finite. A logged 0 for protein, calories
or steps is still a value.
**Why:** They cannot be measurements. Averaging 80, 0 and -80 kg into 0 would invent a result.

### Stalled means no progress in reps either
**Question:** More reps on the later sets at the same top weight changed none of the three numbers the
stalled check compared.
**Choice:** More reps in total at the top weight (`ExerciseSeriesPoint.totalRepsAtTopWeight`) is an
improvement.
**Why:** It is what progression rule 2 asks the lifter to do before the next step.

### Sums do not depend on the order of the records
**Question:** Weekly cardio minutes and a day's nutrition total changed in the last digits with the order
the records arrived in.
**Choice:** Both are summed in a fixed order (cardio minutes ascending; nutrition items by `loggedAt`, then
id), and duplicate nutrition items with the same `updatedAt` are told apart by their content.
**Why:** "Target met" must not flip between two runs over the same data.
