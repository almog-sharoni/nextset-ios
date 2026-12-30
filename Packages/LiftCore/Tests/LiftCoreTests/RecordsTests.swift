import Foundation
import Testing
@testable import LiftCore

// MARK: - Round trips

@Suite("Records: Codable round trip")
struct RecordsRoundTripTests {
    @Test func fixedInstantMatchesItsISOText() throws {
        let formatter = ISO8601DateFormatter()
        #expect(formatter.string(from: Fixed.now) == Fixed.nowISO)
    }

    @Test func fullyPopulatedWorkoutRoundTrips() throws {
        let workout = Fixtures.fullWorkout()
        // The fixture really is fully populated: nothing optional is nil, nothing is at its default.
        #expect(workout.planDayID != nil && workout.endedAt != nil && workout.averageHeartRate != nil)
        #expect(workout.exercises.count == Fixtures.allReasons.count)
        #expect(workout.cardio.count == 2)
        #expect(workout.exercises.allSatisfy { $0.suggestion != nil && $0.sets.count == 4 })

        #expect(try TestJSON.roundTrip(workout) == workout)
        #expect(try TestJSON.roundTripDefaultCoders(workout) == workout)
    }

    @Test func fullyPopulatedPlanRoundTrips() throws {
        let plan = Fixtures.fullPlan()
        #expect(plan.days.count == 4)
        #expect(plan.days.allSatisfy { $0.items.count == 2 && $0.weekday != nil })
        #expect(plan.blockStartDate != nil && plan.blockLengthWeeks != nil && plan.deloadEveryWeeks != nil)

        #expect(try TestJSON.roundTrip(plan) == plan)
        #expect(try TestJSON.roundTripDefaultCoders(plan) == plan)
    }

    @Test func everyOtherFullyPopulatedRecordRoundTrips() throws {
        let exercise = Fixtures.fullExercise()
        #expect(try TestJSON.roundTrip(exercise) == exercise)
        #expect(try TestJSON.roundTripDefaultCoders(exercise) == exercise)

        let day = Fixtures.fullPlanDay(2)
        #expect(try TestJSON.roundTrip(day) == day)

        let item = Fixtures.fullPlanItem(1)
        #expect(try TestJSON.roundTrip(item) == item)

        let workoutExercise = Fixtures.fullWorkoutExercise(0, reason: .lowRIR(lowestRIR: 1))
        #expect(try TestJSON.roundTrip(workoutExercise) == workoutExercise)

        let set = Fixtures.fullSet(1)
        #expect(try TestJSON.roundTrip(set) == set)

        let cardio = Fixtures.fullCardio(1, workoutID: nil)
        #expect(try TestJSON.roundTrip(cardio) == cardio)

        let measurement = Fixtures.fullBodyMeasurement()
        #expect(try TestJSON.roundTrip(measurement) == measurement)

        let nutrition = Fixtures.fullDailyNutrition()
        #expect(try TestJSON.roundTrip(nutrition) == nutrition)

        let nutritionItem = Fixtures.fullNutritionItem(0)
        #expect(try TestJSON.roundTrip(nutritionItem) == nutritionItem)

        let food = Fixtures.fullSavedFood()
        #expect(try TestJSON.roundTrip(food) == food)

        let goal = Fixtures.fullGoal()
        #expect(try TestJSON.roundTrip(goal) == goal)
        #expect(try TestJSON.roundTripDefaultCoders(goal) == goal)
    }

