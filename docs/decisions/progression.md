# Decisions: progression (LiftCore logic: Units, RIR, E1RM, Formatting, Volume, History, Progression, PersonalRecords)

## Progression

### The last session is judged against the targets in force now
**Question:** A session stored its own planned sets, rep range and step. The plan may have changed since.
Which values decide whether a step is earned?
**Choice:** The current ones, passed in as a `ProgressionTarget` (planned sets, rep range, step, load type).
The values captured in the old workout are kept on `ExerciseSession` for display only.
**Why:** The reason line must match the numbers on screen. "3 sets reached 12" next to a target of 8–10
would be wrong, and after the user raises the rep range the old session should not earn a step it no longer
deserves.

### Which sets count, and what the reference weight is
**Question:** Rules 2–6 speak about "the working sets" and "the weight". Which sets, and which weight when a
session used several?
**Choice:** Counted sets are the sets of type working that are marked done; warm-up, drop and failure sets
and sets not marked done do not exist for progression. The reference weight is the heaviest weight among the
counted sets; for assistance exercises the lowest (least assistance). The top sets are the counted sets at
the reference weight (weights within 0.0005 kg are the same weight). When no counted set has a weight, every
counted set is a top set.
**Why:** The heaviest weight is what the lifter is working at; the reps of a lighter ramp-up or back-off set
say nothing about how that weight went (its RIR does count, see the next entry). For assistance, less help is
the harder work.

### What "every planned working set reached the top" means
**Question:** How is rule 2 read when there are more or fewer sets than planned, or sets at a lower weight?
**Choice:** A step is earned when at least `plannedSets` top sets have reps at or above the top of the rep
range and the lowest RIR recorded on any counted set, at any weight, is 2 or more (changed after review: it
was the lowest RIR of the top sets only).
- Fewer done working sets than planned: keep, reason `missingSets` (rule 5).
- All planned sets done, but some at a lower weight, so fewer than `plannedSets` are at the reference weight:
  keep, reason `repsBelowTop` with the number of top sets that reached the top.
- An extra set at the reference weight that fell short of the top does not take the step away (the planned
  number reached it). An extra set with an RIR below 2 does keep the weight, at the reference weight or at a
  lighter one (rule 4 looks at every counted set).
- Sets at a lower weight are ignored for reps, not for RIR.
**Why:** The plan asks for N sets at the top; doing more must not make the step harder to earn, and doing
part of the work lighter must not make it easier. A set that was a grind is a real warning, planned or not.
SPEC says "the lowest RIR" of the session without limiting it to a weight: a working set that ended at
failure says the session was at its limit even when it was a lighter back-off set.

### Completeness is judged on every counted set
**Question:** Does a blank RIR on a lighter back-off set matter?
**Choice:** Yes. Rule 5 (missing RIR, weight or reps) looks at all counted sets, not only the top sets. A
blank RIR is never read as 0 or as any other number. A stored RIR or weight that is not a finite number
(NaN, infinity) counts as missing.
**Why:** The spec says "if RIR is missing, keep the weight and say what is missing"; the simple rule is the
one the user can predict. Performance needs the top sets, honesty about gaps needs all of them.

### The order in which the rules decide
**Question:** A session can be both too hard and incomplete. Which reason is shown?
**Choice:** After "no history" (rule 8) and the lighter week: rule 6, then rule 4, then rule 5 in the order
missing sets, missing weight, missing reps, missing RIR, then "reps below the top", then rule 2. Rule 9
replaces an earned increase by keeping the weight with reason `notFeelingWell`; every other outcome keeps its
own reason.
**Why:** A recorded RIR below 2 settles the answer whatever the missing values were, so it is the more useful
line. Missing data is reported when it is the thing that stands in the way. With "not feeling well" on, the
honest reason for a hold that would have happened anyway is still the original one.

