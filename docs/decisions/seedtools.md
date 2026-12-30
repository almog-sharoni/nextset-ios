# Decisions: seedtools (LiftCore `Seed` and `PlateCalculator`)

## Seed

### The library has 36 exercises, not 35
**Question:** The task brief says "20 exercises plus the 15 swap alternatives, exactly 35". SPEC "Alternatives
for swapping" lists 16 names (chest 2, back 2, side delts 2, biceps 2, triceps 1, quads 2, hamstrings 1,
calves 2, abs 2).
**Choice:** All 16 are seeded: 36 exercises. The tests pin 20 + 16 = 36.
**Why:** The spec is binding ("Seed only the exercises listed in this spec") and the brief asks for exactly the
listed names. 15 is a miscount; dropping one listed alternative would have to be an arbitrary pick.

### Seed records carry one fixed, old time stamp
**Question:** Which `updatedAt` do seeded exercises and the example plan get?
**Choice:** `SeedData.seedUpdatedAt` (1970-01-01T00:00:00Z) by default in `exerciseLibrary`,
`exercisesMissing`, `exercise(id:)`, `exercise(named:)` and `examplePlan`. First launch must seed with the
default, not with "now". (Added after review.)
**Why:** Seed records have fixed UUIDs, and a restore keeps the newer `updatedAt`. Seeded with "now", a
freshly reinstalled app held seed records newer than every edit in the backup, so a restore skipped the
user's edited exercises and edited example plan. A record that was never edited must be older than any edit.

### Stable identifiers
**Question:** Which UUIDs do seeded records get?
**Choice:** Hard-coded, well-formed version-4 UUIDs of the form `4E585453-4554-4kkk-8000-nnnnnnnnnnnn`
("NXTSET" in ASCII, a kind, a number): kind `001` exercises 01–36 (table order, then alternatives), `002` the
example plan, `003` its days 1–4, `004` its items `ddpp` (day, position, both from 1). They are public constants
(`SeedData.ExerciseID`, `SeedData.PlanID`) and literal values in the tests.
**Why:** Readable in a backup file and in a debugger, and impossible to confuse with a random UUID made on a
device. They are part of the data format and must never change or be reused.

### `order` and `sortOrder` count from 0
**Question:** The contract does not say whether order values start at 0 or 1.
**Choice:** 0, without gaps, for plan days and plan items.
**Why:** It is the value a missing key decodes to, and consumers only sort by it.

### Muscle group and equipment of the 20 table exercises
**Question:** The spec table gives no muscle group or equipment.
**Choice:** Chest Press Machine, Incline Chest Press Machine: chest / machine. Wide Grip Lat Pulldown, Neutral
Grip Lat Pulldown, Seated Cable Row: back / cable. One-Arm DB Row: back / dumbbell. Shoulder Press Machine:
shoulders / machine. Seated DB Shoulder Press: shoulders / dumbbell. Standing Lateral Raises: sideDelts /
dumbbell. DB Biceps Curl, Hammer Curl: biceps / dumbbell. Triceps Pushdown (bar), Triceps Rope Pushdown:
triceps / cable. Leg Press, 45° Incline Leg Press, Leg Extension: quads / machine. Goblet Squat: quads /
dumbbell. Seated Leg Curl: hamstrings / machine. Standing Calf Raises: calves / machine. Total Abdominal:
abs / machine.
**Why:** The usual meaning of each name. Lat pulldowns and pushdowns are done on a cable station; Standing
Calf Raises has a step of 4 kg and total load in the spec, which fits a machine. Goblet Squat is listed as
"Total" in the spec although it uses a dumbbell: one dumbbell is held, so the logged weight is the whole load.

### Defaults for the 16 alternatives: the rule
**Question:** For the alternatives the spec gives only a name and a muscle group. Rep range, step, rest, load
type and equipment are needed.
**Choice:** Each alternative mirrors the listed exercise of its muscle group that is the closest movement:
- rep range and rest time are copied from that exercise;
- the step follows the equipment as the spec table uses it: dumbbells 2 kg (1 kg for lateral raises), cable
  stack 2.5 kg (the step of the listed small cable exercises, the pushdowns), a machine keeps the step of the
  machine it mirrors;
