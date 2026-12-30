# LiftData

The SwiftData layer of NextSet: `@Model` classes, record mapping, the container factory, the shared
settings and the data stores (docs/ARCHITECTURE.md section 4). It depends on `LiftCore` and on nothing else.

SwiftData exists only on Apple platforms, so this package **cannot be compiled in the Linux container**.
It is compiled and tested in CI on macOS as part of the Xcode project (`project.yml`); its tests live in
`Tests/NextSetTests` (files `LiftData*.swift`), which is hosted by the app. Syntax-check it on Linux with
`scripts/parse-check.sh`.

## What is in it

| Folder / file | Contents |
| --- | --- |
| `Models/` | The 13 `@Model` classes: `Exercise`, `Plan`, `PlanDay`, `PlanItem`, `Workout`, `WorkoutExercise`, `WorkoutSet`, `CardioEntry`, `BodyMeasurement`, `DailyNutrition`, `NutritionItem`, `SavedFood`, `Goal`, and the `RecordBacked` protocol they share. |
| `Mapping/` | `record` / `apply(_:context:)` for every model, the typed enum accessors and the sorted child accessors. |
| `AppSchema.swift` | `AppSchemaV1` (`VersionedSchema`), `AppMigrationPlan`, `AppSchema`. |
| `ModelContainerFactory.swift` | `ModelContainerFactory.make(inMemory:cloudSync:)` and `ModelContainerError`. |
| `AppGroup.swift` | The App Group identifier, folder and `UserDefaults` of the running bundle. |
| `Settings/SharedSettings.swift` | `SharedSettings`, the observable App Group `UserDefaults` wrapper. |
| `Stores/` | The stores the screens use, all `throws(StoreError)`, records in and out: `WorkoutStore` (+ `WorkoutStore+Editing`), `PlanStore`, `ExerciseStore`, `BodyStore`; `StoreChanges` (change counters per container), `UndoService` (the last delete), `TestFixtures` (synthetic history for tests and screenshots). Below them: `RecordStore` (fetch, upsert, delete by `uuid`), `BackupStore` (export, merge plan, restore), `SeedStore` (exercise library and example plan). |

## Rules the models follow (CloudKit)

- No unique constraints. `uuid` is indexed, not unique; every store method looks records up by `uuid`.
- Every stored property is optional or has a default value at its declaration.
- Every relationship is optional and has an inverse. The inverse is declared once, on the parent side.
- Delete rules: `.cascade` from a parent to its children (`Plan` → `PlanDay` → `PlanItem`,
  `Workout` → `WorkoutExercise` → `WorkoutSet`, `Workout` → `CardioEntry`, `DailyNutrition` → `NutritionItem`);
  `.nullify` for the references to `Exercise` and `PlanDay`.
- Enums are stored as their raw `String` (`loadTypeRaw`, `statusRaw`, …) with a typed accessor next to them.
- Children that have an order carry an explicit order field; read them through `orderedDays`, `orderedItems`,
  `orderedExercises`, `orderedCardio`, `orderedSets`.

`Tests/NextSetTests/LiftDataSchemaTests.swift` checks these rules against the compiled schema.

## Using it

```swift
let container = try ModelContainerFactory.make()            // App Group store, no CloudKit
let context = container.mainContext
try SeedStore(context: context).install(examplePlan: true)  // once, at onboarding

let store = RecordStore(context: context)
try store.upsert(workoutRecord)                             // LiftCore record in
let history = try store.workoutRecords(status: .done)       // LiftCore records out

let backup = BackupStore(context: context, settings: .shared)
let data = try backup.exportData()
try backup.restore(try BackupCoder.decode(data))
```

Screens do not use `RecordStore`: they go through the feature stores, which the app hands out as
`AppServices` (ARCHITECTURE section 5.2):

```swift
let workouts = WorkoutStore(context: context)
let open = try workouts.start(planDay: day.id)              // throws StoreError.openWorkoutExists
try workouts.markSetDone(set.id, in: open.id)               // saved at once; changes.openWorkout moves
try workouts.removeSet(set.id, in: open.id, undo: undo)     // undo.pending is set; undo.performUndo() puts it back
let result = try workouts.finish(open.id)
```

A change of a child made directly on the models must also `touch()` its parent (ARCHITECTURE section 4);
`RecordStore` and the feature stores do that for the changes made through them.

The decisions taken where the spec was silent are in `docs/DECISIONS.md`, D-178 to D-196, D-222 and D-225 to
D-248.