    @Test func recordsWithOnlyDefaultsRoundTrip() throws {
        let set = SetRecord(order: 0, updatedAt: Fixed.now)
        #expect(try TestJSON.roundTrip(set) == set)

        let workout = WorkoutRecord(name: "", colorHex: "", startedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(try TestJSON.roundTrip(workout) == workout)

        let plan = PlanRecord(name: "Empty", isActive: false, updatedAt: Fixed.now)
        #expect(try TestJSON.roundTrip(plan) == plan)

        let goal = GoalRecord(updatedAt: Fixed.now)
        #expect(try TestJSON.roundTrip(goal) == goal)
    }

    @Test func encodingIsStable() throws {
        // Sorted keys: encoding the same value twice, and after a round trip, gives the same bytes.
        let workout = Fixtures.fullWorkout()
        let first = try TestJSON.string(workout)
        #expect(try TestJSON.string(workout) == first)
        #expect(try TestJSON.string(TestJSON.roundTrip(workout)) == first)
    }
}

// MARK: - JSON shape

/// The JSON keys are the backup format. These tests pin them: exactly the field names of
/// ARCHITECTURE 3.1 plus `id` and `updatedAt`.
@Suite("Records: JSON keys")
struct RecordsJSONKeysTests {
    @Test func exerciseKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullExercise()) == [
            "equipment", "formNotes", "id", "isArchived", "isCustom", "isFloorExercise", "loadType",
            "machineSetting", "movementID", "muscleGroup", "name", "neverSuggest", "repMax", "repMin", "restSeconds",
            "stepKg", "updatedAt", "videoURL",
        ])
    }

    @Test func planKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullPlan()) == [
            "blockLengthWeeks", "blockStartDate", "days", "deloadEveryWeeks", "id", "isActive", "name",
            "sortOrder", "updatedAt",
        ])
    }

    @Test func planDayKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullPlanDay(0)) == [
            "colorHex", "id", "items", "name", "sortOrder", "updatedAt", "weekday",
        ])
    }

    @Test func planItemKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullPlanItem(0)) == [
            "exerciseID", "id", "order", "plannedSets", "repMaxOverride", "repMinOverride",
            "restSecondsOverride", "stepKgOverride", "supersetGroup", "updatedAt",
        ])
    }

    @Test func workoutKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullWorkout()) == [
            "averageHeartRate", "cardio", "colorHex", "endedAt", "exercises", "id", "isDeload", "name",
            "notFeelingWell", "notes", "planDayID", "startedAt", "status", "updatedAt",
        ])
    }

    @Test func workoutExerciseKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullWorkoutExercise(0, reason: .noHistory)) == [
            "exerciseID", "id", "isFromPlan", "machine", "notes", "order", "plannedSets", "repMax",
            "repMin", "restSeconds", "sets", "stepKg", "suggestion", "suggestionAccepted",
            "supersetGroup", "updatedAt",
        ])
    }

    @Test func setKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullSet(0)) == [
            "completedAt", "id", "order", "reps", "rir", "type", "updatedAt", "weightKg",
        ])
    }

    @Test func cardioKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullCardio(0)) == [
            "date", "id", "inclinePercent", "minutes", "notes", "speedKmh", "type", "updatedAt",
            "workoutID",
        ])
    }

    @Test func bodyMeasurementKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullBodyMeasurement()) == [
            "date", "id", "isApproximate", "kind", "note", "updatedAt", "value",
        ])
    }

    @Test func dailyNutritionKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullDailyNutrition()) == [
            "dayKey", "id", "items", "steps", "updatedAt",
        ])
    }

    @Test func nutritionItemKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullNutritionItem(0)) == [
            "calories", "id", "loggedAt", "name", "proteinGrams", "updatedAt",
        ])
    }

    @Test func savedFoodKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullSavedFood()) == [
            "calories", "id", "name", "proteinGrams", "updatedAt",
        ])
    }

    @Test func goalKeys() throws {
        #expect(try TestJSON.keys(Fixtures.fullGoal()) == [
            "dailyCalories", "dailyProteinGrams", "dailySteps", "id", "startDate", "startWeightKg",
            "targetDate", "targetMaxKg", "targetMinKg", "updatedAt", "weeklyCardioMinutes",
        ])
    }

    @Test func nilOptionalsAreLeftOutOfTheJSON() throws {
        // A blank set: weight, reps, RIR and completion time are absent, never 0 or null.
        let set = SetRecord(id: Fixed.uuid(1), order: 2, updatedAt: Fixed.now)
        #expect(try TestJSON.string(set)
            == #"{"id":"00000000-0000-0000-0000-000000000001","order":2,"type":"working","updatedAt":"2026-05-28T20:26:40Z"}"#)

        #expect(try TestJSON.keys(GoalRecord(updatedAt: Fixed.now)) == ["id", "updatedAt"])
        #expect(try TestJSON.keys(
            WorkoutRecord(name: "A", colorHex: "#fff", startedAt: Fixed.now, updatedAt: Fixed.now)
        ) == [
            "cardio", "colorHex", "exercises", "id", "isDeload", "name", "notFeelingWell", "notes",
            "startedAt", "status", "updatedAt",
        ])
    }

    @Test func enumsAndDatesHaveTheExpectedJSONForm() throws {
        let object = try TestJSON.object(Fixtures.fullExercise())
        #expect(object["muscleGroup"] as? String == "quads")
        #expect(object["equipment"] as? String == "machine")
        #expect(object["loadType"] as? String == "platesOnly")
        #expect(object["id"] as? String == "00000000-0000-0000-0000-000000000500")
        #expect(object["updatedAt"] as? String == "2026-05-28T20:26:45Z")

        let workout = try TestJSON.object(Fixtures.fullWorkout())
        #expect(workout["status"] as? String == "done")
        let cardio = try #require(workout["cardio"] as? [[String: Any]])
        #expect(cardio.map { $0["type"] as? String } == ["treadmill", "Stair sprints"])
    }
}

// MARK: - Lenient decoding

@Suite("Records: lenient decoding")
struct RecordsLenientDecodingTests {
    private let id = "00000000-0000-0000-0000-000000000042"
    private let otherID = "00000000-0000-0000-0000-000000000043"

    // MARK: Required keys: exactly these, per type