- the load type follows how the weight is held: a dumbbell in each hand or one arm at a time is per hand, one
  leg at a time is per leg, a plate-loaded machine is plates only, everything else is total.
No alternative gets a machine setting, form note or video link.
**Why:** Nothing is made up beyond what the spec already uses for the same muscle and equipment, and the spec
itself says these defaults "are editable" and "should be matched to the gym's machines".

### DB Bench Press
**Question:** Defaults?
**Choice:** chest / dumbbell, per hand, 10–12 reps, step 2 kg, rest 150 s.
**Why:** Mirrors Chest Press Machine (10–12, 150 s); dumbbell step and per-hand load as One-Arm DB Row.

### Incline DB Press
**Question:** Defaults?
**Choice:** chest / dumbbell, per hand, 12–15 reps, step 2 kg, rest 150 s.
**Why:** Mirrors Incline Chest Press Machine (12–15, 150 s); dumbbell step and load as above.

### Assisted Pull-up
**Question:** Defaults?
**Choice:** back / machine, assistance, 10–12 reps, step 5 kg, rest 150 s.
**Why:** Mirrors Wide Grip Lat Pulldown, the listed vertical pull (10–12, 5 kg, 150 s). The logged weight is
the assistance, so less weight is progress (`LoadType.assistance`).

### Chest-Supported DB Row
**Question:** Defaults?
**Choice:** back / dumbbell, per hand, 10–12 reps, step 2 kg, rest 120 s.
**Why:** Mirrors One-Arm DB Row exactly.

### Seated Lateral Raises
**Question:** Defaults?
**Choice:** sideDelts / dumbbell, per hand, 15–18 reps, step 1 kg, rest 90 s.
**Why:** Mirrors Standing Lateral Raises exactly.

### Cable Lateral Raises
**Question:** Defaults? In particular: 1 kg like the dumbbell raise, or a cable-stack step?
**Choice:** sideDelts / cable, per hand, 15–18 reps, step 2.5 kg, rest 90 s.
**Why:** Rep range and rest mirror Standing Lateral Raises. The step is the cable-stack step, because a stack
cannot move in 1 kg steps; a suggestion the machine cannot be set to would be worse than a large step, and rule 2
(all sets at the top of the range with RIR 2 or more) already guards the jump. Done one arm at a time, so the
stack weight is per hand.

### Seated Curl
**Question:** Defaults? The name could mean seated dumbbell curls or a curl machine.
**Choice:** biceps / dumbbell, per hand, 12–15 reps, step 2 kg, rest 90 s.
**Why:** Read as the seated version of DB Biceps Curl (the simpler reading; the other biceps alternative is
explicitly the cable one) and mirrors it exactly. If the gym's "Seated Curl" is a machine, equipment, step and
load type are one edit away.

### Cable Curl
**Question:** Defaults?
**Choice:** biceps / cable, total, 12–15 reps, step 2.5 kg, rest 90 s.
**Why:** Rep range and rest mirror DB Biceps Curl; cable-stack step; both hands on one bar, so total load.

### Overhead DB Extension
**Question:** Defaults? Which triceps exercise to mirror, and is the load per hand?
**Choice:** triceps / dumbbell, total, 10–15 reps, step 2 kg, rest 90 s.
**Why:** Mirrors Triceps Pushdown (bar): of the two listed triceps exercises it has the wider range (10–15),
which asks for more reps before a 2 kg jump. One dumbbell is held in both hands, so the load is total, as for
Goblet Squat.

### Hack Squat
**Question:** Defaults? Total or plates only?
**Choice:** quads / machine, plates only, 12–15 reps, step 5 kg, rest 180 s.
**Why:** Mirrors the 45° Incline Leg Press, the listed plate-loaded quad machine. A step of 5 kg is one 2.5 kg
plate a side.

### Single-Leg Extension
**Question:** Defaults?
**Choice:** quads / machine, per leg, 12–15 reps, step 2.5 kg, rest 90 s.
**Why:** Mirrors Leg Extension; one leg at a time, so per leg.

