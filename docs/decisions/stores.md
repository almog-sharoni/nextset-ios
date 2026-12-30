### Stores throw one typed error and do not roll back

**Question:** How do stores report a failed save or a call that cannot be carried out?

**Choice:** Every store method is `throws(StoreError)`. `StoreError` has six cases: `notFound(MergeEntity, UUID)`, `openWorkoutExists(UUID)`, `workoutNotOpen(UUID)`, `duplicateExercise(existingID:)`, `invalidValue(field:)` and `storage(String)` (anything SwiftData threw). Nothing is swallowed and nothing traps. After a failed save the change stays in the context; the store does not roll it back. The cached history is dropped so that the next read comes from the context.

**Why:** A screen can show the same message for every store and switch over a small enum. A rollback would need a second, untested path through SwiftData; the next successful save writes the pending change anyway, which is what the user asked for.

### Stores hand out records, never models

**Question:** Do screens get `@Model` objects or LiftCore records from the stores?

**Choice:** Records only. Every mutation returns the changed record as it is stored (children in their stored order: exercises and sets by `order`, cardio by date), read back from the model after the write.

**Why:** ARCHITECTURE section 4 makes the stores the only place that converts. Records are `Sendable` values, so a screen cannot change the store by accident, and a test can compare a store result with the LiftCore result by `==`.

### Change counters instead of model observation

**Question:** How does a screen learn that data it shows has changed, when it holds records and not models?

**Choice:** `StoreChanges`, one `@Observable` object per `ModelContainer` (`StoreChanges.shared(for:)`, also `store.changes`), with one counter per area: `openWorkout`, `history`, `cardio`, `plans`, `exercises`, `body`. A store moves the counter of what it wrote. A screen reads the counter in `body` (or in `task(id:)`) and reads the store again when it moves. A save on the container that did not come from these stores (a restore, the seed, `RecordStore` used directly) moves all counters, through the `ModelContext.didSave` notification. Data that arrives without a save in this process (iCloud) is not seen: the code that learns about it calls `invalidateAll()`.

**Why:** It is the smallest thing that works with value records and with Observation, it needs no `@Query` in the features, and it keeps one place that knows when the history cache is stale.

### The workout history is cached per container

**Question:** History is read on almost every screen and for every suggestion. How is it kept cheap?

**Choice:** `WorkoutStore.history()` reads all finished workouts once and keeps them in `StoreChanges`. A write through a `WorkoutStore` updates the cached list in place (replace, insert in order, remove). A foreign save drops it. An open workout is never in the cache and is read from the store on every call.

**Why:** Logging a set must not re-read years of history. The open workout is small and is the one record that must always come from disk, for crash recovery.

### Starting a workout while one is open is an error

**Question:** What does `start` do when an open workout already exists?

**Choice:** `start`, `startEmpty` and `repeatWorkout` throw `openWorkoutExists(id)` and store nothing. The caller offers "resume" or "discard". Should the store hold several open workouts anyway (two devices), `openWorkout()` returns the one started last (D-211).

**Why:** Silently finishing or discarding a workout loses sets. One open workout is the rule of D-211; the store enforces it where a second one would be created.

### The caller says whether a workout is in a lighter week

**Question:** Who decides `isDeload` when a workout is started or previewed?

**Choice:** `isDeload` is a parameter of `start`, `startEmpty`, `repeatWorkout`, `preview` and `previews`, default `false`. The caller passes `Schedule.isDeloadWeek(plan:now:calendar:firstWeekday:)`.

**Why:** The answer needs the user's calendar and first weekday, which are settings the stores do not read. Keeping it a parameter also keeps the stores free of `Calendar.current`.

### Today's preview is the workout that would be started

**Question:** How are the suggestion and the last result of every plan item computed without creating a workout?

**Choice:** `WorkoutStore.preview(planDay:)` runs `WorkoutBuilder.start` on the stored plan day, library and history and stores nothing. Each item carries the entry the workout would open with (effective rep range, rest, prefilled sets, suggestion) and the last result of the session the suggestion was based on (`ProgressionEngine.referenceSessions`, D-042/D-206). The ids inside a preview are fixed placeholders, the same for every preview, so two previews of the same data are equal. Plan items whose exercise is not in the library are listed in `missingExerciseItemIDs` and left out (D-139).

**Why:** Today then shows exactly what "Start" will create, by construction, and no second code path can drift from the builder.

### Finishing remembers machine settings on the exercise

**Question:** Where does the machine setting typed during a workout go?

