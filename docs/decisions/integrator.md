# Decisions: integrator (merging the LiftCore modules)

Made while merging `core/progression`, `core/timecalc`, `core/backup` and `core/seedtools` into `main`.
None of these changes a rule of the product; they remove second copies and settle names.

### One chronological order of workouts
**Question:** `History` ordered workouts by start, then end, then id. `Schedule` and the sets CSV ordered them
by start, then id. Which order holds when two workouts start at the same instant?
**Choice:** One public predicate, `History.isOrderedBefore(_:_:)`: start time, then end time (a workout
without one counts as ending when it started), then the text of the id. `History`, `Schedule` and `SetsCSV`
all sort with it. The normal form of the backup file keeps its own documented order (start, then id; see
`docs/IMPORT_FORMAT.md`), because that order is part of the file's byte stability.
**Why:** Two modules must not disagree about which of two workouts is "the last one". The end time is the
only extra information there is, and the id makes the order total.

### One range dash
**Question:** `RIR.rangeSeparator` and `Formatting.rangeSeparator` were the same en dash, defined twice.
**Choice:** `Formatting.rangeSeparator` stays; `RIR.display(_:)` uses it; `RIR.rangeSeparator` is removed.
**Why:** `Formatting` is the module for text. A second constant could drift.

### `ExerciseRecords` is now `ExercisePersonalRecords`
**Question:** The personal-records result type was called `ExerciseRecords`, one letter away from the
canonical record `ExerciseRecord`.
**Choice:** Renamed to `ExercisePersonalRecords`. The module's name is `PersonalRecords` (ARCHITECTURE said
"Records (PRs)").
**Why:** `[ExerciseRecord]` and `ExerciseRecords` in one signature would be read as the same thing.

### One copy of the Gregorian day arithmetic
**Question:** `DayKey` and `BackupDate` each had their own days-from-date, date-from-days, days-in-month and
zero-padding code.
**Choice:** One internal `CivilDate` (in `CivilDate.swift`) that both use. Day counts are `Int`; `BackupDate`
keeps `Int64` only for seconds.
**Why:** Two copies of calendar arithmetic are two places for an off-by-one. A day count for the years
0000 to 9999 fits a 32-bit `Int` (watchOS); seconds do not, so those stay 64-bit.

### One byte order mark constant
**Question:** `CSVWriter.byteOrderMark` (public) and an internal copy in `BackupCoder`.
**Choice:** `BackupCoder` uses `CSVWriter.byteOrderMark`.
**Why:** Same three bytes.

### Kept apart on purpose
**Question:** Which look-alikes are not duplicates?
**Choice:** These stay separate: `Formatting.number` (display text, at most two decimals) and the CSV's own
number text (full precision for a spreadsheet); `Units.gramKey` (grams, for comparing kg) and the plate
calculator's hundredths (unit-agnostic kg or lb); the per-module test fixtures (`ProgressionKit`,
`TimeFixtures`, `ScheduleFixtures`, `BackupFixtures`). `RIR.display(nil)` stays `""` while
`Formatting.blank` is "–": the first fills an input field, the second stands for an unknown value in read-only
text. A screen that shows an RIR read-only should show `Formatting.blank` when `RIR.display` is empty.
**Why:** They answer different questions; merging them would change behaviour that tests pin.

### Tests added by the integration
**Question:** What checks that the modules fit together?
**Choice:** `IntegrationTests.swift`: the shared workout order in History, Schedule and CSV; the seeded plan
through progression (no history → no weight; rule 7 over a whole seeded workout), schedule, records, volume,
plate calculator and a backup round trip with a second restore; the shared date arithmetic. The fixture list of
suggestion reasons now includes `missingWeight` and `missingReps`, so the record and backup round-trip tests
cover them. The tests share one seeded random generator (`SyntheticRandom` in `TestSupport.swift`).
**Why:** Each module was tested alone; nothing tested the seams.