### Two more reasons: missing weight and missing reps
**Question:** The contract had `missingRIR` and `missingSets`. What is shown when a done working set has no
weight or no reps?
**Choice:** Two cases were added to `SuggestionReason` in `Progression/Suggestion.swift`:
`missingWeight(missing:sets:)` and `missingReps(missing:sets:)`, encoded like `missingRIR`
(`{"code":"missingWeight","missing":1,"sets":3}`). An older app version reads them as `.unknown(code:)`.
A set done without a weight always gives `missingWeight`, also for an exercise done with body weight only:
logging 0 kg avoids it and lets the suggestion step from 0 to one step.
**Why:** Rule 5 says "say what is missing". Folding a missing weight into another reason would say something
untrue. One uniform rule is simpler than guessing which exercises are meant to have no weight.

### One step from the logged weight, not from a grid
**Question:** Is the increased weight snapped to multiples of the step?
**Choice:** No. An increase is the logged reference weight plus exactly one step; only floating-point noise is
removed (rounded to a milligram). For assistance it is one step less, never below 0.
**Why:** Many stacks do not start at a multiple of their step (7, 12, 17 kg with a 5 kg step). Snapping would
suggest 15 kg, which the machine does not have, and would silently "correct" what the user logged.

### When the step cannot be taken
**Question:** What is suggested when a step is earned but an assistance exercise is already at 0 kg, or the
step is 0, negative or not a number?
**Choice:** Keep the weight (`hold`) with the reason `allSetsAtTop`, the reason that would have carried the
increase.
**Why:** The user did earn it; the app only has no next weight to offer. Inventing a step would be invented
data.

### Rule 6: what "the last session was itself an increase" means
**Question:** How is the earlier session found, and what counts as an increase?
**Choice:** The session before the reference session is looked up with the same rule-1 chain (same plan day
first, else anywhere), limited to workouts that come before the reference session in the one order of
workouts (`History.isOrderedBefore`: start, then end, then id), so two workouts with the same start time
(an import that only has dates) are still one after the other. The reference session "was
an increase" when its reference weight is progress over that session's reference weight (heavier; for
assistance lighter) by more than 0.0005 kg, by any amount. Then, with a lowest RIR below 2, the weight is
kept, the reason is `increaseTooHard` and `alternativeWeightKg` is the earlier weight exactly as logged.
**Why:** The user may have gone up by more or less than one step; any increase that turned out too hard
deserves the offer to go back. The stored suggestion of the old workout is not consulted, because the user
decides and may not have followed it.

### Rule 7: which increases are the recommended two
**Question:** When more than two exercises earn an increase, which two are recommended?
**Choice:** The first two in workout order. Later increases stay increases with
`exceedsRecommendedIncreases = true`. `limitIncreases` recomputes the flag for every element, so it is
idempotent and clears stale flags; a negative limit is read as 0. The rule counts entries of the workout: an
exercise that is listed twice and earns a step in both blocks uses both recommended increases.
**Why:** The first exercises of a workout are the big lifts, done fresh. Workout order is also the only order
the user can see and change.

### No history
**Question:** What does rule 8 return?
**Choice:** Kind `firstTime`, weight `nil`, reason `noHistory`, target reps = the rep range. A session counts
as history only when it has at least one done working set, so a workout in which the exercise was only warmed
up, or skipped, is not "the last time".
**Why:** The weight must be left blank, never guessed. Warm-ups carry no information about a working weight.

### The same exercise twice in one workout
**Question:** Is that two sessions?
**Choice:** For history, charts, records and the last result: one. The sets of all occurrences are merged in
workout order; planned sets, rep range and step come from the first occurrence. For the suggestions and the
prefill of a workout that lists the exercise more than once (`ProgressionEngine.suggestions`,
`referenceSessions`): occurrence *k* is compared with occurrence *k* of the reference workout
(`History.blocks(of:in:)`) when that workout has the same number of occurrences; otherwise with the merged
session (changed after review: a heavy block and a back-off block were both judged on, and prefilled from,
the merged session).
**Why:** Rule 1 compares with "the last time the exercise was done", which is a workout, not a block. But a
plan day that lists an exercise twice plans two different pieces of work, and the second must not be
prefilled with the first one's weight.

