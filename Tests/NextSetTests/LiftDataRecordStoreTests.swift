import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

@MainActor
@Suite("LiftData RecordStore")
struct LiftDataRecordStoreTests {
    // MARK: Upsert

    @Test("Writing every record twice creates no duplicates")
    func upsertTwice() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        #expect(try store.savedCounts() == Sample.everythingCounts)
        try store.write(Sample.everything)
        #expect(try store.savedCounts() == Sample.everythingCounts)
        #expect(try store.saved.contents() == Sample.everything)
    }

    @Test("An upsert with the same UUID updates the stored model")
    func upsertUpdates() throws {
        let store = try TestStore()
        let first = try store.records.upsert(Sample.fullExercise)
        var changed = Sample.fullExercise
        changed.name = "Wide-Grip Lat Pulldown"
        changed.machineSetting = nil
        changed.isArchived = false
        changed.updatedAt = Sample.time(500)
        let second = try store.records.upsert(changed)
        #expect(first === second)
        #expect(try store.saved.exerciseRecords() == [changed])
    }

    @Test("Every top-level kind can be written and read back by UUID")
    func upsertAndReadByUUID() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let saved = store.saved
        #expect(try saved.record(Exercise.self, uuid: Sample.bareExercise.id) == Sample.bareExercise)
        #expect(try saved.record(Plan.self, uuid: Sample.fullPlan.id) == Sample.fullPlan)
        #expect(try saved.record(PlanDay.self, uuid: Sample.fullPlanDay.id) == Sample.fullPlanDay)
        #expect(try saved.record(PlanItem.self, uuid: Sample.fullPlanItem.id) == Sample.fullPlanItem)
        #expect(try saved.record(Workout.self, uuid: Sample.fullWorkout.id) == Sample.fullWorkout)
        #expect(try saved.record(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id) == Sample.fullWorkoutExercise)
        #expect(try saved.record(WorkoutSet.self, uuid: Sample.fullSet.id) == Sample.fullSet)
        #expect(try saved.record(CardioEntry.self, uuid: Sample.workoutCardio.id) == Sample.workoutCardio)
        #expect(try saved.record(CardioEntry.self, uuid: Sample.fullCardio.id) == Sample.fullCardio)
        #expect(try saved.record(BodyMeasurement.self, uuid: Sample.fullMeasurement.id) == Sample.fullMeasurement)
        #expect(try saved.record(DailyNutrition.self, uuid: Sample.fullNutritionDay.id) == Sample.fullNutritionDay)
        #expect(try saved.record(NutritionItem.self, uuid: Sample.fullNutritionItem.id) == Sample.fullNutritionItem)
        #expect(try saved.record(SavedFood.self, uuid: Sample.fullSavedFood.id) == Sample.fullSavedFood)
        #expect(try saved.record(Goal.self, uuid: Sample.fullGoal.id) == Sample.fullGoal)
        #expect(try saved.record(Goal.self, uuid: Sample.id(424_242)) == nil)
        #expect(try saved.model(Workout.self, uuid: Sample.id(424_242)) == nil)
    }

    @Test("save: false leaves the change unsaved until save()")
    func deferredSave() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullGoal, save: false)
        #expect(try store.saved.count(Goal.self) == 0)
        #expect(try store.records.count(Goal.self) == 1)
        try store.records.save()
        #expect(try store.saved.count(Goal.self) == 1)
        try store.records.save()
        #expect(try store.saved.goalRecords() == [Sample.fullGoal])
    }

    // MARK: Children

    @Test("A set written into a workout exercise is added, and its parent is marked as changed")
    func upsertSet() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullWorkout)
        let newSet = SetRecord(id: Sample.id(219), order: 2, weightKg: 60, reps: 8, rir: 2, completedAt: Sample.time(8_000), updatedAt: Sample.time(8_001))
        let model = try store.records.upsert(newSet, inWorkoutExercise: Sample.fullWorkoutExercise.id)
        #expect(model.workoutExercise?.uuid == Sample.fullWorkoutExercise.id)

        let entry = try #require(try store.saved.record(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id))
        #expect(entry.sets == [Sample.fullSet, Sample.bareSet, newSet])
        #expect(entry.updatedAt == Sample.time(8_001))
        // The grandparent is not touched: only the list of the direct parent changed.
        #expect(try store.saved.record(Workout.self, uuid: Sample.fullWorkout.id)?.updatedAt == Sample.fullWorkout.updatedAt)
    }

    @Test("Changing a set that is already there does not touch its parent")
    func upsertExistingSet() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullWorkout)
        var edited = Sample.bareSet
        edited.weightKg = 70
        edited.reps = 6
        edited.completedAt = Sample.time(9_000)
        edited.updatedAt = Sample.time(9_001)
        try store.records.upsert(edited, inWorkoutExercise: Sample.fullWorkoutExercise.id)

        let entry = try #require(try store.saved.record(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id))
        #expect(entry.sets == [Sample.fullSet, edited])
        #expect(entry.updatedAt == Sample.fullWorkoutExercise.updatedAt)
        #expect(try store.savedCounts()["WorkoutSet"] == 2)
    }

    @Test("A set written into another workout exercise moves, and both parents are marked as changed")
    func upsertMovesSet() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullWorkout)
        var moved = Sample.fullSet
        moved.updatedAt = Sample.time(9_500)
        try store.records.upsert(moved, inWorkoutExercise: Sample.bareWorkoutExercise.id)

        let workout = try #require(try store.saved.record(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(workout.exercises[0].sets == [Sample.bareSet])
        #expect(workout.exercises[1].sets == [moved])
        #expect(workout.exercises[0].updatedAt == Sample.time(9_500))
        #expect(workout.exercises[1].updatedAt == Sample.time(9_500))
        #expect(try store.savedCounts()["WorkoutSet"] == 2)
    }

    @Test("Days, items, workout exercises and nutrition items can be written one by one")
    func upsertOtherChildren() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.barePlan)
        try store.records.upsert(Sample.bareWorkout)
        try store.records.upsert(Sample.bareNutritionDay)

        let day = try store.records.upsert(Sample.barePlanDay, inPlan: Sample.barePlan.id)
        #expect(day.plan?.uuid == Sample.barePlan.id)
        let item = try store.records.upsert(Sample.fullPlanItem, inPlanDay: Sample.barePlanDay.id)
        #expect(item.planDay === day)
        let entry = try store.records.upsert(Sample.fullWorkoutExercise, inWorkout: Sample.bareWorkout.id)
        #expect(entry.workout?.uuid == Sample.bareWorkout.id)
        let food = try store.records.upsert(Sample.fullNutritionItem, inDay: Sample.bareNutritionDay.id)
        #expect(food.day?.uuid == Sample.bareNutritionDay.id)

        let saved = store.saved
        let plan = try #require(try saved.record(Plan.self, uuid: Sample.barePlan.id))
        var expectedDay = Sample.barePlanDay
        expectedDay.items = [Sample.fullPlanItem]
        // The day's own time stamp (23) is newer than the item's (20), so it stays.
        #expect(plan.days == [expectedDay])
        #expect(plan.updatedAt == Sample.barePlan.updatedAt)

        let workout = try #require(try saved.record(Workout.self, uuid: Sample.bareWorkout.id))
        #expect(workout.exercises == [Sample.fullWorkoutExercise])
        #expect(workout.updatedAt == Sample.bareWorkout.updatedAt)

        let nutrition = try #require(try saved.record(DailyNutrition.self, uuid: Sample.bareNutritionDay.id))
        #expect(nutrition.items == [Sample.fullNutritionItem])
    }

    @Test("A parent older than its new child takes the child's time stamp")
    func parentTouchedByNewChild() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.barePlan)
        var day = Sample.barePlanDay
        day.updatedAt = Sample.time(70_000)
        try store.records.upsert(day, inPlan: Sample.barePlan.id)
        #expect(try store.saved.record(Plan.self, uuid: Sample.barePlan.id)?.updatedAt == Sample.time(70_000))
    }

    @Test("Writing a child under a parent that is not in the store fails with parentNotFound")
    func parentNotFound() throws {
        let store = try TestStore()
        let missing = Sample.id(31_337)
        #expect(throws: RecordStoreError.parentNotFound(kind: .plan, uuid: missing)) {
            try store.records.upsert(Sample.barePlanDay, inPlan: missing)
        }
        #expect(throws: RecordStoreError.parentNotFound(kind: .planDay, uuid: missing)) {
            try store.records.upsert(Sample.barePlanItem, inPlanDay: missing)
        }
        #expect(throws: RecordStoreError.parentNotFound(kind: .workout, uuid: missing)) {
            try store.records.upsert(Sample.bareWorkoutExercise, inWorkout: missing)
        }
        #expect(throws: RecordStoreError.parentNotFound(kind: .workoutExercise, uuid: missing)) {
            try store.records.upsert(Sample.bareSet, inWorkoutExercise: missing)
        }
        #expect(throws: RecordStoreError.parentNotFound(kind: .dailyNutrition, uuid: missing)) {
            try store.records.upsert(Sample.bareNutritionItem, inDay: missing)
        }
        #expect(try store.savedCounts().values.allSatisfy { $0 == 0 })
    }

    // MARK: Cardio

    @Test("Cardio goes where its workoutID says and can move in and out of a workout")
    func cardioPlacement() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.bareWorkout)
        try store.records.upsert(Sample.fullCardio)
        #expect(try store.saved.cardioRecords() == [Sample.fullCardio])

        var inside = Sample.fullCardio
        inside.workoutID = Sample.bareWorkout.id
        inside.updatedAt = Sample.time(95_000)
        try store.records.upsert(inside)
        #expect(try store.saved.cardioRecords().isEmpty)
        var workout = try #require(try store.saved.record(Workout.self, uuid: Sample.bareWorkout.id))
        #expect(workout.cardio == [inside])
        #expect(workout.updatedAt == Sample.time(95_000))

        var outside = inside
        outside.workoutID = nil
        outside.updatedAt = Sample.time(96_000)
        try store.records.upsert(outside)
        #expect(try store.saved.cardioRecords() == [outside])
        workout = try #require(try store.saved.record(Workout.self, uuid: Sample.bareWorkout.id))
        #expect(workout.cardio.isEmpty)
        #expect(workout.updatedAt == Sample.time(96_000))
        #expect(try store.savedCounts()["CardioEntry"] == 1)
    }

    @Test("Cardio that names a workout which is not in the store stands on its own")
    func cardioWithUnknownWorkout() throws {
        let store = try TestStore()
        var record = Sample.bareCardio
        record.workoutID = Sample.id(55_555)
        try store.records.upsert(record)
        #expect(try store.saved.cardioRecords() == [Sample.bareCardio])
    }

    // MARK: Delete

    @Test("Deleting a workout deletes its exercises, sets and cardio")
    func deleteWorkout() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        #expect(try store.records.delete(Workout.self, uuid: Sample.fullWorkout.id))
        var expected = Sample.everythingCounts
        expected["Workout"] = 1
        expected["WorkoutExercise"] = 0
        expected["WorkoutSet"] = 0
        expected["CardioEntry"] = 2
        #expect(try store.savedCounts() == expected)
        #expect(try !store.records.delete(Workout.self, uuid: Sample.fullWorkout.id))
    }

    @Test("Deleting a plan deletes its days and items; deleting a nutrition day deletes its items")
    func deletePlanAndNutritionDay() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let plan = try #require(try store.records.model(Plan.self, uuid: Sample.fullPlan.id))
        try store.records.delete(plan)
        try store.records.delete(DailyNutrition.self, uuid: Sample.fullNutritionDay.id)
        var expected = Sample.everythingCounts
        expected["Plan"] = 1
        expected["PlanDay"] = 0
        expected["PlanItem"] = 0
        expected["DailyNutrition"] = 1
        expected["NutritionItem"] = 0
        #expect(try store.savedCounts() == expected)
        // The workout that was started from a deleted day keeps the day's UUID, name and colour.
        let workout = try #require(try store.saved.record(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(workout == Sample.fullWorkout)
    }

    @Test("Deleting a child removes it from its parent and marks the parent as changed")
    func deleteChild() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullWorkout)
        let now = Sample.time(99_000)
        #expect(try store.records.delete(WorkoutSet.self, uuid: Sample.fullSet.id, now: now))

        let workout = try #require(try store.saved.record(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(workout.exercises[0].sets == [Sample.bareSet])
        #expect(workout.exercises[0].updatedAt == now)
        #expect(workout.updatedAt == Sample.fullWorkout.updatedAt)

        #expect(try store.records.delete(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id, now: now))
        #expect(try store.records.delete(CardioEntry.self, uuid: Sample.workoutCardio.id, now: now))
        let after = try #require(try store.saved.record(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(after.exercises == [Sample.bareWorkoutExercise])
        #expect(after.cardio.isEmpty)
        #expect(after.updatedAt == now)
        let counts = try store.savedCounts()
        #expect(counts["WorkoutSet"] == 0 && counts["WorkoutExercise"] == 1 && counts["CardioEntry"] == 0)
    }

    @Test("deleteAll empties the store")
    func deleteAll() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        try store.records.deleteAll()
        #expect(try store.savedCounts().values.allSatisfy { $0 == 0 })
        #expect(try store.saved.contents().isEmpty)
    }

    // MARK: Exercises

    @Test("An exercise without history is deleted, one with history is archived")
    func removeExercise() throws {
        let store = try TestStore()
        var used = Sample.fullExercise
        used.isArchived = false
        try store.records.upsert(used)
        try store.records.upsert(Sample.bareExercise)
        var workout = Sample.fullWorkout
        workout.exercises = [Sample.fullWorkoutExercise]
        try store.records.upsert(workout)
        try store.records.upsert(Sample.fullPlan)

        let now = Sample.time(123_456)
        #expect(try store.records.removeExercise(uuid: used.id, now: now) == .archived)
        #expect(try store.records.removeExercise(uuid: Sample.bareExercise.id, now: now) == .deleted)
        #expect(try store.records.removeExercise(uuid: Sample.id(77_777), now: now) == .notFound)

        var archived = used
        archived.isArchived = true
        archived.updatedAt = now
        #expect(try store.saved.exerciseRecords() == [archived])
        // History and plan items still name the exercises by UUID.
        #expect(try store.saved.record(Workout.self, uuid: workout.id) == workout)
        #expect(try store.saved.record(Plan.self, uuid: Sample.fullPlan.id) == Sample.fullPlan)
    }

    @Test("History that only names an exercise by UUID still counts as history")
    func removeExerciseWithUnlinkedHistory() throws {
        let store = try TestStore()
        let exercise = try store.records.upsert(Sample.bareExercise)
        var workout = Sample.bareWorkout
        workout.exercises = [Sample.bareWorkoutExercise]
        let entry = try #require(try store.records.upsert(workout).orderedExercises.first)
        #expect(exercise.hasHistory)
        entry.exercise = nil
        try store.context.save()
        #expect(!exercise.hasHistory)
        #expect(try store.records.removeExercise(uuid: exercise.uuid, now: Sample.time(1)) == .archived)
    }

    @Test("The generic delete archives an exercise that has history and deletes one that has none")
    func deleteExerciseKeepsHistory() throws {
        let store = try TestStore()
        var used = Sample.fullExercise
        used.isArchived = false
        try store.records.upsert(used)
        try store.records.upsert(Sample.bareExercise)
        var workout = Sample.fullWorkout
        workout.exercises = [Sample.fullWorkoutExercise]
        try store.records.upsert(workout)

        let now = Sample.time(123_456)
        #expect(try store.records.delete(Exercise.self, uuid: used.id, now: now))
        var archived = used
        archived.isArchived = true
        archived.updatedAt = now
        #expect(try store.saved.record(Exercise.self, uuid: used.id) == archived)

        // Removing an archived exercise again changes nothing, not even its time stamp.
        let later = Sample.time(999_999)
        let model = try #require(try store.records.model(Exercise.self, uuid: used.id))
        try store.records.delete(model, now: later)
        #expect(try store.records.removeExercise(uuid: used.id, now: later) == .archived)
        #expect(try store.saved.record(Exercise.self, uuid: used.id) == archived)

        let unused = try #require(try store.records.model(Exercise.self, uuid: Sample.bareExercise.id))
        try store.records.delete(unused, now: now)
        #expect(try store.saved.record(Exercise.self, uuid: Sample.bareExercise.id) == nil)
        #expect(try !store.records.delete(Exercise.self, uuid: Sample.bareExercise.id, now: now))
        #expect(try store.saved.exerciseRecords() == [archived])
        #expect(try store.saved.record(Workout.self, uuid: workout.id) == workout)
    }

    @Test("Removing an exercise removes every stored copy of its UUID")
    func removeDuplicateExercises() throws {
        let store = try TestStore()
        var older = Sample.bareExercise
        older.updatedAt = Sample.time(1)
        try Exercise.insert(older, into: store.context)
        try Exercise.insert(Sample.bareExercise, into: store.context)
        try store.context.save()
        #expect(try store.saved.count(Exercise.self) == 2)
        #expect(try store.records.removeExercise(uuid: older.id, now: Sample.time(5)) == .deleted)
        #expect(try store.saved.count(Exercise.self) == 0)
    }

    // MARK: Reading

    @Test("Records come back in a fixed order")
    func readOrder() throws {
        let store = try TestStore()
        let names = ["Squat", "bench press", "Arnold Press", "Deadlift"]
        for (index, name) in names.enumerated() {
            try store.records.upsert(Sample.exercise(900 + index, name: name), save: false)
        }
        for (index, order) in [2, 0, 1].enumerated() {
            try store.records.upsert(PlanRecord(id: Sample.id(910 + index), name: "P\(order)", isActive: false, sortOrder: order, updatedAt: Sample.time(1)), save: false)
        }
        for (index, start) in [300.0, 100.0, 200.0].enumerated() {
            let status: WorkoutStatus = index == 1 ? .open : .done
            try store.records.upsert(
                WorkoutRecord(id: Sample.id(920 + index), name: "W", colorHex: "", startedAt: Sample.time(start), status: status, updatedAt: Sample.time(1)),
                save: false
            )
        }
        for (index, offset) in [50.0, 10.0, 30.0].enumerated() {
            let kind: MeasurementKind = index == 2 ? .waist : .weight
            try store.records.upsert(
                BodyMeasurementRecord(id: Sample.id(930 + index), date: Sample.time(offset), kind: kind, value: 80, updatedAt: Sample.time(1)),
                save: false
            )
            try store.records.upsert(CardioRecord(id: Sample.id(940 + index), date: Sample.time(offset), type: CardioType.walk, updatedAt: Sample.time(1)), save: false)
        }
        for (index, key) in ["2027-02-01", "2026-12-31", "2027-01-15"].enumerated() {
            try store.records.upsert(DailyNutritionRecord(id: Sample.id(950 + index), dayKey: key, updatedAt: Sample.time(1)), save: false)
        }
        for (index, name) in ["Yoghurt", "Apple", "Milk"].enumerated() {
            try store.records.upsert(SavedFoodRecord(id: Sample.id(960 + index), name: name, updatedAt: Sample.time(1)), save: false)
        }
        for number in [972, 970, 971] {
            try store.records.upsert(GoalRecord(id: Sample.id(number), updatedAt: Sample.time(1)), save: false)
        }
        try store.records.save()

        let saved = store.saved
        let expectedNames = BackupContents(exercises: try saved.records(Exercise.self)).canonicalized().exercises.map(\.name)
        #expect(try saved.exerciseRecords().map(\.name) == expectedNames)
        #expect(Set(expectedNames) == Set(names))
        #expect(try saved.planRecords().map(\.sortOrder) == [0, 1, 2])
        #expect(try saved.workoutRecords().map(\.startedAt) == [Sample.time(100), Sample.time(200), Sample.time(300)])
        #expect(try saved.workoutRecords(status: .done).map(\.startedAt) == [Sample.time(200), Sample.time(300)])
        #expect(try saved.workoutRecords(status: .open).map(\.id) == [Sample.id(921)])
        #expect(try saved.bodyMeasurementRecords().map(\.date) == [Sample.time(10), Sample.time(30), Sample.time(50)])
        #expect(try saved.bodyMeasurementRecords(kind: .waist).map(\.id) == [Sample.id(932)])
        #expect(try saved.bodyMeasurementRecords(kind: .weight).map(\.date) == [Sample.time(10), Sample.time(50)])
        #expect(try saved.cardioRecords().map(\.date) == [Sample.time(10), Sample.time(30), Sample.time(50)])
        #expect(try saved.dailyNutritionRecords().map(\.dayKey) == ["2026-12-31", "2027-01-15", "2027-02-01"])
        #expect(try saved.savedFoodRecords().map(\.name) == ["Apple", "Milk", "Yoghurt"])
        #expect(try saved.goalRecords().map(\.id) == [Sample.id(970), Sample.id(971), Sample.id(972)])
    }

    @Test("A workout with an unknown stored status is listed as what it reads as")
    func unknownStatusFilter() throws {
        let store = try TestStore()
        func workout(_ number: Int, start: Double, end: Double?, status: WorkoutStatus) -> WorkoutRecord {
            WorkoutRecord(
                id: Sample.id(number),
                name: "W",
                colorHex: "",
                startedAt: Sample.time(start),
                endedAt: end.map(Sample.time),
                status: status,
                updatedAt: Sample.time(1)
            )
        }
        try store.records.upsert(workout(981, start: 100, end: nil, status: .open), save: false)
        try store.records.upsert(workout(982, start: 200, end: 250, status: .done), save: false)
        let ended = try store.records.upsert(workout(983, start: 300, end: 350, status: .done), save: false)
        ended.statusRaw = "archived"
        let running = try store.records.upsert(workout(984, start: 400, end: nil, status: .open), save: false)
        running.statusRaw = "paused"
        try store.records.save()

        let saved = store.saved
        #expect(try saved.workoutRecords().map(\.id) == [981, 982, 983, 984].map(Sample.id))
        #expect(try saved.workoutRecords(status: .done).map(\.id) == [Sample.id(982), Sample.id(983)])
        #expect(try saved.workoutRecords(status: .open).map(\.id) == [Sample.id(981), Sample.id(984)])
    }

    @Test("Measurements of an unknown kind are kept apart from weight and waist")
    func unknownMeasurementKind() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.bareMeasurement, save: false)
        try store.records.upsert(Sample.fullMeasurement, save: false)
        let hips = try store.records.upsert(
            BodyMeasurementRecord(id: Sample.id(985), date: Sample.time(300), kind: .other, value: 101, updatedAt: Sample.time(301)),
            save: false
        )
        #expect(hips.kindRaw == "other")
        hips.kindRaw = "hips"
        try store.records.save()

        let saved = store.saved
        #expect(try saved.bodyMeasurementRecords().count == 3)
        #expect(try saved.bodyMeasurementRecords(kind: .weight).map(\.id) == [Sample.bareMeasurement.id])
        #expect(try saved.bodyMeasurementRecords(kind: .waist).map(\.id) == [Sample.fullMeasurement.id])
        let other = try saved.bodyMeasurementRecords(kind: .other)
        #expect(other.map(\.id) == [Sample.id(985)])
        #expect(other.first?.value == 101)
    }

    @Test("contents() is everything in the store in normal form, with the settings given")
    func contents() throws {
        let store = try TestStore()
        #expect(try store.records.contents().isEmpty)
        try store.write(Sample.everything)
        #expect(try store.saved.contents() == Sample.everything)
        var withSettings = Sample.everything
        withSettings.settings = ["weightUnit": "lb"]
        #expect(try store.saved.contents(settings: ["weightUnit": "lb"]) == withSettings)
        #expect(try store.saved.contents().canonicalized() == store.saved.contents())
    }

    @Test("models(where:sortBy:) and count read the models themselves")
    func readModels() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        #expect(try store.records.count(WorkoutSet.self) == 2)
        let sets = try store.records.models(WorkoutSet.self, sortBy: [SortDescriptor(\.order)])
        #expect(sets.map(\.uuid) == [Sample.fullSet.id, Sample.bareSet.id])
        let done = try store.records.models(WorkoutSet.self, where: #Predicate<WorkoutSet> { $0.completedAt != nil })
        #expect(done.map(\.uuid) == [Sample.fullSet.id])
        #expect(try store.records.records(BodyMeasurement.self).count == 2)
    }

    @Test("When a UUID is stored twice, reads and writes use the newest version")
    func duplicateUUIDs() throws {
        let store = try TestStore()
        var older = Sample.bareExercise
        older.name = "Older copy"
        older.updatedAt = Sample.time(1)
        var newer = Sample.bareExercise
        newer.name = "Newer copy"
        newer.updatedAt = Sample.time(2)
        try Exercise.insert(older, into: store.context)
        try Exercise.insert(newer, into: store.context)
        try store.context.save()
        #expect(try store.saved.count(Exercise.self) == 2)

        #expect(try store.saved.record(Exercise.self, uuid: older.id) == newer)
        #expect(try store.saved.exerciseRecords() == [newer])
        #expect(try store.saved.contents().exercises == [newer])

        var edited = newer
        edited.name = "Edited"
        edited.updatedAt = Sample.time(3)
        try store.records.upsert(edited)
        #expect(try store.saved.count(Exercise.self) == 2)
        #expect(try store.saved.exerciseRecords() == [edited])
    }

    @Test("relinkReferences repairs links that were cleared")
    func relink() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let item = try #require(try store.records.model(PlanItem.self, uuid: Sample.fullPlanItem.id))
        let entry = try #require(try store.records.model(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id))
        let workout = try #require(try store.records.model(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(item.exercise != nil && entry.exercise != nil && workout.planDay != nil)
        item.exercise = nil
        entry.exercise = nil
        workout.planDay = nil
        try store.context.save()

        try store.records.relinkReferences()
        #expect(item.exercise?.uuid == Sample.fullExercise.id)
        #expect(entry.exercise?.uuid == Sample.fullExercise.id)
        #expect(workout.planDay?.uuid == Sample.fullPlanDay.id)
        #expect(try store.saved.contents() == Sample.everything)
    }
}