**Choice:** `finish` writes each entry of `FinishResult.machineSettings` to `ExerciseRecord.machineSetting` of that exercise, with `updatedAt` = the finish time, and only when it differs. Nothing is written before the workout is finished. Finishing an already finished workout keeps its end time (D-156).

**Why:** LiftCore already decides which settings to remember; the store only persists them. A discarded workout must not change the library.

### Discard is for the open workout, delete for a finished one

**Question:** Are "discard" and "delete workout" the same call?

**Choice:** Two calls. `discard(_:)` throws `workoutNotOpen` for a finished workout; `deleteWorkout(_:)` deletes any workout. Both can be undone. Undoing a discard while another workout is open throws `openWorkoutExists` and restores nothing.

**Why:** The two have different confirmations and different undo messages, and a discard that hits a past workout would be a bug in the caller that should be loud.

### Cardio type is free text; unusable numbers become blank

**Question:** What do the cardio calls do with a blank type or a negative or non-finite number?

**Choice:** `addCardio` takes the type as a string (a `CardioType` raw value or a custom name); a blank type is stored as `"other"`. Minutes, speed and incline that are negative or not finite are stored as `nil`. A cardio entry cannot be moved to another workout through `updateCardio`.

**Why:** Unknown numeric values are `nil`, never a made-up number. `CardioRecord.type` is a string in LiftCore so that custom types survive a backup.

### Only the last delete can be undone

**Question:** Does `UndoService` keep a stack?

**Choice:** No. It keeps one pending undo; a new delete replaces it. The offer lasts `duration` seconds, never less than 5, and ends with the first `performUndo()`, with `dismiss()` or by itself. A failed undo ends the offer and throws.

**Why:** The UndoToast shows one message. A stack would need a UI the SPEC does not have, and undoing an older delete after a newer one can meet data that no longer fits.

### What "restores identical records" means for undo

**Question:** Which `updatedAt` does a restored record carry?

**Choice:** A record that stands on its own (workout, plan, exercise, body measurement, stand-alone cardio) is written back exactly as it was, `updatedAt` included. A record that goes back into a parent (set, exercise of a workout, cardio of a workout, plan day, plan item) comes back with the same UUID and the same values, and its parent gets `updatedAt` = the time of the undo; sets and workout exercises go through `WorkoutEditor.restoreSet` / `restoreExercise`. Undoing an archive sets `isArchived` back and stamps the exercise with the undo time.

**Why:** D-147: adding a child stamps the parent, and a merge must see that the parent changed after the delete. For a stand-alone record the old time stamp is the truth: the record was never different.

### Undo snapshots are LiftCore records

**Question:** What does a pending undo expose?

**Choice:** `PendingUndo` has the kind, the removed records as `UndoSnapshot` values (the record plus the ids of its parents), the registration time, the expiry time and `messageKey`, an English text that is the String Catalog key ("Set deleted", "Exercise removed", "Workout deleted", "Workout discarded", "Cardio deleted", "Exercise removed from the workout day", "Workout day deleted", "Plan deleted", "Exercise deleted", "Exercise archived", "Measurement deleted"). The restore closure is private to the service.

**Why:** The toast needs a text and a deadline; tests need to see what would be restored. LiftData has no String Catalog, so the keys must be added to the app's catalog, with Hebrew, by the owner of the toast.

### Plan order numbers are renumbered on a move

**Question:** How are `sortOrder` (plans, days) and `order` (items) kept when something is moved?

**Choice:** After a move the siblings are numbered 0, 1, 2 … Only records whose number changed get a new `updatedAt`, and their parent is stamped too. A new day or item gets the highest number plus one. A restored day or item takes its old number back; if another sibling has taken that number meanwhile, it is inserted before that sibling and the siblings are renumbered.

**Why:** Dense numbers keep `onMove` simple and deterministic. Stamping only what changed keeps merges small (D-147).

### One active plan, and deleting it activates nothing

**Question:** How is "one active plan" kept, and what happens when the active plan is deleted?

**Choice:** A new plan becomes active only when no plan is active, unless the caller says otherwise (`activate: true` or `false`). `setActivePlan` deactivates every other plan in the same save. Deleting the active plan leaves no active plan. Restoring a deleted plan that was active makes it active again and deactivates the others. If the store ever holds several active plans, `activePlan()` returns the one changed last (D-210).

**Why:** Picking another plan silently would start workouts from a plan the user did not choose. Today already has to handle "no active plan" for a new user who deleted the example.

### A new workout day takes the next unused plate colour

**Question:** Which colour does a new plan day get?