### Lying Leg Curl
**Question:** Defaults?
**Choice:** hamstrings / machine, total, 10–12 reps, step 2.5 kg, rest 120 s.
**Why:** Mirrors Seated Leg Curl exactly.

### Seated Calf Raises
**Question:** Defaults? Seated calf machines are often plate-loaded, which the spec does not say.
**Choice:** calves / machine, total, 15–18 reps, step 4 kg, rest 90 s.
**Why:** Mirrors Standing Calf Raises exactly, the only listed calf exercise. Whether the gym's machine is
plate-loaded is not known, so nothing different is assumed. **Uncertain:** the 4 kg step is specific to the
owner's standing machine and may not fit the seated one.

### Calf Raises on the leg press
**Question:** Defaults? Which of the two leg presses?
**Choice:** calves / machine, total, 15–18 reps, step 5 kg, rest 90 s.
**Why:** Rep range and rest mirror Standing Calf Raises. "The leg press" is read as the regular "Leg Press"
(the spec always calls the other one "45° Incline Leg Press"), so step (5 kg) and load type (total) are that
machine's. The name is kept exactly as the spec writes it, lower-case "the leg press" included.

### Cable Crunch
**Question:** Defaults?
**Choice:** abs / cable, total, 10–15 reps, step 2.5 kg, rest 90 s.
**Why:** Rep range and rest mirror Total Abdominal; cable-stack step.

### Reverse Crunch
**Question:** Defaults? It is a body-weight exercise, but `stepKg` is required. And what is its name?
**Choice:** Name "Reverse Crunch" ("(lying on the floor)" in the spec is a remark, expressed as
`isFloorExercise = true`; it is the only floor exercise). abs / bodyweight, total, 10–15 reps, step 1 kg,
rest 90 s.
**Why:** Rep range and rest mirror Total Abdominal. No weight is seeded or implied: the weight stays blank until
the user logs one. The step only matters if the user adds load, and 1 kg is the smallest step the spec uses.

### Name lookup and the two short names
**Question:** The plan table says "Chest Press" and "Incline Chest Press"; how does the app find an exercise by
name?
**Choice:** `SeedData.exerciseID(named:)` ignores letter case and surplus white space and also accepts exactly
these two short names (`SeedData.exerciseNameAliases`). No other fuzzy matching.
**Why:** The spec defines those two equivalences and no others. A later web-log import can use the same helper.

