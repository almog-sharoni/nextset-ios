# Decisions: liftdata (SwiftData models, record mapping, stores, shared settings)

### Suggestion is stored as JSON in one optional attribute
**Question:** `WorkoutExerciseRecord.suggestion` is a struct with optionals and two enums. Store it as JSON
`Data` or as flattened optional columns?
**Choice:** One attribute `WorkoutExercise.suggestionData: Data?` holding the JSON of the LiftCore `Suggestion`
(encoded with sorted keys), read and written through the typed accessor `suggestion`. `suggestionAccepted`
stays its own `Bool?`.
**Why:** One optional attribute is the CloudKit-safe form (no composite attribute, no extra entity), and it
cannot get out of step with `Suggestion` when LiftCore adds a field. Nothing queries by a suggestion field.
JSON that cannot be read (written by a newer app version) gives `nil`, never a crash.

### The model classes are top-level types, not nested in the versioned schema
**Question:** Models are often written as `AppSchemaV1.Exercise` with a `typealias`.
**Choice:** `Exercise`, `Plan`, … are top-level types of LiftData; `AppSchemaV1.models` lists them.
**Why:** Simpler names for every caller and for `#Predicate`. When a V2 needs a changed class, the old shape
is copied into `AppSchemaV1` then; a store file does not depend on where the Swift type is declared.

### References are stored twice: a UUID field and an optional link
**Question:** A record names its exercise / plan day by UUID, and that target may be deleted, or not restored
yet. A nullify relationship alone would lose the UUID.
**Choice:** `PlanItem.exerciseID`, `WorkoutExercise.exerciseID` and `Workout.planDayID` are plain UUID
attributes and are the truth that `record` reports. Next to them are the optional nullify links `exercise` and
`planDay`, resolved by UUID. The link is set when the target is in the store and is filled in later when the
target arrives (at the end of the upsert, restore or seeding that inserts it; `RecordStore.relinkReferences`
does it on demand). `setExercise(_:)` /
`setPlanDay(_:)` set both.
**Why:** History must survive the deletion of an exercise or of a plan day (SPEC: "the same workout" is still
compared by plan day id), and a backup must round-trip exactly.

### Inverses are declared on the parent side only
**Question:** Where does `@Relationship(inverse:)` go?
**Choice:** On the to-many side (`Plan.days`, `Workout.exercises`, `Exercise.planItems`, …); the to-one side is
a plain optional property. `Exercise` and `PlanDay` have the to-many ends `planItems`, `workoutExercises`,
`workouts` only so that the nullify references have an inverse.
**Why:** Declaring the inverse on both ends is a circular macro reference. `LiftDataSchemaTests` checks on the
compiled schema that every one of the 18 relationship ends is optional and has an inverse.

### CardioEntry has no stored workoutID
**Question:** `CardioRecord.workoutID` is a field of the record.
**Choice:** The model has only the relationship `workout`; `record.workoutID` is `workout?.uuid`. A cardio
record whose `workoutID` names a workout that is not in the store is stored as a standalone entry.
**Why:** A workout owns its cardio (cascade), so a second copy of the id could only disagree with the owner.
`BackupContents.canonicalized()` treats such an entry the same way.

### apply writes the record as given
**Question:** Should `apply(_:context:)` set `updatedAt` to now?
**Choice:** No. `apply` copies every field including `updatedAt`, writes only the properties whose value
changes (an unchanged record leaves the context clean), upserts children by UUID, deletes the children the
record no longer lists, and moves a child that the record lists under a new parent. `touch()` is for edits.
**Why:** A restore and an undo must reproduce the record exactly, and `MergePlan` compares `updatedAt`.

### Deleting goes through an explicit walk as well as the delete rules
**Question:** Are the cascade rules enough to delete a tree?
**Choice:** The stores delete the children themselves, parent last, and take the object out of its owner's
array first. The delete rules stay declared and are tested separately with a bare `context.delete`.
**Why:** Cascades are carried out at save; inside one unsaved pass (a restore that deletes and re-inserts)
the store must already see the tree as gone.

