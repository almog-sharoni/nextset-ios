import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// Record -> model -> record round trips for every model, with every field set and with every
/// optional field empty.
@MainActor
@Suite("LiftData mapping: round trips")
struct LiftDataRoundTripTests {
    /// Stores `record`, reads it back before the save, after the save through another context, and
    /// after copying the stored record into a second store. All three must equal the original.
    private func roundTrip<Model: RecordBacked>(_ type: Model.Type, _ record: Model.Record) throws {
        let store = try TestStore()
        let model = try Model.insert(record, into: store.context)
        #expect(model.uuid == record.id)
        #expect(model.updatedAt == record.updatedAt)
        #expect(model.record == record)

        try store.context.save()
        let stored = try #require(try store.saved.record(type, uuid: record.id))
        #expect(stored == record)

        let second = try TestStore()
        let copy = try Model.insert(stored, into: second.context)
        try second.context.save()
        #expect(copy.record == record)
        #expect(try second.saved.record(type, uuid: record.id) == record)
    }

    @Test("Exercise, all fields")
    func exerciseFull() throws { try roundTrip(Exercise.self, Sample.fullExercise) }

    @Test("Exercise, optionals empty")
    func exerciseBare() throws { try roundTrip(Exercise.self, Sample.bareExercise) }

    @Test("Plan with days and items, all fields")
    func planFull() throws { try roundTrip(Plan.self, Sample.fullPlan) }

    @Test("Plan, optionals empty, no days")
    func planBare() throws { try roundTrip(Plan.self, Sample.barePlan) }

    @Test("PlanDay with items, all fields")
    func planDayFull() throws { try roundTrip(PlanDay.self, Sample.fullPlanDay) }

    @Test("PlanDay, optionals empty, no items")
    func planDayBare() throws { try roundTrip(PlanDay.self, Sample.barePlanDay) }

    @Test("PlanItem, all fields")
    func planItemFull() throws { try roundTrip(PlanItem.self, Sample.fullPlanItem) }

    @Test("PlanItem, optionals empty")
    func planItemBare() throws { try roundTrip(PlanItem.self, Sample.barePlanItem) }

    @Test("Workout with exercises, sets and cardio, all fields")
    func workoutFull() throws { try roundTrip(Workout.self, Sample.fullWorkout) }

    @Test("Workout, optionals empty, no children")
    func workoutBare() throws { try roundTrip(Workout.self, Sample.bareWorkout) }

    @Test("WorkoutExercise with sets and a suggestion, all fields")
    func workoutExerciseFull() throws { try roundTrip(WorkoutExercise.self, Sample.fullWorkoutExercise) }

    @Test("WorkoutExercise, optionals empty, no sets")
    func workoutExerciseBare() throws { try roundTrip(WorkoutExercise.self, Sample.bareWorkoutExercise) }

    @Test("WorkoutSet, all fields")
    func setFull() throws { try roundTrip(WorkoutSet.self, Sample.fullSet) }

    @Test("WorkoutSet, weight, reps, RIR and completion empty")
    func setBare() throws { try roundTrip(WorkoutSet.self, Sample.bareSet) }

    @Test("CardioEntry on its own, all fields")
    func cardioFull() throws { try roundTrip(CardioEntry.self, Sample.fullCardio) }

    @Test("CardioEntry, optionals empty")
    func cardioBare() throws { try roundTrip(CardioEntry.self, Sample.bareCardio) }

    @Test("BodyMeasurement, all fields")
    func measurementFull() throws { try roundTrip(BodyMeasurement.self, Sample.fullMeasurement) }

    @Test("BodyMeasurement, defaults")
    func measurementBare() throws { try roundTrip(BodyMeasurement.self, Sample.bareMeasurement) }

    @Test("DailyNutrition with items, all fields")
    func nutritionDayFull() throws { try roundTrip(DailyNutrition.self, Sample.fullNutritionDay) }

    @Test("DailyNutrition, optionals empty, no items")
    func nutritionDayBare() throws { try roundTrip(DailyNutrition.self, Sample.bareNutritionDay) }