    @Test func exerciseRequiredKeys() {
        expectExactlyRequired(ExerciseRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "name": "Hack Squat",
            "repMin": 10, "repMax": 12, "stepKg": 2.5, "restSeconds": 120,
        ])
    }

    @Test func planRequiredKeys() {
        expectExactlyRequired(PlanRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "name": "My plan",
        ])
    }

    @Test func planDayRequiredKeys() {
        expectExactlyRequired(PlanDayRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "name": "Upper A",
        ])
    }

    @Test func planItemRequiredKeys() {
        expectExactlyRequired(PlanItemRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "exerciseID": otherID, "plannedSets": 3,
        ])
    }

    @Test func workoutRequiredKeys() {
        expectExactlyRequired(WorkoutRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "startedAt": Fixed.nowISO,
        ])
    }

    @Test func workoutExerciseRequiredKeys() {
        expectExactlyRequired(WorkoutExerciseRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "exerciseID": otherID, "plannedSets": 3,
            "repMin": 10, "repMax": 12, "restSeconds": 150, "stepKg": 2.5,
        ])
    }

    @Test func setRequiredKeys() {
        expectExactlyRequired(SetRecord.self, minimal: ["id": id, "updatedAt": Fixed.nowISO])
    }

    @Test func cardioRequiredKeys() {
        expectExactlyRequired(CardioRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "date": Fixed.nowISO,
        ])
    }

    @Test func bodyMeasurementRequiredKeys() {
        expectExactlyRequired(BodyMeasurementRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "date": Fixed.nowISO, "value": 91.2,
        ])
    }

    @Test func dailyNutritionRequiredKeys() {
        expectExactlyRequired(DailyNutritionRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "dayKey": "2026-05-28",
        ])
    }

    @Test func nutritionItemRequiredKeys() {
        expectExactlyRequired(NutritionItemRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "loggedAt": Fixed.nowISO,
        ])
    }

    @Test func savedFoodRequiredKeys() {
        expectExactlyRequired(SavedFoodRecord.self, minimal: [
            "id": id, "updatedAt": Fixed.nowISO, "name": "Yoghurt",
        ])
    }

    @Test func goalRequiredKeys() {
        expectExactlyRequired(GoalRecord.self, minimal: ["id": id, "updatedAt": Fixed.nowISO])
    }

    // MARK: Missing optional keys take the documented defaults

    @Test func exerciseMissingKeysTakeDefaults() throws {
        let json = """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "name": "Hack Squat",
         "repMin": 10, "repMax": 12, "stepKg": 2.5, "restSeconds": 120}
        """
        let decoded = try TestJSON.decode(ExerciseRecord.self, from: json)
        #expect(decoded == ExerciseRecord(
            id: Fixed.uuid(42), name: "Hack Squat", muscleGroup: .other, equipment: .other,
            loadType: .total, repMin: 10, repMax: 12, stepKg: 2.5, restSeconds: 120,
            isFloorExercise: false, isArchived: false, isCustom: false, neverSuggest: false,
            machineSetting: nil, formNotes: nil, videoURL: nil, movementID: nil, updatedAt: Fixed.now
        ))
    }

    @Test func planMissingKeysTakeDefaults() throws {
        let json = #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "name": "My plan"}"#
        let decoded = try TestJSON.decode(PlanRecord.self, from: json)
        #expect(decoded == PlanRecord(
            id: Fixed.uuid(42), name: "My plan", isActive: false, sortOrder: 0, days: [],
            blockStartDate: nil, blockLengthWeeks: nil, deloadEveryWeeks: nil, updatedAt: Fixed.now
        ))
    }

    @Test func planDayMissingKeysTakeDefaults() throws {
        let json = #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "name": "Upper A"}"#
        let decoded = try TestJSON.decode(PlanDayRecord.self, from: json)
        #expect(decoded == PlanDayRecord(
            id: Fixed.uuid(42), name: "Upper A", weekday: nil, colorHex: "", sortOrder: 0, items: [],
            updatedAt: Fixed.now
        ))
    }

    @Test func planItemMissingKeysTakeDefaults() throws {
        let json = """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "exerciseID": "\(otherID)", "plannedSets": 3}
        """
        let decoded = try TestJSON.decode(PlanItemRecord.self, from: json)
        #expect(decoded == PlanItemRecord(
            id: Fixed.uuid(42), exerciseID: Fixed.uuid(43), order: 0, plannedSets: 3,
            repMinOverride: nil, repMaxOverride: nil, restSecondsOverride: nil, stepKgOverride: nil,
            supersetGroup: nil, updatedAt: Fixed.now
        ))
    }

    @Test func workoutMissingKeysTakeDefaults() throws {
        let json = #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "startedAt": "\#(Fixed.nowISO)"}"#
        let decoded = try TestJSON.decode(WorkoutRecord.self, from: json)
        #expect(decoded == WorkoutRecord(
            id: Fixed.uuid(42), planDayID: nil, name: "", colorHex: "", startedAt: Fixed.now,
            endedAt: nil, status: .open, notes: "", notFeelingWell: false, isDeload: false,
            averageHeartRate: nil, exercises: [], cardio: [], updatedAt: Fixed.now
        ))
    }

    @Test func workoutExerciseMissingKeysTakeDefaults() throws {
        let json = """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "exerciseID": "\(otherID)", "plannedSets": 3,
         "repMin": 10, "repMax": 12, "restSeconds": 150, "stepKg": 2.5}
        """
        let decoded = try TestJSON.decode(WorkoutExerciseRecord.self, from: json)
        #expect(decoded == WorkoutExerciseRecord(
            id: Fixed.uuid(42), exerciseID: Fixed.uuid(43), order: 0, notes: "", machine: nil,
            plannedSets: 3, repMin: 10, repMax: 12, restSeconds: 150, stepKg: 2.5, supersetGroup: nil,
            isFromPlan: true, suggestion: nil, suggestionAccepted: nil, sets: [], updatedAt: Fixed.now
        ))
    }

    @Test func setMissingKeysStayBlank() throws {
        let json = #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)"}"#
        let decoded = try TestJSON.decode(SetRecord.self, from: json)
        #expect(decoded == SetRecord(
            id: Fixed.uuid(42), order: 0, type: .working, weightKg: nil, reps: nil, rir: nil,
            completedAt: nil, updatedAt: Fixed.now
        ))
        // Blank values stay blank: they are never turned into 0.
        #expect(decoded.weightKg == nil && decoded.reps == nil && decoded.rir == nil)
        #expect(!decoded.isDone)
    }

    @Test func cardioMissingKeysTakeDefaults() throws {
        let json = #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "date": "\#(Fixed.nowISO)"}"#
        let decoded = try TestJSON.decode(CardioRecord.self, from: json)
        #expect(decoded == CardioRecord(
            id: Fixed.uuid(42), workoutID: nil, date: Fixed.now, type: "other", minutes: nil,
            speedKmh: nil, inclinePercent: nil, notes: "", updatedAt: Fixed.now
        ))
        #expect(decoded.knownType == .other)
    }

    @Test func bodyMeasurementMissingKeysTakeDefaults() throws {
        let json = """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "date": "\(Fixed.nowISO)", "value": 91.2}
        """
        let decoded = try TestJSON.decode(BodyMeasurementRecord.self, from: json)
        #expect(decoded == BodyMeasurementRecord(
            id: Fixed.uuid(42), date: Fixed.now, kind: .weight, value: 91.2, isApproximate: false,
            note: "", updatedAt: Fixed.now
        ))
    }

    @Test func nutritionMissingKeysTakeDefaults() throws {
        let day = try TestJSON.decode(
            DailyNutritionRecord.self,
            from: #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "dayKey": "2026-05-28"}"#
        )
        #expect(day == DailyNutritionRecord(
            id: Fixed.uuid(42), dayKey: "2026-05-28", steps: nil, items: [], updatedAt: Fixed.now
        ))

        let item = try TestJSON.decode(
            NutritionItemRecord.self,
            from: #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "loggedAt": "\#(Fixed.nowISO)"}"#
        )
        #expect(item == NutritionItemRecord(
            id: Fixed.uuid(42), name: "", proteinGrams: nil, calories: nil, loggedAt: Fixed.now,
            updatedAt: Fixed.now
        ))

        let food = try TestJSON.decode(
            SavedFoodRecord.self,
            from: #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "name": "Yoghurt"}"#
        )
        #expect(food == SavedFoodRecord(
            id: Fixed.uuid(42), name: "Yoghurt", proteinGrams: nil, calories: nil, updatedAt: Fixed.now
        ))
    }

    @Test func goalMissingKeysStayNil() throws {
        let decoded = try TestJSON.decode(
            GoalRecord.self,
            from: #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)"}"#
        )
        #expect(decoded == GoalRecord(id: Fixed.uuid(42), updatedAt: Fixed.now))
        #expect(decoded.startWeightKg == nil && decoded.targetMinKg == nil && decoded.targetMaxKg == nil)
        #expect(decoded.dailySteps == nil && decoded.weeklyCardioMinutes == nil)
    }

    // MARK: Explicit nulls, unknown keys, unknown enum values

    @Test func explicitNullsDecodeLikeMissingKeys() throws {
        let json = """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "startedAt": "\(Fixed.nowISO)",
         "planDayID": null, "name": null, "colorHex": null, "endedAt": null, "status": null,
         "notes": null, "notFeelingWell": null, "isDeload": null, "averageHeartRate": null,
         "exercises": null, "cardio": null}
        """
        let decoded = try TestJSON.decode(WorkoutRecord.self, from: json)
        #expect(decoded == WorkoutRecord(
            id: Fixed.uuid(42), name: "", colorHex: "", startedAt: Fixed.now, updatedAt: Fixed.now
        ))

        let set = try TestJSON.decode(SetRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "order": null, "type": null,
         "weightKg": null, "reps": null, "rir": null, "completedAt": null}
        """)
        #expect(set == SetRecord(id: Fixed.uuid(42), order: 0, updatedAt: Fixed.now))
    }

    @Test func nullForARequiredKeyThrows() {
        #expect(throws: DecodingError.self) {
            _ = try TestJSON.decode(
                SetRecord.self,
                from: #"{"id": null, "updatedAt": "\#(Fixed.nowISO)"}"#
            )
        }
        #expect(throws: DecodingError.self) {
            _ = try TestJSON.decode(
                BodyMeasurementRecord.self,
                from: """
                {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "date": "\(Fixed.nowISO)", "value": null}
                """
            )
        }
    }

    @Test func unknownKeysAreIgnored() throws {
        let json = """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "order": 1, "type": "working",
         "weightKg": 42.5, "reps": 11, "rir": 2.5, "completedAt": "\(Fixed.nowISO)",
         "tempo": "3-1-1", "rpe": 8, "futureObject": {"a": [1, 2, 3]}}
        """
        let decoded = try TestJSON.decode(SetRecord.self, from: json)
        #expect(decoded == SetRecord(
            id: Fixed.uuid(42), order: 1, type: .working, weightKg: 42.5, reps: 11, rir: 2.5,
            completedAt: Fixed.now, updatedAt: Fixed.now
        ))
    }

    @Test func unknownEnumRawValuesFallBackInsideRecords() throws {
        let exercise = try TestJSON.decode(ExerciseRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "name": "Sled Push",
         "muscleGroup": "fullBody", "equipment": "sled", "loadType": "perSide",
         "repMin": 10, "repMax": 12, "stepKg": 5, "restSeconds": 120}
        """)
        #expect(exercise.muscleGroup == .other)
        #expect(exercise.equipment == .other)
        #expect(exercise.loadType == .total)
        #expect(exercise.name == "Sled Push")

        let set = try TestJSON.decode(SetRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "type": "myoRep", "weightKg": 20, "reps": 8}
        """)
        #expect(set.type == .working)
        #expect(set.weightKg == 20 && set.reps == 8)

        let workout = try TestJSON.decode(WorkoutRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "startedAt": "\(Fixed.nowISO)",
         "status": "paused"}
        """)
        #expect(workout.status == .open)

        let measurement = try TestJSON.decode(BodyMeasurementRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "date": "\(Fixed.nowISO)", "value": 18,
         "kind": "bodyFat"}
        """)
        // Not a weight: 18 % body fat must never reach the weight trend.
        #expect(measurement.kind == .other)
        let withoutKind = try TestJSON.decode(BodyMeasurementRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "date": "\(Fixed.nowISO)", "value": 81}
        """)
        #expect(withoutKind.kind == .weight)

        let finished = try TestJSON.decode(WorkoutRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "startedAt": "\(Fixed.nowISO)",
         "endedAt": "\(Fixed.nowISO)", "status": "archived"}
        """)
        // A workout with an end time is not left open because its status is not understood.
        #expect(finished.status == .done)
        let finishedWithoutStatus = try TestJSON.decode(WorkoutRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "startedAt": "\(Fixed.nowISO)", "endedAt": "\(Fixed.nowISO)"}
        """)
        #expect(finishedWithoutStatus.status == .done)
        let openWithEnd = try TestJSON.decode(WorkoutRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "startedAt": "\(Fixed.nowISO)",
         "endedAt": "\(Fixed.nowISO)", "status": "open"}
        """)
        // A status that is understood is kept as written.
        #expect(openWithEnd.status == .open)
    }

    @Test func enumValuesOfTheWrongJSONTypeFallBackInsideRecords() throws {
        let set = try TestJSON.decode(SetRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "type": 3}
        """)
        #expect(set.type == .working)
    }

    @Test func customCardioTypeIsKeptAsEntered() throws {
        let cardio = try TestJSON.decode(CardioRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "date": "\(Fixed.nowISO)",
         "type": "ריצה קלה", "minutes": 20}
        """)
        #expect(cardio.type == "ריצה קלה")
        #expect(cardio.knownType == nil)
        #expect(cardio.minutes == 20)
        #expect(cardio.speedKmh == nil && cardio.inclinePercent == nil)
    }

    @Test func aRunIsAKnownTypeAndSurvivesABackup() throws {
        let cardio = try TestJSON.decode(CardioRecord.self, from: """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "date": "\(Fixed.nowISO)", "type": "run", "minutes": 25}
        """)
        #expect(cardio.knownType == .run)
        #expect(cardio.speedKmh == nil && cardio.inclinePercent == nil)
        var export = BackupDocument(exportedAt: Fixed.now, appVersion: "1.0")
        export.contents.cardio = [cardio]
        let data = try BackupCoder.encode(export)
        #expect(try BackupCoder.decode(data).contents.cardio.first?.type == "run")
    }

    @Test func aValueOfTheWrongTypeStillThrows() {
        // Leniency covers missing keys and unknown enum values, not corrupt numbers: silently
        // dropping a logged value would be worse than refusing the file.
        #expect(throws: DecodingError.self) {
            _ = try TestJSON.decode(
                SetRecord.self,
                from: #"{"id": "\#(id)", "updatedAt": "\#(Fixed.nowISO)", "reps": "twelve"}"#
            )
        }
        #expect(throws: DecodingError.self) {
            _ = try TestJSON.decode(
                SetRecord.self,
                from: #"{"id": "not-a-uuid", "updatedAt": "\#(Fixed.nowISO)"}"#
            )
        }
    }

    // MARK: Suggestion inside a workout exercise

    private func workoutExerciseJSON(suggestion: String) -> String {
        """
        {"id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "exerciseID": "\(otherID)", "plannedSets": 3,
         "repMin": 10, "repMax": 12, "restSeconds": 150, "stepKg": 2.5, "suggestionAccepted": true,
         "sets": [{"id": "\(otherID)", "updatedAt": "\(Fixed.nowISO)", "weightKg": 40, "reps": 12}],
         "suggestion": \(suggestion)}
        """
    }

    @Test func suggestionFromANewerVersionIsKeptWithFallbacks() throws {
        let decoded = try TestJSON.decode(
            WorkoutExerciseRecord.self,
            from: workoutExerciseJSON(suggestion: """
            {"kind": "decrease", "weightKg": 37.5, "reason": {"code": "newRule", "x": 1}}
            """)
        )
        #expect(decoded.suggestion == Suggestion(kind: .hold, weightKg: 37.5, reason: .unspecified))
        #expect(decoded.suggestionAccepted == true)
        #expect(decoded.sets.count == 1)
    }

    @Test(arguments: [#""increase""#, "42", "[1, 2]", #"{"weightKg": "heavy"}"#, "null"])
    func malformedSuggestionBecomesNilWithoutLosingTheSets(suggestion: String) throws {
        let decoded = try TestJSON.decode(
            WorkoutExerciseRecord.self,
            from: workoutExerciseJSON(suggestion: suggestion)
        )
        #expect(decoded.suggestion == nil)
        #expect(decoded.suggestionAccepted == true)
        #expect(decoded.sets.count == 1)
        #expect(decoded.sets.first?.weightKg == 40)
        #expect(decoded.sets.first?.reps == 12)
    }

    // MARK: A backup from an "older version"

    @Test func workoutWrittenByAnOlderVersionRestores() throws {
        // Only fields that a first version could have written; later additions (deload, heart
        // rate, supersets, suggestion) are absent at every level.
        let json = """
        {
          "id": "\(id)", "updatedAt": "\(Fixed.nowISO)", "startedAt": "\(Fixed.nowISO)",
          "name": "Upper A", "colorHex": "#C8202F", "status": "done", "notes": "",
          "exercises": [
            {
              "id": "00000000-0000-0000-0000-000000000050", "updatedAt": "\(Fixed.nowISO)",
              "exerciseID": "\(otherID)", "order": 0, "plannedSets": 2,
              "repMin": 10, "repMax": 12, "restSeconds": 150, "stepKg": 2.5,
              "sets": [
                {"id": "00000000-0000-0000-0000-000000000051", "updatedAt": "\(Fixed.nowISO)",
                 "order": 0, "type": "working", "weightKg": 40, "reps": 12, "rir": 2.5,
                 "completedAt": "\(Fixed.nowISO)"},
                {"id": "00000000-0000-0000-0000-000000000052", "updatedAt": "\(Fixed.nowISO)",
                 "order": 1, "type": "working", "weightKg": 40, "reps": 11,
                 "completedAt": "\(Fixed.nowISO)"}
              ]
            }
          ],
          "cardio": [
            {"id": "00000000-0000-0000-0000-000000000053", "updatedAt": "\(Fixed.nowISO)",
             "date": "\(Fixed.nowISO)", "type": "walk", "minutes": 30}
          ]
        }
        """
        let workout = try TestJSON.decode(WorkoutRecord.self, from: json)
        #expect(workout.status == .done)
        #expect(workout.isDeload == false && workout.notFeelingWell == false)
        #expect(workout.averageHeartRate == nil && workout.endedAt == nil && workout.planDayID == nil)

        let exercise = try #require(workout.exercises.first)
        #expect(exercise.suggestion == nil && exercise.suggestionAccepted == nil)
        #expect(exercise.supersetGroup == nil && exercise.machine == nil && exercise.notes == "")
        #expect(exercise.isFromPlan)
        #expect(exercise.sets.map(\.reps) == [12, 11])
        // The RIR that was not recorded stays blank.
        #expect(exercise.sets.map(\.rir) == [2.5, nil])

        let cardio = try #require(workout.cardio.first)
        #expect(cardio.knownType == .walk && cardio.minutes == 30 && cardio.workoutID == nil)

        // Once decoded it round-trips unchanged.
        #expect(try TestJSON.roundTrip(workout) == workout)
    }
}

// MARK: - Initializers and helpers

@Suite("Records: initializers and helpers")
struct RecordsHelpersTests {
    @Test func initializersGenerateFreshIDs() {
        let first = SetRecord(order: 0, updatedAt: Fixed.now)
        let second = SetRecord(order: 0, updatedAt: Fixed.now)
        #expect(first.id != second.id)
        #expect(first != second)
    }

    @Test func initializerDefaults() {
        let exercise = ExerciseRecord(
            name: "Cable Curl", muscleGroup: .biceps, equipment: .cable, loadType: .total,
            repMin: 12, repMax: 15, stepKg: 2.5, restSeconds: 90, updatedAt: Fixed.now
        )
        #expect(!exercise.isFloorExercise && !exercise.isArchived && !exercise.isCustom)
        #expect(!exercise.neverSuggest)
        #expect(exercise.machineSetting == nil && exercise.formNotes == nil && exercise.videoURL == nil && exercise.movementID == nil)

        let plan = PlanRecord(name: "P", isActive: true, updatedAt: Fixed.now)
        #expect(plan.sortOrder == 0 && plan.days.isEmpty)
        #expect(plan.blockStartDate == nil && plan.blockLengthWeeks == nil && plan.deloadEveryWeeks == nil)

        let day = PlanDayRecord(name: "D", colorHex: "#0B7A3E", sortOrder: 3, updatedAt: Fixed.now)
        #expect(day.weekday == nil && day.items.isEmpty)

        let item = PlanItemRecord(exerciseID: Fixed.uuid(1), order: 0, plannedSets: 3, updatedAt: Fixed.now)
        #expect(item.repMinOverride == nil && item.repMaxOverride == nil)
        #expect(item.restSecondsOverride == nil && item.stepKgOverride == nil && item.supersetGroup == nil)

        let workout = WorkoutRecord(name: "W", colorHex: "#F4B400", startedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(workout.planDayID == nil && workout.endedAt == nil && workout.status == .open)
        #expect(workout.notes == "" && !workout.notFeelingWell && !workout.isDeload)
        #expect(workout.averageHeartRate == nil && workout.exercises.isEmpty && workout.cardio.isEmpty)

        let workoutExercise = WorkoutExerciseRecord(
            exerciseID: Fixed.uuid(1), order: 0, plannedSets: 3, repMin: 10, repMax: 12,
            restSeconds: 150, stepKg: 2.5, isFromPlan: true, updatedAt: Fixed.now
        )
        #expect(workoutExercise.notes == "" && workoutExercise.machine == nil)
        #expect(workoutExercise.supersetGroup == nil && workoutExercise.suggestion == nil)
        #expect(workoutExercise.suggestionAccepted == nil && workoutExercise.sets.isEmpty)

        let set = SetRecord(order: 0, updatedAt: Fixed.now)
        #expect(set.type == .working)
        #expect(set.weightKg == nil && set.reps == nil && set.rir == nil && set.completedAt == nil)

        let cardio = CardioRecord(date: Fixed.now, type: "Hike", updatedAt: Fixed.now)
        #expect(cardio.workoutID == nil && cardio.minutes == nil && cardio.speedKmh == nil)
        #expect(cardio.inclinePercent == nil && cardio.notes == "")

        let measurement = BodyMeasurementRecord(date: Fixed.now, kind: .weight, value: 90, updatedAt: Fixed.now)
        #expect(!measurement.isApproximate && measurement.note == "")

        let nutrition = DailyNutritionRecord(dayKey: "2026-05-28", updatedAt: Fixed.now)
        #expect(nutrition.steps == nil && nutrition.items.isEmpty)

        let nutritionItem = NutritionItemRecord(name: "Egg", loggedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(nutritionItem.proteinGrams == nil && nutritionItem.calories == nil)

        let food = SavedFoodRecord(name: "Egg", updatedAt: Fixed.now)
        #expect(food.proteinGrams == nil && food.calories == nil)

        let goal = GoalRecord(updatedAt: Fixed.now)
        #expect(goal.startWeightKg == nil && goal.startDate == nil && goal.targetMinKg == nil)
        #expect(goal.targetMaxKg == nil && goal.targetDate == nil && goal.dailyProteinGrams == nil)
        #expect(goal.dailyCalories == nil && goal.dailySteps == nil && goal.weeklyCardioMinutes == nil)
    }

    @Test func setIsDoneFollowsCompletedAt() {
        var set = SetRecord(order: 0, weightKg: 40, reps: 12, updatedAt: Fixed.now)
        #expect(!set.isDone)
        set.completedAt = Fixed.now
        #expect(set.isDone)
        set.completedAt = nil
        #expect(!set.isDone)
    }

    @Test func workoutStatusHelpers() {
        var workout = WorkoutRecord(name: "W", colorHex: "", startedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(workout.isOpen && !workout.isDone)
        workout.status = .done
        #expect(!workout.isOpen && workout.isDone)
    }

    @Test func workoutDuration() {
        var workout = WorkoutRecord(name: "W", colorHex: "", startedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(workout.duration == nil)
        workout.endedAt = Fixed.time(3930)
        #expect(workout.duration == 3930)
        workout.endedAt = Fixed.now
        #expect(workout.duration == 0)
        // An end before the start (clock changed) never gives a negative duration.
        workout.endedAt = Fixed.time(-60)
        #expect(workout.duration == 0)
    }

    @Test func workoutElapsed() {
        var workout = WorkoutRecord(name: "W", colorHex: "", startedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(workout.elapsed(at: Fixed.time(125)) == 125)
        #expect(workout.elapsed(at: Fixed.now) == 0)
        #expect(workout.elapsed(at: Fixed.time(-10)) == 0)
        // Once ended, the end time wins over `now`.
        workout.endedAt = Fixed.time(600)
        #expect(workout.elapsed(at: Fixed.time(9999)) == 600)
    }

    /// Sets given out of order: orders 2, 0, 1, 3, 4 with types and done marks mixed.
    private func mixedExercise(order: Int = 0) -> WorkoutExerciseRecord {
        func set(_ id: Int, order: Int, type: SetType, done: Bool) -> SetRecord {
            SetRecord(
                id: Fixed.uuid(id), order: order, type: type, weightKg: 40, reps: 10,
                completedAt: done ? Fixed.now : nil, updatedAt: Fixed.now
            )
        }
        return WorkoutExerciseRecord(
            id: Fixed.uuid(1000 + order), exerciseID: Fixed.uuid(1), order: order, plannedSets: 3,
            repMin: 10, repMax: 12, restSeconds: 150, stepKg: 2.5, isFromPlan: true,
            sets: [
                set(12, order: 2, type: .working, done: true),
                set(10, order: 0, type: .warmup, done: true),
                set(11, order: 1, type: .working, done: true),
                set(13, order: 3, type: .working, done: false),
                set(14, order: 4, type: .drop, done: true),
                set(15, order: 5, type: .failure, done: false),
            ],
            updatedAt: Fixed.now
        )
    }

    @Test func workoutExerciseSetHelpers() {
        let exercise = mixedExercise()
        #expect(exercise.orderedSets.map(\.id) == [10, 11, 12, 13, 14, 15].map(Fixed.uuid))
        #expect(exercise.doneSets.map(\.id) == [10, 11, 12, 14].map(Fixed.uuid))
        #expect(exercise.notDoneSets.map(\.id) == [13, 15].map(Fixed.uuid))
        #expect(exercise.workingSets.map(\.id) == [11, 12, 13].map(Fixed.uuid))
        #expect(exercise.doneWorkingSets.map(\.id) == [11, 12].map(Fixed.uuid))
        // The stored array is left untouched.
        #expect(exercise.sets.map(\.order) == [2, 0, 1, 3, 4, 5])
    }

    @Test func workoutExerciseSetHelpersOnAnEmptyExercise() {
        var exercise = mixedExercise()
        exercise.sets = []
        #expect(exercise.orderedSets.isEmpty && exercise.doneSets.isEmpty && exercise.notDoneSets.isEmpty)
        #expect(exercise.workingSets.isEmpty && exercise.doneWorkingSets.isEmpty)
    }

    @Test func workoutSetCountsAndExerciseOrder() {
        let workout = WorkoutRecord(
            name: "W", colorHex: "", startedAt: Fixed.now,
            exercises: [mixedExercise(order: 2), mixedExercise(order: 0), mixedExercise(order: 1)],
            updatedAt: Fixed.now
        )
        #expect(workout.orderedExercises.map(\.order) == [0, 1, 2])
        #expect(workout.exercises.map(\.order) == [2, 0, 1])
        #expect(workout.doneSetCount == 12)
        #expect(workout.notDoneSetCount == 6)

        let empty = WorkoutRecord(name: "W", colorHex: "", startedAt: Fixed.now, updatedAt: Fixed.now)
        #expect(empty.orderedExercises.isEmpty && empty.doneSetCount == 0 && empty.notDoneSetCount == 0)
    }

    @Test func orderingIsStableForEqualOrders() {
        // Equal sort keys keep their array order, so records without an order stay as stored.
        let sets = (0..<40).map { SetRecord(id: Fixed.uuid($0), order: $0 % 2, updatedAt: Fixed.now) }
        let exercise = WorkoutExerciseRecord(
            exerciseID: Fixed.uuid(1), order: 0, plannedSets: 3, repMin: 10, repMax: 12,
            restSeconds: 150, stepKg: 2.5, isFromPlan: true, sets: sets, updatedAt: Fixed.now
        )
        let evens = stride(from: 0, to: 40, by: 2).map(Fixed.uuid)
        let odds = stride(from: 1, to: 40, by: 2).map(Fixed.uuid)
        #expect(exercise.orderedSets.map(\.id) == evens + odds)
    }

    @Test func planOrderingHelpers() {
        func item(_ id: Int, order: Int) -> PlanItemRecord {
            PlanItemRecord(id: Fixed.uuid(id), exerciseID: Fixed.uuid(1), order: order, plannedSets: 3, updatedAt: Fixed.now)
        }
        func day(_ id: Int, sortOrder: Int, items: [PlanItemRecord] = []) -> PlanDayRecord {
            PlanDayRecord(id: Fixed.uuid(id), name: "D\(id)", colorHex: "", sortOrder: sortOrder, items: items, updatedAt: Fixed.now)
        }
        let plan = PlanRecord(
            name: "P", isActive: true,
            days: [
                day(3, sortOrder: 2),
                day(1, sortOrder: 0, items: [item(22, order: 1), item(21, order: 0), item(23, order: 1)]),
                day(2, sortOrder: 1),
                day(4, sortOrder: 2),
            ],
            updatedAt: Fixed.now
        )
        #expect(plan.orderedDays.map(\.id) == [1, 2, 3, 4].map(Fixed.uuid))
        #expect(plan.days.map(\.id) == [3, 1, 2, 4].map(Fixed.uuid))
        #expect(plan.orderedDays[0].orderedItems.map(\.id) == [21, 22, 23].map(Fixed.uuid))
        #expect(PlanRecord(name: "P", isActive: false, updatedAt: Fixed.now).orderedDays.isEmpty)
    }

    @Test func planItemEffectiveValues() {
        let exercise = ExerciseRecord(
            id: Fixed.uuid(1), name: "Leg Press", muscleGroup: .quads, equipment: .machine,
            loadType: .total, repMin: 12, repMax: 15, stepKg: 5, restSeconds: 180, updatedAt: Fixed.now
        )
        let plain = PlanItemRecord(exerciseID: exercise.id, order: 0, plannedSets: 3, updatedAt: Fixed.now)
        #expect(plain.repMin(for: exercise) == 12)
        #expect(plain.repMax(for: exercise) == 15)
        #expect(plain.restSeconds(for: exercise) == 180)
        #expect(plain.stepKg(for: exercise) == 5)

        let overridden = PlanItemRecord(
            exerciseID: exercise.id, order: 0, plannedSets: 3, repMinOverride: 8, repMaxOverride: 10,
            restSecondsOverride: 240, stepKgOverride: 2.5, updatedAt: Fixed.now
        )
        #expect(overridden.repMin(for: exercise) == 8)
        #expect(overridden.repMax(for: exercise) == 10)
        #expect(overridden.restSeconds(for: exercise) == 240)
        #expect(overridden.stepKg(for: exercise) == 2.5)

        // Overrides are independent of one another.
        let partial = PlanItemRecord(
            exerciseID: exercise.id, order: 0, plannedSets: 3, repMaxOverride: 20, updatedAt: Fixed.now
        )
        #expect(partial.repMin(for: exercise) == 12)
        #expect(partial.repMax(for: exercise) == 20)
        #expect(partial.restSeconds(for: exercise) == 180)
        #expect(partial.stepKg(for: exercise) == 5)
    }

    @Test func cardioTypeInitializerAndKnownType() {
        for type in CardioType.allCases {
            let cardio = CardioRecord(date: Fixed.now, type: type, updatedAt: Fixed.now)
            #expect(cardio.type == type.rawValue)
            #expect(cardio.knownType == type)
        }
        let full = CardioRecord(
            id: Fixed.uuid(7), workoutID: Fixed.uuid(8), date: Fixed.now, type: .bike, minutes: 20,
            speedKmh: 25, inclinePercent: 1, notes: "easy", updatedAt: Fixed.time(1)
        )
        #expect(full == CardioRecord(
            id: Fixed.uuid(7), workoutID: Fixed.uuid(8), date: Fixed.now, type: "bike", minutes: 20,
            speedKmh: 25, inclinePercent: 1, notes: "easy", updatedAt: Fixed.time(1)
        ))
        #expect(CardioRecord(date: Fixed.now, type: "Hike", updatedAt: Fixed.now).knownType == nil)
        // Raw values are case-sensitive: a custom name that only looks like one stays custom.
        #expect(CardioRecord(date: Fixed.now, type: "Walk", updatedAt: Fixed.now).knownType == nil)
    }

    // MARK: Protocol conformances

    /// Keeps, for each id, the record with the newest `updatedAt`: generic code over `LiftRecord`.
    private func newest<R: LiftRecord>(_ records: [R]) -> [UUID: R] {
        var result: [UUID: R] = [:]
        for record in records where record.updatedAt >= (result[record.id]?.updatedAt ?? .distantPast) {
            result[record.id] = record
        }
        return result
    }

    @Test func recordsAreUsableThroughLiftRecord() {
        let old = SetRecord(id: Fixed.uuid(1), order: 0, reps: 10, updatedAt: Fixed.now)
        var new = old
        new.reps = 12
        new.updatedAt = Fixed.time(60)
        let other = SetRecord(id: Fixed.uuid(2), order: 1, updatedAt: Fixed.now)
        let merged = newest([new, old, other])
        #expect(merged.count == 2)
        #expect(merged[Fixed.uuid(1)]?.reps == 12)

        func identity<R: LiftRecord>(_ record: R) -> UUID { record.id }
        #expect(identity(Fixtures.fullExercise()) == Fixed.uuid(500))
        #expect(identity(Fixtures.fullPlan()) == Fixed.uuid(3))
        #expect(identity(Fixtures.fullPlanDay(0)) == Fixed.uuid(600))
        #expect(identity(Fixtures.fullPlanItem(0)) == Fixed.uuid(700))
        #expect(identity(Fixtures.fullWorkout()) == Fixed.uuid(1))
        #expect(identity(Fixtures.fullWorkoutExercise(0, reason: .noHistory)) == Fixed.uuid(200))
        #expect(identity(Fixtures.fullSet(0)) == Fixed.uuid(100))
        #expect(identity(Fixtures.fullCardio(0)) == Fixed.uuid(300))
        #expect(identity(Fixtures.fullBodyMeasurement()) == Fixed.uuid(800))
        #expect(identity(Fixtures.fullDailyNutrition()) == Fixed.uuid(820))
        #expect(identity(Fixtures.fullNutritionItem(0)) == Fixed.uuid(810))
        #expect(identity(Fixtures.fullSavedFood()) == Fixed.uuid(830))
        #expect(identity(Fixtures.fullGoal()) == Fixed.uuid(840))
    }

    @Test func equalityAndHashingCoverNestedValues() {
        let workout = Fixtures.fullWorkout()
        var changed = workout
        #expect(workout == changed)
        #expect(workout.hashValue == changed.hashValue)

        changed.exercises[3].sets[1].reps = 99
        #expect(workout != changed)
        #expect(Set([workout, changed, workout]).count == 2)

        var touched = workout
        touched.updatedAt = Fixed.time(1)
        #expect(workout != touched)

        var blankRIR = workout
        blankRIR.exercises[0].sets[0].rir = nil
        #expect(workout != blankRIR)
    }

    @Test func recordsAreSendable() {
        requireSendable(ExerciseRecord.self)
        requireSendable(PlanRecord.self)
        requireSendable(PlanDayRecord.self)
        requireSendable(PlanItemRecord.self)
        requireSendable(WorkoutRecord.self)
        requireSendable(WorkoutExerciseRecord.self)
        requireSendable(SetRecord.self)
        requireSendable(CardioRecord.self)
        requireSendable(BodyMeasurementRecord.self)
        requireSendable(DailyNutritionRecord.self)
        requireSendable(NutritionItemRecord.self)
        requireSendable(SavedFoodRecord.self)
        requireSendable(GoalRecord.self)
    }
}