### Who touches the parent
**Question:** ARCHITECTURE says adding, removing or moving a child must touch its parent.
**Choice:** `RecordStore`'s child upserts (`upsert(_:inPlan:)`, `inPlanDay:`, `inWorkout:`,
`inWorkoutExercise:`, `inDay:`, and a cardio record with a `workoutID`) and its deletes touch the direct
parent, and the previous parent after a move, only when membership changes: a new child, a moved child, a
deleted child. An edit of an existing child's fields does not touch the parent, and the grandparent is never
touched. The parent's `updatedAt` only moves forward. Code that edits models directly must call `touch()` on
the parent itself.
**Why:** That is exactly what `MergePlan` reads from the parent: which children exist.

### Duplicate UUIDs are tolerated, not repaired
**Question:** Without unique constraints two rows with one UUID are possible (two devices seeding the same
library, once CloudKit is on).
**Choice:** Reads take the row with the newest `updatedAt`; record fetchers report each UUID once; an upsert
updates that row. Nothing deletes the other row.
**Why:** Deleting data silently is worse than a hidden duplicate, and CloudKit is off in this release. A
de-duplication pass is open work for the release that turns sync on.

### Order of fetched records
**Question:** In what order do `exerciseRecords()`, `workoutRecords()`, … return?
**Choice:** In the canonical order of `BackupContents.canonicalized()`, which the fetchers call. Sorted child
accessors sort by the order field and break ties by UUID.
**Why:** One definition of order, and an export is the same bytes every time.

### removeExercise: archive with history, delete without
**Question:** "Exercise is archived (never deleted) when it has history." What counts as history?
**Choice:** `RecordStore.removeExercise(uuid:)` archives the exercise when any `WorkoutExercise` names its UUID
and deletes it otherwise. Plan items that name a deleted exercise keep the UUID with no link. The generic
`RecordStore.delete(Exercise.self, uuid:)` and `delete(_ model:)` follow the same rule for an exercise, so no
call of the store can delete an exercise that has history; only `deleteAll` and a bare `context.delete` can.
An exercise that is archived already is left untouched (its `updatedAt` does not move).
**Why:** The simplest reading: history is logged workouts. Removing or replacing the plan items is a decision
for the plan editor, not for the data layer. The rule is kept inside the store because history that loses its
exercise loses its name and load type.