    @Test("NutritionItem, all fields")
    func nutritionItemFull() throws { try roundTrip(NutritionItem.self, Sample.fullNutritionItem) }

    @Test("NutritionItem, optionals empty")
    func nutritionItemBare() throws { try roundTrip(NutritionItem.self, Sample.bareNutritionItem) }

    @Test("SavedFood, all fields")
    func savedFoodFull() throws { try roundTrip(SavedFood.self, Sample.fullSavedFood) }

    @Test("SavedFood, optionals empty")
    func savedFoodBare() throws { try roundTrip(SavedFood.self, Sample.bareSavedFood) }

    @Test("Goal, all fields")
    func goalFull() throws { try roundTrip(Goal.self, Sample.fullGoal) }

    @Test("Goal, every value empty")
    func goalBare() throws { try roundTrip(Goal.self, Sample.bareGoal) }

    @Test("Every suggestion reason survives the JSON column", arguments: [
        SuggestionReason.allSetsAtTop(sets: 3, topReps: 12, lowestRIR: 2),
        .repsBelowTop(setsAtTop: 1, sets: 3, topReps: 12),
        .lowRIR(lowestRIR: 0.5),
        .missingRIR(missing: 1, sets: 3),
        .missingSets(done: 2, planned: 3),
        .missingWeight(missing: 1, sets: 3),
        .missingReps(missing: 2, sets: 3),
        .increaseTooHard(lowestRIR: 0),
        .noHistory,
        .notFeelingWell,
        .deloadWeek,
        .unspecified,
    ])
    func suggestionReasons(reason: SuggestionReason) throws {
        var record = Sample.bareWorkoutExercise
        record.suggestion = Suggestion(kind: .hold, weightKg: 40, repsLow: 8, repsHigh: 10, reason: reason)
        record.suggestionAccepted = false
        try roundTrip(WorkoutExercise.self, record)
    }

    @Test("A blank model reads as an empty record, never as invented values")
    func blankModels() throws {
        let set = WorkoutSet()
        #expect(set.weightKg == nil && set.reps == nil && set.rir == nil && set.completedAt == nil)
        #expect(set.type == .working && !set.isDone)
        let goal = Goal()
        #expect(goal.record == GoalRecord(id: goal.uuid, updatedAt: .distantPast))
        let workout = Workout()
        #expect(workout.status == .open && workout.endedAt == nil && workout.averageHeartRate == nil)
        #expect(workout.orderedExercises.isEmpty && workout.orderedCardio.isEmpty)
        let entry = WorkoutExercise()
        #expect(entry.suggestion == nil && entry.suggestionAccepted == nil && entry.machine == nil)
        #expect(Exercise().uuid != Exercise().uuid)
    }
}

/// Typed accessors, ordered children and the rules of `apply`.
@MainActor
@Suite("LiftData mapping: accessors, order and apply")
struct LiftDataApplyTests {
    // MARK: Typed accessors

    @Test("Enums are stored as raw strings and read through typed accessors")
    func enumAccessors() throws {
        let store = try TestStore()
        let exercise = try Exercise.insert(Sample.fullExercise, into: store.context)
        #expect(exercise.muscleGroupRaw == "back" && exercise.equipmentRaw == "cable" && exercise.loadTypeRaw == "perHand")
        exercise.muscleGroup = .quads
        exercise.equipment = .smithMachine
        exercise.loadType = .platesOnly
        #expect(exercise.muscleGroupRaw == "quads" && exercise.equipmentRaw == "smithMachine")
        #expect(exercise.loadTypeRaw == "platesOnly")
        #expect(exercise.record.loadType == .platesOnly)

        let workout = try Workout.insert(Sample.fullWorkout, into: store.context)
        #expect(workout.statusRaw == "done")
        workout.status = .open
        #expect(workout.statusRaw == "open")

        let set = try WorkoutSet.insert(Sample.fullSet, into: store.context)
        #expect(set.typeRaw == "drop" && set.isDone)
        set.type = .failure
        #expect(set.typeRaw == "failure")

        let measurement = try BodyMeasurement.insert(Sample.fullMeasurement, into: store.context)
        #expect(measurement.kindRaw == "waist")
        measurement.kind = .weight
        #expect(measurement.kindRaw == "weight")
    }