**Choice:** `SeedData.newPlanDay` decides: the first of the ten plate colours no day of that plan uses, then round again. A colour passed by the caller wins.

**Why:** The rule already exists in LiftCore; the store must not have a second one.

### Plan values are cleaned, not rejected, except names and weekdays

**Question:** What happens with out-of-range values in plan edits?

**Choice:** A blank name and a weekday outside 1…7 throw `invalidValue`. Planned sets below 1 are stored as 1. An override that is not a positive number is stored as `nil` (rest time: 0 is allowed), which means "use the exercise's own value". A block length or deload interval below 1 is stored as `nil`.

**Why:** A name and a weekday come from the user's hand and deserve a message; a stepper that underflows does not. `nil` is the documented "not set".

### Replacing the exercise of a plan item clears its overrides

**Question:** Do the rep range, rest and step overrides of a plan item survive when its exercise is replaced?

**Choice:** No. Planned sets, place and superset group are kept; the four overrides are cleared.

**Why:** The overrides were chosen for the other exercise (a 4–6 range for a squat makes no sense on a lateral raise). Clearing falls back to the new exercise's own values, which is the simpler and safer default.

### What counts as a duplicate exercise

**Question:** When is a new or renamed exercise a duplicate, given that two machines with the same name must be able to coexist?

**Choice:** Same normalized name (`SeedData.normalizedName`: case and extra spaces ignored) **and** same equipment **and** same machine setting (normalized; blank equals none). Archived exercises count. The error carries the id of the exercise in the way. Two "Leg Press" entries with different machine settings, or with different equipment, are separate exercises.

**Why:** SPEC wants a guard against accidental doubles and separate tracking for machines that differ. The machine setting is the only stored field that tells two machines apart.

### Deleting an unused exercise also removes it from plans

**Question:** `RecordStore.removeExercise` deletes an exercise without history and leaves plan items pointing at it. Is that what the library screen should do?

**Choice:** `ExerciseStore.remove` deletes the plan items that list the exercise in the same step, and the undo restores the exercise and those items. With history (any workout, open or finished, contains it) the exercise is archived and plans keep it. `usage(of:)` tells the screen beforehand which of the two will happen and which plan days list the exercise.

**Why:** A plan item without its exercise cannot be shown or started (D-139 skips it silently), so leaving it would hide a hole in the plan. Removing it visibly, with undo, is the honest version.

### Editing an exercise never rewrites logged workouts

**Question:** Does changing an exercise's rep range, rest or step change past workouts?

**Choice:** No. A workout exercise keeps the effective values it was started with. `update` cannot change `id`, `isCustom` or `isArchived`. A reversed rep range is stored the right way round; a name the SPEC forbids suggesting always has `neverSuggest` set.

**Why:** History must show what was done under the rules of that day.

### One goal record

**Question:** `GoalRecord` is a table. Which row is "the goal"?

**Choice:** The one changed last. `setGoal` edits it in place and creates it when there is none; every field stays `nil` until set.

**Why:** The SPEC has one goal. Two devices can each create one before they sync; the newest edit is what the user last meant.

### Body values must be positive

**Question:** What does the body store do with 0, a negative number or NaN?

**Choice:** `invalidValue(field: "value")`, and nothing is stored. The unit is not converted: weight is kg, waist is cm.

**Why:** A weight of 0 would wreck the trend. Conversion belongs to `Units` at the edge of the UI.

### Synthetic history is produced by LiftCore itself

**Question:** How is the test and screenshot history made plausible and deterministic?

**Choice:** `TestFixtures.syntheticHistory(now:calendar:weeks:)` is a pure function. For every workout day of the example plan on its weekday in the last `weeks * 7` days (today excluded) it calls `WorkoutBuilder.start` with the history so far, fills the sets (prefilled weight or a fixed first weight per equipment; reps one more than last time up to the top of the range; RIR 2 or 1, blank on about one set in five), ticks them with `WorkoutEditor` and closes the workout with `WorkoutFinisher`. It adds a body weight every second day (one approximate), one waist value, one stand-alone walk, treadmill cardio in every fourth workout and a goal. UUIDs count up from `F1C70000-0000-4000-8000-000000000001`. `TestFixtures.install(in:now:calendar:weeks:)` writes it. The type is documented as test and screenshot data only; the app must call it only for the launch argument `-uiTestingSeedHistory` on the in-memory UI-testing store.

**Why:** Going through the real builder, editor and finisher means the fixtures can never hold a state the app could not have produced, and the suggestions in the screenshots are the engine's own.