### Seeding never overwrites, and seed records are dated 1970
**Question:** How does `SeedStore` stay idempotent without overwriting the user's edits?
**Choice:** It inserts only the records whose UUID is not in the store and never updates one that is. Seed
records get `updatedAt` = `SeedStore.seedDate` (1 January 1970). Installing the example plan does not change
other plans (making them inactive is the caller's job). A deleted library exercise comes back on the next
install, so `install` belongs in onboarding, not in every launch.
**Why:** With the oldest possible date, any user edit and any backup wins a merge against seeded data.

### SharedSettings
**Question:** Which settings exist, how are they observed, and which are part of a backup?
**Choice:** Keys are fixed English strings (`SharedSettings.Key`). Values live in the App Group
`UserDefaults`; every getter reads the defaults and a tracked `revision` counter, and every write raises the
counter, so SwiftUI updates for any change. `reload()` raises it after another process wrote. Bar weight and
plates are kept per unit (`barWeightKg`, `barWeightLb`, `platesKg`, `platesLb`) and default to
`PlateCalculator.standardBarWeight(for:)` / `standardPlates(for:)`. Defaults: kg, first weekday 1 (Sunday),
timer sound on, onboarding not completed, not-feeling-well off, no rest timer. `snapshot()` (the backup's
`settings`) holds weight unit, first weekday and timer sound always, and bar weight / plates only when the
user changed them; onboarding, not-feeling-well and the rest timer are device state and are not backed up.
`apply(snapshot:)` ignores unknown keys and unreadable values.
**Why:** One coarse counter is simpler than per-key tracking and is correct for values that another process
can change. A backup key the app does not know is left in peace, but `MergePlan` counts it as a change on
every restore; that is accepted.

### BackupStore.apply is one save and rolls back on failure
**Question:** What does "apply a MergePlan in one save" do with other unsaved changes, and with errors?
**Choice:** Changes the context already held are saved first, in a save of their own. Then all upserts and
deletions of the plan are written and saved with one `save()`. On an error the context is rolled back, which
now can only undo the plan's own writes, and the error is rethrown. Settings are applied after the save
succeeded. A plan must be applied to the store it was made against (it holds whole records); when the store
may have changed since, `restore(_:)` makes the plan again.
**Why:** A restore is all or nothing, and a failed restore must not take an unrelated unsaved edit with it.
The rollback path has no test: nothing in an in-memory store can be made to fail between the writes and the
save.

### Saves do not ask `hasChanges` first
**Question:** `if context.hasChanges { try context.save() }` or always `save()`?
**Choice:** `RecordStore.save()`, `SeedStore` and `BackupStore.apply` always call `context.save()`.
**Why:** Saving a clean context does nothing, and the app's first rule is that a logged set is never lost: the
store must not depend on the context having counted a change before it is asked to save.

### The store file does not move between its two places
**Question:** The store is in the App Group folder, or in Application Support when the group is not available.
What if a build without the group ran first and a later build has the group?
**Choice:** Nothing is moved. The store that the earlier build wrote stays in Application Support and the app
opens a new, empty one in the group folder.
**Why:** On a device the group folder is missing only when the build is misconfigured (the entitlement and the
Info.plist identifier disagree); signing fails before that in the normal case, and CI checks the settings. A
safe move needs care (three SQLite files, a widget that may create the group store first) that this rare case
does not justify. It is listed as a weak spot in the hand-over report.

### AppGroup lives in LiftData
**Question:** The task wants an `AppGroup` helper usable from app, widgets and intents; `App/Shared` already
had one.
**Choice:** `LiftData.AppGroup` (`identifier`, `containerURL`, `userDefaults`, each also with a `Bundle`
parameter). `App/Shared/SharedConstants.swift` keeps the name as `typealias AppGroup = LiftData.AppGroup`.
`userDefaults` falls back to `UserDefaults.standard` when the group is not available.
**Why:** `ModelContainerFactory` and `SharedSettings` need it inside the package; one copy.

### ModelContainerFactory
**Question:** Details the architecture leaves open.
**Choice:** `make(inMemory:cloudSync:bundle:)` throws the typed `ModelContainerError`
(`storeLocationUnavailable`, `storeUnavailable`) and never traps. The store file is `NextSet.store` in the App
Group folder, or in Application Support when the group folder is `nil`. CloudKit is used only when `cloudSync`
is true, the store is on disk, the Info.plist flag `ICloudEnabled` is on and the Info.plist names a container
(`ICloudContainerIdentifier`). `cloudSync` is the caller's wish; the flag is the build's ability, read by the
factory itself (`isCloudSyncAvailable(in:)`). `make(storeURL:cloudKitContainerIdentifier:)` opens a store at
a given place (tests, UI-test temp stores) and trusts its caller.
**Why:** `ICloudContainerIdentifier` is filled in every build, also in one signed without the iCloud
entitlements; asking CloudKit for a container in such a build fails at launch. The flag and the entitlements
come from the same build setting, so checking the flag in the factory closes that path for every caller.
On the simulator `containerURL(forSecurityApplicationGroupIdentifier:)` can return a folder for any
identifier, so the fallback is tested with a `nil` identifier only.

### Not part of this step
**Question:** ARCHITECTURE section 4 also lists `WorkoutStore`, `PlanStore`, `ExerciseStore`, `BodyStore`,
`NutritionStore`.
**Choice:** Not built here. `RecordStore` gives them fetch / upsert / delete by UUID with parent touching.
**Why:** They belong to the feature work that defines their behaviour.