    @Test("Unknown raw values fall back instead of failing")
    func unknownRawValues() throws {
        let store = try TestStore()
        let exercise = try Exercise.insert(Sample.bareExercise, into: store.context)
        exercise.muscleGroupRaw = "from the future"
        exercise.equipmentRaw = "from the future"
        exercise.loadTypeRaw = "from the future"
        #expect(exercise.muscleGroup == MuscleGroup.unknownFallback)
        #expect(exercise.equipment == Equipment.unknownFallback)
        #expect(exercise.loadType == LoadType.unknownFallback)

        let workout = try Workout.insert(Sample.bareWorkout, into: store.context)
        // An unknown status reads like LiftCore decodes it: open while the workout has no end,
        // done once it has one, so a finished workout is never taken for the open one.
        workout.statusRaw = "paused"
        #expect(workout.status == .open)
        #expect(workout.record.status == .open)
        workout.endedAt = Sample.time(95_000)
        #expect(workout.status == .done)
        #expect(workout.record.status == .done)
        #expect(workout.statusRaw == "paused")

        let set = try WorkoutSet.insert(Sample.bareSet, into: store.context)
        set.typeRaw = "giant"
        #expect(set.type == .working)

        let measurement = try BodyMeasurement.insert(Sample.bareMeasurement, into: store.context)
        // A number of an unknown kind is never read as a body weight.
        measurement.kindRaw = "hips"
        #expect(measurement.kind == .other)
        #expect(measurement.kind == MeasurementKind.unknownFallback)
        #expect(measurement.record.kind == .other)
        #expect(measurement.record.value == Sample.bareMeasurement.value)
    }

    @Test("A cardio type is a known type or a custom name")
    func cardioTypes() throws {
        let store = try TestStore()
        let custom = try CardioEntry.insert(Sample.fullCardio, into: store.context)
        #expect(custom.type == "Hill walk" && custom.knownType == nil && custom.isStandalone)
        let known = try CardioEntry.insert(Sample.bareCardio, into: store.context)
        #expect(known.knownType == .walk)
    }

    @Test("The suggestion is stored as JSON; unreadable data reads as no suggestion")
    func suggestionStorage() throws {
        let store = try TestStore()
        let entry = try WorkoutExercise.insert(Sample.fullWorkoutExercise, into: store.context)
        #expect(entry.suggestionData != nil)
        #expect(entry.suggestion == Sample.fullSuggestion)

        entry.suggestion = nil
        #expect(entry.suggestionData == nil && entry.record.suggestion == nil)

        entry.suggestionData = Data("not json".utf8)
        #expect(entry.suggestion == nil)

        entry.suggestion = Suggestion(kind: .hold, reason: .notFeelingWell)
        #expect(entry.record.suggestion == Suggestion(kind: .hold, reason: .notFeelingWell))
    }

    @Test("touch sets updatedAt")
    func touch() throws {
        let store = try TestStore()
        let exercise = try Exercise.insert(Sample.fullExercise, into: store.context)
        exercise.touch(at: Sample.time(77))
        #expect(exercise.updatedAt == Sample.time(77))
        #expect(exercise.record.updatedAt == Sample.time(77))
        let before = Date()
        exercise.touch()
        #expect(exercise.updatedAt >= before)
    }

    // MARK: Order

