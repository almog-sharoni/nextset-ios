import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The rules of the workout screen that need no view and no store (`WorkoutLogic`): which set comes
/// next, what − and + do in kg and in lb, what typed text is accepted.
@Suite("Workout logic")
struct WorkoutLogicTests {
    // MARK: Fixtures

    private static let start = Date(timeIntervalSince1970: 1_800_000_000)

    private static func id(_ number: Int) -> UUID {
        let digits = String(number)
        return UUID(uuidString: "00000000-0000-4000-8000-" + String(repeating: "0", count: 12 - digits.count) + digits)!
    }

    /// A set with the id `number`. `doneAfter` is the number of seconds after the start of the workout
    /// at which it was marked done; `nil` for a set that is not done.
    private static func set(
        _ number: Int,
        order: Int,
        type: SetType = .working,
        weight: Double? = 40,
        reps: Int? = 10,
        rir: Double? = nil,
        doneAfter: Double? = nil
    ) -> SetRecord {
        SetRecord(
            id: id(number),
            order: order,
            type: type,
            weightKg: weight,
            reps: reps,
            rir: rir,
            completedAt: doneAfter.map { start.addingTimeInterval($0) },
            updatedAt: start
        )
    }

    /// An exercise entry with the id `number`.
    private static func entry(
        _ number: Int,
        order: Int,
        superset: Int? = nil,
        rest: Int = 120,
        sets: [SetRecord]
    ) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: id(number),
            exerciseID: id(number + 500),
            order: order,
            plannedSets: sets.count,
            repMin: 8,
            repMax: 12,
            restSeconds: rest,
            stepKg: 2.5,
            supersetGroup: superset,
            isFromPlan: true,
            sets: sets,
            updatedAt: start
        )
    }

    private static func workout(_ entries: [WorkoutExerciseRecord]) -> WorkoutRecord {
        WorkoutRecord(
            id: id(9000),
            name: "Upper A",
            colorHex: "#C8202F",
            startedAt: start,
            exercises: entries,
            updatedAt: start
        )
    }

    // MARK: Sets

    @Test("Working sets are numbered among themselves; warm-up, drop and failure sets have no number")
    func workingNumbers() {
        let entry = Self.entry(1, order: 0, sets: [
            Self.set(11, order: 0, type: .warmup),
            Self.set(12, order: 1),
            Self.set(13, order: 2),
            Self.set(14, order: 3, type: .drop),
            Self.set(15, order: 4, type: .failure),
        ])
        #expect(WorkoutLogic.workingNumbers(of: entry) == [Self.id(12): 1, Self.id(13): 2])
    }

    @Test("A set is found with its exercise, its position and its number; an unknown set is not found")
    func location() throws {
        let workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0), Self.set(12, order: 1)]),
            // Stored out of order: the order numbers decide.
            Self.entry(2, order: 1, sets: [Self.set(22, order: 1), Self.set(21, order: 0, type: .warmup)]),
        ])
        let found = try #require(WorkoutLogic.location(ofSet: Self.id(22), in: workout))
        #expect(found.entry.id == Self.id(2))
        #expect(found.entryIndex == 1)
        #expect(found.setIndex == 1)
        #expect(found.set.id == Self.id(22))
        #expect(found.number == 1)
        #expect(WorkoutLogic.location(ofSet: Self.id(21), in: workout)?.number == nil)
        #expect(WorkoutLogic.location(ofSet: Self.id(99), in: workout) == nil)
    }

    @Test("One tap logs a set only when weight and reps are both filled in")
    func oneTap() {
        #expect(WorkoutLogic.canLogWithOneTap(Self.set(1, order: 0)))
        #expect(WorkoutLogic.canLogWithOneTap(Self.set(1, order: 0, weight: 0, reps: 0)))
        #expect(!WorkoutLogic.canLogWithOneTap(Self.set(1, order: 0, weight: nil)))
        #expect(!WorkoutLogic.canLogWithOneTap(Self.set(1, order: 0, reps: nil)))
        #expect(!WorkoutLogic.canLogWithOneTap(Self.set(1, order: 0, weight: nil, reps: nil)))
    }

    @Test("Progress counts done sets and all sets of an exercise")
    func progress() {
        let entry = Self.entry(1, order: 0, sets: [
            Self.set(11, order: 0, doneAfter: 60),
            Self.set(12, order: 1),
            Self.set(13, order: 2, doneAfter: 200),
        ])
        let progress = WorkoutLogic.progress(of: entry)
        #expect(progress.done == 2)
        #expect(progress.total == 3)
        #expect(WorkoutLogic.progress(of: Self.entry(2, order: 1, sets: [])).total == 0)
    }

    // MARK: Next set

    @Test("Without a done set the next set is the first set of the workout that is not done")
    func nextSetAtTheStart() {
        let workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0), Self.set(12, order: 1)]),
            Self.entry(2, order: 1, sets: [Self.set(21, order: 0)]),
        ])
        let next = WorkoutLogic.nextUndoneSet(in: workout)
        #expect(next?.set.id == Self.id(11))
        #expect(next?.entryIndex == 0)
        #expect(next?.number == 1)
        #expect(WorkoutLogic.nextUndoneSet(in: Self.workout([])) == nil)
    }

    @Test("The next set follows the set that was completed last: same exercise, then the next one, then from the top")
    func nextSetFollowsTheLastDoneSet() {
        // The lifter started with the second exercise.
        var workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0), Self.set(12, order: 1)]),
            Self.entry(2, order: 1, sets: [Self.set(21, order: 0, doneAfter: 60), Self.set(22, order: 1)]),
            Self.entry(3, order: 2, sets: [Self.set(31, order: 0)]),
        ])
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(22))

        // The second exercise is finished: on to the third.
        workout.exercises[1].sets[1].completedAt = Self.start.addingTimeInterval(200)
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(31))

        // The third is finished too: back to the top, where sets are still open.
        workout.exercises[2].sets[0].completedAt = Self.start.addingTimeInterval(400)
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(11))

        // Everything is done: there is no next set.
        workout.exercises[0].sets[0].completedAt = Self.start.addingTimeInterval(500)
        workout.exercises[0].sets[1].completedAt = Self.start.addingTimeInterval(600)
        #expect(WorkoutLogic.nextUndoneSet(in: workout) == nil)
    }

    @Test("Of two sets completed at the same instant the later one in the workout counts as the last")
    func nextSetWithEqualTimes() {
        // A frozen clock (UI tests) gives every set the same completion time.
        let workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0, doneAfter: 0), Self.set(12, order: 1, doneAfter: 0)]),
            Self.entry(2, order: 1, sets: [Self.set(21, order: 0, doneAfter: 0), Self.set(22, order: 1)]),
            Self.entry(3, order: 2, sets: [Self.set(31, order: 0)]),
        ])
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(22))
    }

    @Test("In a superset the next set alternates between the members, round by round")
    func nextSetInASuperset() {
        var workout = Self.workout([
            Self.entry(1, order: 0, superset: 1, sets: [Self.set(11, order: 0), Self.set(12, order: 1)]),
            Self.entry(2, order: 1, superset: 1, sets: [Self.set(21, order: 0), Self.set(22, order: 1)]),
            Self.entry(3, order: 2, sets: [Self.set(31, order: 0)]),
        ])
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(11))

        // A1 done: straight on to B1, no rest in between.
        workout.exercises[0].sets[0].completedAt = Self.start.addingTimeInterval(60)
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(21))

        // B1 done: the round is over, the next round starts with A2.
        workout.exercises[1].sets[0].completedAt = Self.start.addingTimeInterval(120)
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(12))

        // A2 done: B2.
        workout.exercises[0].sets[1].completedAt = Self.start.addingTimeInterval(300)
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(22))

        // B2 done: the superset is finished, on to the next exercise.
        workout.exercises[1].sets[1].completedAt = Self.start.addingTimeInterval(360)
        #expect(WorkoutLogic.nextUndoneSet(in: workout)?.set.id == Self.id(31))
    }

    // MARK: Suggestion

    @Test("A suggested weight can be applied only while an open working set holds another weight")
    func openWorkingSets() {
        let entry = Self.entry(1, order: 0, sets: [
            Self.set(11, order: 0, type: .warmup, weight: 20),
            Self.set(12, order: 1, weight: 40, doneAfter: 60),
            Self.set(13, order: 2, weight: 42.5),
        ])
        #expect(!WorkoutLogic.hasOpenWorkingSet(in: entry, notAt: 42.5))
        #expect(WorkoutLogic.hasOpenWorkingSet(in: entry, notAt: 45))

        // A blank weight is another weight.
        let blank = Self.entry(2, order: 1, sets: [Self.set(21, order: 0, weight: nil)])
        #expect(WorkoutLogic.hasOpenWorkingSet(in: blank, notAt: 42.5))

        // Done sets and warm-ups are never changed.
        let done = Self.entry(3, order: 2, sets: [
            Self.set(31, order: 0, type: .warmup, weight: 20),
            Self.set(32, order: 1, weight: 40, doneAfter: 60),
        ])
        #expect(!WorkoutLogic.hasOpenWorkingSet(in: done, notAt: 45))
    }

    // MARK: Steps

    @Test("The step of − and + is the exercise's own step in kg and a pound plate pair in lb")
    func displayStep() {
        #expect(WorkoutLogic.displayStep(stepKg: 2.5, unit: .kg) == 2.5)
        #expect(WorkoutLogic.displayStep(stepKg: 1.25, unit: .kg) == 1.25)
        #expect(WorkoutLogic.displayStep(stepKg: 2.5, unit: .lb) == 5)
        #expect(WorkoutLogic.displayStep(stepKg: 1.25, unit: .lb) == 2.5)
        #expect(WorkoutLogic.displayStep(stepKg: 5, unit: .lb) == 10)
        #expect(WorkoutLogic.displayStep(stepKg: 1, unit: .lb) == 2)
        // Never less than half a pound.
        #expect(WorkoutLogic.displayStep(stepKg: 0.1, unit: .lb) == 0.5)
        // An exercise without a step uses 2.5 kg.
        #expect(WorkoutLogic.displayStep(stepKg: 0, unit: .kg) == 2.5)
        #expect(WorkoutLogic.displayStep(stepKg: -1, unit: .lb) == 5)
        #expect(WorkoutLogic.displayStep(stepKg: .nan, unit: .kg) == 2.5)
    }

    @Test("− and + move the weight by one step in kg; a blank weight stays blank with − and never goes below zero")
    func steppedWeightInKilograms() {
        #expect(WorkoutLogic.steppedWeight(40, up: true, stepKg: 2.5, unit: .kg) == 42.5)
        #expect(WorkoutLogic.steppedWeight(40, up: false, stepKg: 2.5, unit: .kg) == 37.5)
        #expect(WorkoutLogic.steppedWeight(7.5, up: true, stepKg: 1.25, unit: .kg) == 8.75)
        #expect(WorkoutLogic.steppedWeight(nil, up: true, stepKg: 2.5, unit: .kg) == 2.5)
        #expect(WorkoutLogic.steppedWeight(nil, up: false, stepKg: 2.5, unit: .kg) == nil)
        #expect(WorkoutLogic.steppedWeight(1, up: false, stepKg: 2.5, unit: .kg) == 0)
        #expect(WorkoutLogic.steppedWeight(0, up: false, stepKg: 2.5, unit: .kg) == 0)
        #expect(WorkoutLogic.steppedWeight(9999, up: true, stepKg: 2.5, unit: .kg) == 9999)
    }

    @Test("In lb the number on screen moves by exactly one pound step and the weight is stored in kg")
    func steppedWeightInPounds() throws {
        // 100 lb on screen.
        let hundred = Units.kilograms(fromDisplayValue: 100, in: .lb)
        let up = try #require(WorkoutLogic.steppedWeight(hundred, up: true, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: up, in: .lb) == 105)
        #expect(abs(up - 47.627) < 0.001)
        let down = try #require(WorkoutLogic.steppedWeight(hundred, up: false, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: down, in: .lb) == 95)

        // 42.5 kg is shown as 93.5 lb; one step up shows 98.5 lb.
        let next = try #require(WorkoutLogic.steppedWeight(42.5, up: true, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: 42.5, in: .lb) == 93.5)
        #expect(Units.displayValue(kilograms: next, in: .lb) == 98.5)

        // A blank weight becomes one step.
        let first = try #require(WorkoutLogic.steppedWeight(nil, up: true, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: first, in: .lb) == 5)
    }

    @Test("− and + move the reps by one; a blank value starts at the bottom of the rep range")
    func steppedReps() {
        #expect(WorkoutLogic.steppedReps(10, up: true, repMin: 8) == 11)
        #expect(WorkoutLogic.steppedReps(10, up: false, repMin: 8) == 9)
        #expect(WorkoutLogic.steppedReps(0, up: false, repMin: 8) == 0)
        #expect(WorkoutLogic.steppedReps(nil, up: true, repMin: 8) == 8)
        #expect(WorkoutLogic.steppedReps(nil, up: true, repMin: 0) == 1)
        #expect(WorkoutLogic.steppedReps(nil, up: false, repMin: 8) == nil)
        #expect(WorkoutLogic.steppedReps(999, up: true, repMin: 8) == 999)
    }

    // MARK: Typed values

    @Test("Typed numbers keep Western digits and one decimal point; everything else is dropped")
    func sanitizedText() {
        #expect(WorkoutLogic.sanitizedDecimal("42.5") == "42.5")
        #expect(WorkoutLogic.sanitizedDecimal("42,5") == "42.5")
        #expect(WorkoutLogic.sanitizedDecimal("4a2..5kg") == "42.5")
        #expect(WorkoutLogic.sanitizedDecimal(".5") == "0.5")
        #expect(WorkoutLogic.sanitizedDecimal("42.") == "42.")
        #expect(WorkoutLogic.sanitizedDecimal("12345.678") == "1234.67")
        #expect(WorkoutLogic.sanitizedDecimal("-40") == "40")
        #expect(WorkoutLogic.sanitizedDecimal("") == "")
        // Arabic-Indic digits and the Arabic decimal separator, as some keyboards type them.
        #expect(WorkoutLogic.sanitizedDecimal("\u{0664}\u{0662}\u{066B}\u{0665}") == "42.5")
        #expect(WorkoutLogic.sanitizedDecimal("12.34", maxIntegerDigits: 4, maxFractionDigits: 1) == "12.3")

        #expect(WorkoutLogic.sanitizedInteger("12") == "12")
        #expect(WorkoutLogic.sanitizedInteger("1a2 3 4") == "123")
        #expect(WorkoutLogic.sanitizedInteger("1.5") == "15")
        #expect(WorkoutLogic.sanitizedInteger("") == "")
    }

    @Test("A weight field shows the stored weight in the display unit and reads typed text in that unit")
    func weightFields() throws {
        #expect(WorkoutLogic.weightFieldText(nil, unit: .kg) == "")
        #expect(WorkoutLogic.weightFieldText(42.5, unit: .kg) == "42.5")
        #expect(WorkoutLogic.weightFieldText(40, unit: .kg) == "40")
        #expect(WorkoutLogic.weightFieldText(42.5, unit: .lb) == "93.5")
        #expect(WorkoutLogic.repsFieldText(nil) == "")
        #expect(WorkoutLogic.repsFieldText(12) == "12")

        #expect(WorkoutLogic.weightKg(fromFieldText: "", unit: .kg) == nil)
        #expect(WorkoutLogic.weightKg(fromFieldText: "42,5", unit: .kg) == 42.5)
        let pounds = try #require(WorkoutLogic.weightKg(fromFieldText: "100", unit: .lb))
        #expect(abs(pounds - 45.359237) < 0.000_001)
    }

    @Test("A weight is never written back from its own display text")
    func fieldShowsStoredWeight() {
        #expect(WorkoutLogic.fieldText("42.5", shows: 42.5, unit: .kg))
        #expect(WorkoutLogic.fieldText("42.50", shows: 42.5, unit: .kg))
        #expect(!WorkoutLogic.fieldText("42", shows: 42.5, unit: .kg))
        // 42.5 kg is shown as 93.5 lb; 93.5 lb typed back would be 42.41 kg.
        #expect(WorkoutLogic.fieldText("93.5", shows: 42.5, unit: .lb))
        #expect(!WorkoutLogic.fieldText("95", shows: 42.5, unit: .lb))
        #expect(WorkoutLogic.fieldText("", shows: nil, unit: .kg))
        #expect(!WorkoutLogic.fieldText("", shows: 40, unit: .kg))
        #expect(!WorkoutLogic.fieldText("40", shows: nil, unit: .kg))
    }

    // MARK: RIR and search

    @Test("The quick RIR row offers whole values and half steps, all of them values LiftCore allows")
    func rirValues() {
        #expect(WorkoutLogic.wholeRIRValues == [0, 1, 2, 3, 4])
        #expect(WorkoutLogic.halfRIRValues == [0.5, 1.5, 2.5, 3.5])
        #expect((WorkoutLogic.wholeRIRValues + WorkoutLogic.halfRIRValues).sorted() == RIR.allowedValues)
        #expect(WorkoutLogic.rirToken(nil) == "none")
        #expect(WorkoutLogic.rirToken(0) == "0")
        #expect(WorkoutLogic.rirToken(2.5) == "2.5")
        #expect(WorkoutLogic.rirToken(4) == "4")
    }

    @Test("The swap search matches every typed word anywhere in the name, ignoring case and accents")
    func search() {
        #expect(WorkoutLogic.matches(name: "Wide-Grip Lat Pulldown", search: ""))
        #expect(WorkoutLogic.matches(name: "Wide-Grip Lat Pulldown", search: "   "))
        #expect(WorkoutLogic.matches(name: "Wide-Grip Lat Pulldown", search: "lat"))
        #expect(WorkoutLogic.matches(name: "Wide-Grip Lat Pulldown", search: "pull wide"))
        #expect(!WorkoutLogic.matches(name: "Wide-Grip Lat Pulldown", search: "lat row"))
        #expect(WorkoutLogic.matches(name: "Développé couché", search: "developpe"))
        #expect(WorkoutLogic.matches(name: "לחיצת חזה", search: "חזה"))
    }
}