### Not feeling well
**Question:** What does the switch change in the suggestion, and does such a workout count as history?
**Choice:** With the switch on an increase is never returned: the weight is kept with reason `notFeelingWell`.
Workouts logged with the switch on are ordinary history for later suggestions. The "alternatives that need no
lying on the floor" are exercise alternatives and belong to the plan and exercise data, not to this module.
**Why:** The sets were really done at those weights. A bad day normally shows as low RIR or missed reps, which
already keeps the weight.

### The planned lighter week (Release 3)
**Question:** How much lighter, on which grid, and what about history?
**Choice:** `deloadWeight`: take off `max(1, ceil(10 % × weight ÷ step))` whole steps from the logged
reference weight, which is "about 10 % less, rounded down to the step" (40 kg, step 2.5 → 35 kg; 60 kg,
step 5 → 50 kg). The result never reaches 0: a weight no larger than one step stays. For assistance the
steps are added (more help). The suggestion has kind `hold`, reason `deloadWeek`, the normal rep range, and
is never an increase; the lighter week takes precedence over "not feeling well" and over rules 2–6 (only "no
history" comes first). Workouts flagged `isDeload` are skipped when looking for the reference session and for
the rule-6 earlier session.
**Why:** Without skipping them, the week after a lighter week would build on the lighter weight, or rule 6
would read the return to the normal weight as "an increase that was too hard".

### Odd targets
**Question:** What if `plannedSets` is below 1 or the rep range is given reversed?
**Choice:** Planned sets below 1 are read as 1; a reversed rep range is swapped.
**Why:** Stored data must never crash the engine or make a step impossible or automatic.

## History

### Order and scope
**Question:** How are workouts ordered and which ones are history?
**Choice:** Only workouts with status done; the open workout never. Ordered by `startedAt`, ties by end time
and then by id, so the result does not depend on input order. Lists of sessions, chart points and set history
go from oldest to newest. `before:` is exclusive.
**Why:** A workout belongs to the day it was started on (same rule as the contract's day keys), and stable
order keeps tests and charts deterministic.

### Scored sets
**Question:** Which sets enter top weight, estimated one-rep max and records?
**Choice:** Done sets that are not warm-ups, with a finite weight of at least 0 and at least 1 rep. So drop
and failure sets count here, although they do not count for progression.
**Why:** A failure set at a new weight is a real lift and belongs on the chart and in the records; progression
has the stricter rule because the spec names working sets.

### The last result shows what was really done last
**Question:** Does the "last result" line skip lighter weeks like the engine does?
**Choice:** No by default. `History.lastResult` uses the plain rule-1 lookup, lighter weeks included, and
carries `isDeload` so the UI can mark it. `includeDeloads: false` gives the session the engine and the
prefill build on; the swap list passes it, so the result it shows next to a candidate is the one the
swapped-in exercise is then prefilled from.
**Why:** The history line reports a fact. Where the line stands next to a suggestion or decides a prefill,
the two must talk about the same session.

## Units

### Display rounding
**Question:** To what are weights rounded for display?
**Choice:** Kilograms to 0.01 kg (only noise is removed). Pounds to 0.5 lb for loads and 0.1 lb for body
weight (`WeightPurpose`). Storage is always kg with the exact factor 0.45359237. A weight typed in pounds is
converted exactly and not rounded.
**Why:** Rounding kg to 0.25 would change logged values such as body weight 84.35 or a 1.25 kg plate pair.
Half pounds match real plates, and a body weight needs the tenth.

### Round trips
**Question:** How is drift avoided when the user switches units?
**Choice:** Convert only for display and for input. A value typed in pounds on the display grid comes back as
exactly the same number after storing in kg. The UI must write a value back only when the user edited it,
never an unedited display value.
**Why:** kg → lb display → kg is lossy by design (rounding to 0.5 lb); the stored kg value is the truth.

## RIR

### Display and parsing
**Question:** How are values shown and what input is accepted?
**Choice:** 0 to 4 in steps of 0.5. Whole values show as one number, halves as a range with an en dash
(2.5 → "2–3", 3.5 → "3–4"), 4 as "4+", `nil` as an empty string. Display snaps an off-grid value to the
nearest allowed one. Parsing accepts the display tokens, plain numbers on the grid with "." or ",", ranges of
neighbouring whole numbers with any dash, and "4+"; a number above 4 is read as 4. Everything else is
`invalid` (2.3, "2+", "1-3", "4-5", negative numbers, digits separated by a space). Blank input is `blank`,
which is different from invalid and never becomes 0.
**Why:** A typing mistake must not silently become a logged effort value, and "not recorded" must stay
distinguishable from "0 reps left".

## Estimated one-rep max

### Where the estimate is not defined
**Question:** Beyond the given rules (Epley, 1 rep = the weight, `nil` above 15 reps, below 1 rep and for
assistance), what about a weight of 0?
**Choice:** `nil` for a weight that is 0, negative or not finite.
**Why:** An estimate of 0 kg is not information. Unknown numeric values are `nil`.

## Volume

### The volume rule
**Question:** Which sets count and how is the weight read?
**Choice:** Done working, drop and failure sets with weight and reps recorded: weight × reps. Per-hand
exercises count twice (both hands lift); per-leg and plates-only count the logged weight once. Warm-ups never
count. Assistance exercises have no volume: `nil` for a set or an exercise, and they add nothing to a
workout's total. Set counts by type are separate and count every done set, assistance included.
**Why:** Assistance weight helps the lifter, so it is not weight moved, and body weight is not known per
workout. Per-leg work is logged per leg and done set by set per leg. Plates-only cannot add a bar or sled
weight nobody recorded.

### An exercise missing from the load-type table
**Question:** Workout-level functions take a table of load types by exercise id. What if an id is missing?
**Choice:** It is read as `total`, the enum's own fallback.
**Why:** Same behaviour as decoding an unknown load type; nothing is dropped from the total.

## Personal records

### First times are not records
**Question:** Is the first-ever session of an exercise full of "new records"?
**Choice:** No. An exercise without earlier scored sets produces no event. The first time a weight is used
produces no "best reps at a weight" event, and the first set that has an estimated one-rep max produces no
estimate event. `PersonalRecordEvent.oldValue` is therefore never missing.
**Why:** A list of records on day one, or for every new weight, is noise and would make the real ones
meaningless.

### What beats a record
**Question:** Does equalling a record count, and how exact is "at a weight"?
**Choice:** Only a strictly better value is a new record. Weights are compared to the gram. For assistance
exercises "heaviest weight" is the least assistance (the event's change is negative) and there is no
estimated one-rep max. Per exercise a workout gives at most one event per kind, and one "best reps" event per
weight, with the value before the workout and the best value of the workout. Among standing records, when the
heaviest weight was lifted several times, the set with the most reps holds it (no event for that).
**Why:** Simple to explain, and lb-entered weights that differ by float noise stay one weight.

### What a workout is compared with
**Question:** Which history does `newRecords(in:history:loadTypes:)` use?
**Choice:** Finished workouts started before the workout, never the workout itself, whatever the `history`
array contains. The workout does not have to be finished; only its sets marked done are read.
**Why:** The finish screen runs before or after the workout is saved, and looking at an old workout again
must show the records it set back then.

## Formatting

### Locale-independent strings
**Question:** How are numbers written?
**Choice:** Western digits, "." as decimal separator, no grouping, at most 2 decimals for weights, no
trailing zeros, half away from zero. A missing or non-finite value is an en dash, never "0". Durations are
"m:ss" below one hour and "h:mm:ss" from one hour, with fractions of a second dropped. A rep range uses an en
dash ("10–12"); equal ends give one number.
**Why:** LiftCore strings go into CSV, backups and tests and must not change with the device language; the UI
layer localizes on top where it wants to.