    @Test("Plan days and items come back sorted by their order field, whatever order they were given in")
    func planOrder() throws {
        var plan = Sample.fullPlan
        let items = (0..<5).map { index in
            PlanItemRecord(id: Sample.id(1_100 + index), exerciseID: Sample.id(1), order: index, plannedSets: 3, updatedAt: Sample.time(1))
        }
        let days = (0..<4).map { index in
            PlanDayRecord(
                id: Sample.id(1_000 + index),
                name: "Day \(index)",
                colorHex: "",
                sortOrder: index,
                items: index == 2 ? [items[3], items[0], items[4], items[2], items[1]] : [],
                updatedAt: Sample.time(2)
            )
        }
        plan.days = [days[2], days[0], days[3], days[1]]

        let store = try TestStore()
        let model = try store.records.upsert(plan)
        #expect(model.orderedDays.map(\.uuid) == days.map(\.id))
        #expect(model.orderedDays[2].orderedItems.map(\.uuid) == items.map(\.id))
        #expect(model.record.days.map(\.id) == days.map(\.id))

        let stored = try #require(try store.saved.record(Plan.self, uuid: plan.id))
        #expect(stored.days.map(\.id) == days.map(\.id))
        #expect(stored.days[2].items.map(\.id) == items.map(\.id))
        #expect(stored.days[2].items.map(\.order) == [0, 1, 2, 3, 4])
    }

    @Test("Workout exercises and sets come back sorted by order")
    func workoutOrder() throws {
        let sets = (0..<6).map { index in
            SetRecord(id: Sample.id(2_100 + index), order: index, weightKg: Double(40 + index), reps: 10, updatedAt: Sample.time(1))
        }
        let exercises = (0..<3).map { index in
            WorkoutExerciseRecord(
                id: Sample.id(2_000 + index),
                exerciseID: Sample.id(1),
                order: index,
                plannedSets: 3,
                repMin: 8,
                repMax: 12,
                restSeconds: 90,
                stepKg: 2.5,
                isFromPlan: true,
                sets: index == 1 ? [sets[5], sets[2], sets[0], sets[4], sets[1], sets[3]] : [],
                updatedAt: Sample.time(2)
            )
        }
        var workout = Sample.bareWorkout
        workout.exercises = [exercises[1], exercises[2], exercises[0]]

        let store = try TestStore()
        let model = try store.records.upsert(workout)
        #expect(model.orderedExercises.map(\.uuid) == exercises.map(\.id))
        #expect(model.orderedExercises[1].orderedSets.map(\.uuid) == sets.map(\.id))

        let stored = try #require(try store.saved.record(Workout.self, uuid: workout.id))
        #expect(stored.exercises.map(\.id) == exercises.map(\.id))
        #expect(stored.exercises[1].sets.map(\.id) == sets.map(\.id))
        #expect(stored.exercises[1].sets.map(\.weightKg) == [40, 41, 42, 43, 44, 45])
    }

    @Test("Cardio in a workout is sorted by date, nutrition items by the time they were logged")
    func dateOrder() throws {
        let cardio = (0..<3).map { index in
            CardioRecord(
                id: Sample.id(2_300 + index),
                workoutID: Sample.bareWorkout.id,
                date: Sample.time(Double(100 * index)),
                type: CardioType.bike,
                updatedAt: Sample.time(1)
            )
        }
        var workout = Sample.bareWorkout
        workout.cardio = [cardio[2], cardio[0], cardio[1]]
        let items = (0..<4).map { index in
            NutritionItemRecord(id: Sample.id(2_400 + index), name: "Item \(index)", loggedAt: Sample.time(Double(60 * index)), updatedAt: Sample.time(1))
        }
        var day = Sample.bareNutritionDay
        day.items = [items[1], items[3], items[0], items[2]]

        let store = try TestStore()
        #expect(try store.records.upsert(workout).orderedCardio.map(\.uuid) == cardio.map(\.id))
        #expect(try store.records.upsert(day).orderedItems.map(\.uuid) == items.map(\.id))
        #expect(try store.saved.record(Workout.self, uuid: workout.id)?.cardio == cardio)
        #expect(try store.saved.record(DailyNutrition.self, uuid: day.id)?.items == items)
    }