/// The delete rules of the schema itself, without the store's own clean-up: what SwiftData does
/// when a parent is deleted straight through the context.
@MainActor
@Suite("LiftData delete rules")
struct LiftDataDeleteRuleTests {
    @Test("Deleting a plan cascades to its days and items")
    func planCascade() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let plan = try #require(try store.records.model(Plan.self, uuid: Sample.fullPlan.id))
        store.context.delete(plan)
        try store.context.save()
        let counts = try store.savedCounts()
        #expect(counts["Plan"] == 1 && counts["PlanDay"] == 0 && counts["PlanItem"] == 0)
        #expect(counts["Exercise"] == 2 && counts["Workout"] == 2)
    }

    @Test("Deleting a workout cascades to its exercises, sets and cardio")
    func workoutCascade() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let workout = try #require(try store.records.model(Workout.self, uuid: Sample.fullWorkout.id))
        store.context.delete(workout)
        try store.context.save()
        let counts = try store.savedCounts()
        #expect(counts["Workout"] == 1 && counts["WorkoutExercise"] == 0 && counts["WorkoutSet"] == 0)
        #expect(counts["CardioEntry"] == 2)
        #expect(counts["Exercise"] == 2 && counts["PlanDay"] == 2)
    }

    @Test("Deleting a workout exercise cascades to its sets only")
    func workoutExerciseCascade() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let entry = try #require(try store.records.model(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id))
        store.context.delete(entry)
        try store.context.save()
        let counts = try store.savedCounts()
        #expect(counts["Workout"] == 2 && counts["WorkoutExercise"] == 1 && counts["WorkoutSet"] == 0)
    }

    @Test("Deleting a nutrition day cascades to its items")
    func nutritionCascade() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let day = try #require(try store.records.model(DailyNutrition.self, uuid: Sample.fullNutritionDay.id))
        store.context.delete(day)
        try store.context.save()
        let counts = try store.savedCounts()
        #expect(counts["DailyNutrition"] == 1 && counts["NutritionItem"] == 0)
    }

    @Test("Deleting an exercise clears the links to it but keeps plan items, history and their UUID")
    func exerciseNullify() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let exercise = try #require(try store.records.model(Exercise.self, uuid: Sample.fullExercise.id))
        store.context.delete(exercise)
        try store.context.save()

        let saved = store.saved
        var expected = Sample.everythingCounts
        expected["Exercise"] = 1
        #expect(try store.savedCounts() == expected)
        let item = try #require(try saved.model(PlanItem.self, uuid: Sample.fullPlanItem.id))
        #expect(item.exercise == nil && item.exerciseID == Sample.fullExercise.id)
        let entry = try #require(try saved.model(WorkoutExercise.self, uuid: Sample.fullWorkoutExercise.id))
        #expect(entry.exercise == nil && entry.exerciseID == Sample.fullExercise.id)
        #expect(try saved.record(Plan.self, uuid: Sample.fullPlan.id) == Sample.fullPlan)
        #expect(try saved.record(Workout.self, uuid: Sample.fullWorkout.id) == Sample.fullWorkout)
    }

    @Test("Deleting a plan day clears the link from its workouts but keeps them")
    func planDayNullify() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        let day = try #require(try store.records.model(PlanDay.self, uuid: Sample.fullPlanDay.id))
        store.context.delete(day)
        try store.context.save()

        let workout = try #require(try store.saved.model(Workout.self, uuid: Sample.fullWorkout.id))
        #expect(workout.planDay == nil && workout.planDayID == Sample.fullPlanDay.id)
        #expect(workout.record == Sample.fullWorkout)
        let counts = try store.savedCounts()
        #expect(counts["PlanDay"] == 1 && counts["PlanItem"] == 0 && counts["Workout"] == 2)
    }
}