### A helper for "never suggest"
**Question:** The spec forbids suggesting deadlifts and the hip abduction and adduction machines, but none is
seeded. Does the seed module do anything about them?
**Choice:** `SeedData.isNeverSuggested(name:)` recognises such names: the fragments in
`SeedData.neverSuggestedNameFragments` ("deadlift", "abduct", "adduct", "inner thigh", "outer thigh" and the
Hebrew spellings) anywhere in the name, compared without letter case, diacritics, width and anything that is
not a letter, and the abbreviations in `SeedData.neverSuggestedWords` ("RDL", "SLDL") as whole words. It
changes no data. (Changed after review: the rule is now enforced, not only offered. `ExerciseRecord.
isNeverSuggested` is the stored flag **or** this name rule, `SwapCandidates` filters on it, and an exercise
decoded without the `neverSuggest` key gets the name rule's answer.)
**Why:** A user may add these exercises, and a file from elsewhere has no flag. The rule then needs one place
that knows the names, and a stored flag that happens to be `false` must not switch a SPEC rule off. The app
is bilingual, so a custom exercise may be named in Hebrew.

### Plate-colour palette
**Question:** Which colours do workout days beyond the four of the spec get?
**Choice:** `SeedData.defaultPlateColors` = the spec's red `#C8202F`, blue `#1550C0`, yellow `#F4B400`, green
`#0B7A3E`, then purple `#6F42C1`, orange `#E8590C`, teal `#0E8C8C`, pink `#D6336C`, slate `#495057`, brown
`#8B5E34`. A new day gets the first colour no other day uses (`nextPlateColor(avoiding:)`); after ten days the
palette repeats.
**Why:** Ten distinct hues are enough for any realistic plan. Readable foreground colours are the design
system's job (`PlateColor` in the app). **Not checked:** contrast of the six extra colours in dark mode.

### The empty plan has no default name
**Question:** What is a "build my own" plan called?
**Choice:** `SeedData.emptyPlan(name:…)` requires the name.
**Why:** LiftCore has no localized strings; the app passes its own default in Hebrew or English.

### The example plan is active by default
**Question:** Is the seeded plan active?
**Choice:** `examplePlan(isActive: true, sortOrder: 0, updatedAt: SeedData.seedUpdatedAt)` by default; all
three can be passed.
**Why:** First launch with "example plan" chosen is the common call. Installing it later next to other plans
(Release 3) needs `isActive: false`.

## PlateCalculator

### Unit-agnostic numbers
**Question:** Does the calculator take kg and convert?
**Choice:** No. Target, bar and plates are plain numbers in one unit, kg or lb; the caller converts a stored kg
weight with the Units module first. `calculate(target:unit:…)` only picks the standard bar and plates.
**Why:** Plates are physical objects in one unit; converting inside would hide rounding from the caller.

### Hundredths, and what "exact" means
**Question:** How is floating point kept out?
**Choice:** Everything is rounded to whole hundredths of the unit and computed in integers. A target is exact
when it equals an achievable load to the hundredth (100.004 is 100).
**Why:** Hundredths represent every real plate (1.25, 0.25) exactly, and a weight converted to lb and stored
with a few decimals still matches its round value.

### Which loading is returned
**Question:** Several plate combinations can give the same weight.
**Choice:** The one with the fewest plates; among equally few, the one with more of the heaviest plate, then
the next heaviest. Example: 165 lb is 35 + 25 a side (two plates), not the greedy 45 + 10 + 5 (three).
**Why:** Fewest plates is the least work at the bar and the only objective that is well defined with limited
plates (a largest-first rule can ask for a dozen small plates). With the standard kg set it gives the familiar
largest-first loading.

### Below and above
**Question:** What are "closest below and above" when the target itself is achievable?
**Choice:** `below` is always strictly lighter and `above` strictly heavier than the target; `exact` is
separate. The bare bar counts as a load. `closest` is the exact load, else the nearer neighbour, the lighter one
on a tie.
**Why:** The screen can always show one step down and one step up. On a tie the lighter load is the safe one.

### Target below the bar
**Question:** What is returned for a target lighter than the bar (or negative)?
**Choice:** No exact load, nothing below, the bare bar above; `isBelowBar` is true.
**Why:** The bar is the lightest thing that can be lifted; the screen can say so.

### Plates-only mode
**Question:** How are plate-loaded machines such as the 45° leg press handled?
**Choice:** Bar weight 0 (`platesOnly(target:plates:)`): the target is the sum of the plates on both sides,
loaded symmetrically. A sled weight is not modelled; a user who wants it counted enters it as the bar weight.
**Why:** Matches `LoadType.platesOnly`, where the logged weight is the plates alone.

### Input is cleaned, not rejected
**Question:** What happens with nonsense input?
**Choice:** A negative or non-finite bar weight counts as 0. Plates that are not positive, not finite, lighter
than half a hundredth, heavier than 10 000 or have no pairs are ignored; equal weights are merged (unlimited
wins; at most 1 000 pairs of a size are counted). A non-finite target or one above 10 000 gives a result with
no loads. So does a plate list that would need a search table above 8 million cells (for example 17 unlimited
sizes that differ by 0.01 with a target of 10 000).
**Why:** The calculator must never crash or hang on a settings typo. The limits are far beyond any gym and keep
all sums inside a 32-bit `Int` on Apple Watch.

### Pairs, not single plates
**Question:** How is a limited supply expressed?
**Choice:** `PlateStock.pairs` (one plate for each side); `nil` is unlimited. `PlateStock(weight:plateCount:)`
converts a count of single plates and ignores an odd one.
**Why:** Loads are symmetric, so only pairs can be used.