    @Test("Children with the same order value are ordered by UUID, so the order is always the same")
    func orderTies() throws {
        let sets = [3, 1, 2].map { SetRecord(id: Sample.id(2_500 + $0), order: 0, updatedAt: Sample.time(1)) }
        var entry = Sample.bareWorkoutExercise
        entry.sets = sets
        let store = try TestStore()
        let model = try WorkoutExercise.insert(entry, into: store.context)
        #expect(model.orderedSets.map(\.uuid) == [Sample.id(2_501), Sample.id(2_502), Sample.id(2_503)])
    }

    // MARK: apply

    @Test("apply updates fields and children in place, inserts new children and deletes the ones not listed")
    func applyReplacesChildren() throws {
        let store = try TestStore()
        let model = try store.records.upsert(Sample.fullWorkout)
        let keptExerciseModel = try #require(model.orderedExercises.first)

        var changed = Sample.fullWorkout
        changed.notes = "Edited"
        changed.updatedAt = Sample.time(9_000)
        // Keep the first exercise with one changed set and one new set; drop the second exercise
        // and the cardio entry.
        var kept = Sample.fullWorkoutExercise
        var editedSet = Sample.fullSet
        editedSet.reps = 11
        let newSet = SetRecord(id: Sample.id(213), order: 2, weightKg: 50, reps: 12, updatedAt: Sample.time(9_000))
        kept.sets = [editedSet, newSet]
        changed.exercises = [kept]
        changed.cardio = []

        try model.apply(changed, context: store.context)
        #expect(model.record == changed)
        #expect(model.orderedExercises.first === keptExerciseModel)

        try store.context.save()
        #expect(try store.saved.record(Workout.self, uuid: changed.id) == changed)
        let counts = try store.savedCounts()
        #expect(counts["Workout"] == 1)
        #expect(counts["WorkoutExercise"] == 1)
        #expect(counts["WorkoutSet"] == 2)
        #expect(counts["CardioEntry"] == 0)
    }

    @Test("apply writes updatedAt exactly as given, also when it is older")
    func applyKeepsUpdatedAt() throws {
        let store = try TestStore()
        let model = try store.records.upsert(Sample.fullPlan)
        var older = Sample.fullPlan
        older.updatedAt = Sample.time(-500)
        older.days[0].updatedAt = Sample.time(-600)
        older.days[0].items[0].updatedAt = Sample.time(-700)
        try model.apply(older, context: store.context)
        #expect(model.record == older)
    }

    @Test("Applying the record a model already has changes nothing")
    func applyUnchangedIsClean() throws {
        let store = try TestStore()
        try store.write(Sample.everything)
        #expect(!store.context.hasChanges)
        try store.write(Sample.everything)
        #expect(!store.context.hasChanges)
        #expect(try store.records.contents() == Sample.everything)
    }

    @Test("A child listed under another parent moves there and is not duplicated")
    func childMovesBetweenParents() throws {
        let store = try TestStore()
        try store.records.upsert(Sample.fullPlan)
        var other = Sample.barePlan
        other.days = [Sample.fullPlanDay]
        other.updatedAt = Sample.time(5_000)
        try store.records.upsert(other)

        let plans = try store.saved.planRecords()
        let source = try #require(plans.first { $0.id == Sample.fullPlan.id })
        let target = try #require(plans.first { $0.id == other.id })
        #expect(source.days.map(\.id) == [Sample.barePlanDay.id])
        #expect(target.days == [Sample.fullPlanDay])
        let counts = try store.savedCounts()
        #expect(counts["PlanDay"] == 2)
        #expect(counts["PlanItem"] == 2)
    }

    @Test("apply on a model that is in no context inserts it")
    func applyInserts() throws {
        let store = try TestStore()
        let goal = Goal()
        #expect(goal.modelContext == nil)
        try goal.apply(Sample.fullGoal, context: store.context)
        try store.context.save()
        #expect(try store.saved.goalRecords() == [Sample.fullGoal])
    }

    @Test("apply puts a cardio entry into the workout its record names, and takes it out again")
    func cardioApplyPlacesEntry() throws {
        let store = try TestStore()
        let workout = try store.records.upsert(Sample.bareWorkout)
        var record = Sample.fullCardio
        record.workoutID = Sample.bareWorkout.id
        let entry = try CardioEntry.insert(record, into: store.context)
        #expect(entry.workout === workout && !entry.isStandalone)
        #expect(entry.record == record)
        #expect(workout.record.cardio == [record])

        try entry.apply(Sample.fullCardio, context: store.context)
        #expect(entry.isStandalone)
        #expect(workout.record.cardio.isEmpty)

        var dangling = Sample.fullCardio
        dangling.workoutID = Sample.id(987_654)
        try entry.apply(dangling, context: store.context)
        #expect(entry.isStandalone && entry.record == Sample.fullCardio)
    }

    // MARK: References

    @Test("Plan items and workout exercises link to their exercise when it is in the store")
    func exerciseLinks() throws {
        let store = try TestStore()
        let exercise = try store.records.upsert(Sample.fullExercise)
        let plan = try store.records.upsert(Sample.fullPlan)
        let workout = try store.records.upsert(Sample.fullWorkout)

        let items = try #require(plan.orderedDays.first?.orderedItems)
        #expect(items[0].exercise === exercise)
        #expect(items[1].exercise == nil && items[1].exerciseID == Sample.id(2))
        #expect(workout.orderedExercises[0].exercise === exercise)
        #expect(workout.orderedExercises[1].exercise == nil)
        #expect(exercise.hasHistory)
        #expect(exercise.planItems?.count == 1 && exercise.workoutExercises?.count == 1)
    }

    @Test("An exercise inserted later is linked to the items and history that name it")
    func exerciseLinkedLater() throws {
        let store = try TestStore()
        let plan = try store.records.upsert(Sample.fullPlan)
        let workout = try store.records.upsert(Sample.fullWorkout)
        #expect(plan.orderedDays[0].orderedItems[1].exercise == nil)

        let exercise = try store.records.upsert(Sample.bareExercise)
        #expect(plan.orderedDays[0].orderedItems[1].exercise === exercise)
        #expect(workout.orderedExercises[1].exercise === exercise)
        #expect(plan.orderedDays[0].orderedItems[0].exercise == nil)
    }

    @Test("A workout links to its plan day, also when the day is inserted later")
    func planDayLinks() throws {
        let store = try TestStore()
        let workout = try store.records.upsert(Sample.fullWorkout)
        #expect(workout.planDay == nil && workout.planDayID == Sample.fullPlanDay.id)

        let plan = try store.records.upsert(Sample.fullPlan)
        #expect(workout.planDay === plan.orderedDays[0])
        #expect(plan.orderedDays[0].workouts?.count == 1)

        let other = try store.records.upsert(Sample.bareWorkout)
        #expect(other.planDay == nil && other.planDayID == nil)
    }

    @Test("Changing the exercise of an item moves the link")
    func exerciseLinkFollowsTheRecord() throws {
        let store = try TestStore()
        let first = try store.records.upsert(Sample.fullExercise)
        let second = try store.records.upsert(Sample.bareExercise)
        let item = try PlanItem.insert(Sample.fullPlanItem, into: store.context)
        #expect(item.exercise === first)

        var changed = Sample.fullPlanItem
        changed.exerciseID = second.uuid
        try item.apply(changed, context: store.context)
        #expect(item.exercise === second && item.record == changed)

        item.setExercise(first)
        #expect(item.exerciseID == first.uuid && item.exercise === first)

        let entry = try WorkoutExercise.insert(Sample.bareWorkoutExercise, into: store.context)
        #expect(entry.exercise === second)
        entry.setExercise(first)
        #expect(entry.record.exerciseID == first.uuid)

        let workout = try Workout.insert(Sample.bareWorkout, into: store.context)
        let day = try PlanDay.insert(Sample.barePlanDay, into: store.context)
        workout.setPlanDay(day)
        #expect(workout.record.planDayID == day.uuid && workout.planDay === day)
        workout.setPlanDay(nil)
        #expect(workout.record.planDayID == nil && workout.planDay == nil)
    }
}
