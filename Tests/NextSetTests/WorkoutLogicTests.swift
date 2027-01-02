import Foundation
import LiftCore
import Testing
@testable import NextSet

/// The rules of the workout screen that need no view and no store (`WorkoutLogic`): where it goes on, what − and
/// + do in kg and in lb, what typed text is accepted.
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

    @Test("Sets are numbered without the warm-ups; a set is found with its exercise and its number")
    func location() throws {
        let workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0), Self.set(12, order: 1)]),
            // Stored out of order: the order numbers decide.
            Self.entry(2, order: 1, sets: [Self.set(23, order: 2, type: .drop), Self.set(22, order: 1), Self.set(21, order: 0, type: .warmup)]),
        ])
        let found = try #require(WorkoutLogic.location(ofSet: Self.id(22), in: workout))
        #expect(found.entry.id == Self.id(2))
        #expect(found.set.id == Self.id(22))
        #expect(found.number == 1)
        #expect(WorkoutLogic.location(ofSet: Self.id(23), in: workout)?.number == 2)
        #expect(WorkoutLogic.location(ofSet: Self.id(21), in: workout)?.number == nil)
        #expect(WorkoutLogic.location(ofSet: Self.id(99), in: workout) == nil)
    }

    // MARK: Where the workout goes on

    @Test("The next exercise is the first other one with a set to do, from the top; nothing is left at the end")
    func nextOpenEntry() {
        var workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0)]),
            Self.entry(2, order: 1, sets: [Self.set(21, order: 0, doneAfter: 60)]),
            Self.entry(3, order: 2, sets: [Self.set(31, order: 0)]),
        ])
        #expect(WorkoutLogic.firstOpenEntry(in: workout)?.id == Self.id(1))
        #expect(WorkoutLogic.nextOpenEntry(after: Self.id(1), in: workout)?.id == Self.id(3))
        #expect(WorkoutLogic.nextOpenEntry(after: Self.id(3), in: workout)?.id == Self.id(1))
        #expect(!workout.isAllDone)
        // One that was left half done comes before the ones that follow.
        #expect(WorkoutLogic.nextOpenEntry(after: Self.id(2), in: workout)?.id == Self.id(1))
        workout.exercises[0].sets[0].completedAt = Self.start
        workout.exercises[2].sets[0].completedAt = Self.start
        #expect(WorkoutLogic.nextOpenEntry(after: Self.id(3), in: workout) == nil)
        #expect(WorkoutLogic.firstOpenEntry(in: workout)?.id == Self.id(3))
        #expect(workout.isAllDone)
        #expect(!Self.workout([]).isAllDone)
        #expect(WorkoutLogic.firstOpenEntry(in: Self.workout([])) == nil)
    }

    @Test("Next stays inside a superset while it has sets, then goes to the first one that is left")
    func nextInASuperset() {
        var workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0)]),
            Self.entry(2, order: 1, superset: 1, sets: [Self.set(21, order: 0, doneAfter: 60)]),
            Self.entry(3, order: 2, superset: 1, sets: [Self.set(31, order: 0)]),
        ])
        #expect(WorkoutLogic.nextOpenEntry(after: Self.id(2), in: workout)?.id == Self.id(3))
        workout.exercises[2].sets[0].completedAt = Self.start
        #expect(WorkoutLogic.nextOpenEntry(after: Self.id(2), in: workout)?.id == Self.id(1))
    }

    @Test("The workout stays while the exercise has sets, and goes on after the last one")
    func afterLogging() {
        var workout = Self.workout([
            Self.entry(1, order: 0, sets: [Self.set(11, order: 0, doneAfter: 60), Self.set(12, order: 1)]),
            Self.entry(2, order: 1, sets: [Self.set(21, order: 0)]),
        ])
        #expect(WorkoutLogic.entryAfterLogging(in: Self.id(1), decision: .start(seconds: 120), workout: workout) == nil)
        workout.exercises[0].sets[1].completedAt = Self.start
        #expect(WorkoutLogic.entryAfterLogging(in: Self.id(1), decision: .start(seconds: 120), workout: workout) == Self.id(2))
    }

    @Test("Exercises of a superset take turns, set by set")
    func superset() {
        var workout = Self.workout([
            Self.entry(1, order: 0, superset: 1, sets: [Self.set(11, order: 0, doneAfter: 60), Self.set(12, order: 1)]),
            Self.entry(2, order: 1, superset: 1, sets: [Self.set(21, order: 0), Self.set(22, order: 1)]),
            Self.entry(3, order: 2, sets: [Self.set(31, order: 0)]),
        ])
        func next(after entry: Int, set: Int) -> UUID? {
            workout.exercises[entry].sets[set].completedAt = Self.start.addingTimeInterval(100)
            let decision = RestTimerRules.decision(afterCompletingSet: workout.exercises[entry].sets[set].id, in: workout)
            return WorkoutLogic.entryAfterLogging(in: workout.exercises[entry].id, decision: decision, workout: workout)
        }
        #expect(next(after: 0, set: 0) == Self.id(2))
        #expect(next(after: 1, set: 0) == Self.id(1))
        #expect(next(after: 0, set: 1) == Self.id(2))
        #expect(next(after: 1, set: 1) == Self.id(3))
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
        #expect(WorkoutLogic.steppedWeight(40, steps: 1, stepKg: 2.5, unit: .kg) == 42.5)
        #expect(WorkoutLogic.steppedWeight(40, steps: -1, stepKg: 2.5, unit: .kg) == 37.5)
        #expect(WorkoutLogic.steppedWeight(7.5, steps: 1, stepKg: 1.25, unit: .kg) == 8.75)
        #expect(WorkoutLogic.steppedWeight(nil, steps: 1, stepKg: 2.5, unit: .kg) == 2.5)
        #expect(WorkoutLogic.steppedWeight(nil, steps: -1, stepKg: 2.5, unit: .kg) == nil)
        #expect(WorkoutLogic.steppedWeight(1, steps: -1, stepKg: 2.5, unit: .kg) == 0)
        #expect(WorkoutLogic.steppedWeight(0, steps: -1, stepKg: 2.5, unit: .kg) == 0)
        #expect(WorkoutLogic.steppedWeight(9999, steps: 1, stepKg: 2.5, unit: .kg) == 9999)
    }

    @Test("In lb the number on screen moves by exactly one pound step and the weight is stored in kg")
    func steppedWeightInPounds() throws {
        // 100 lb on screen.
        let hundred = Units.kilograms(fromDisplayValue: 100, in: .lb)
        let up = try #require(WorkoutLogic.steppedWeight(hundred, steps: 1, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: up, in: .lb) == 105)
        #expect(abs(up - 47.627) < 0.001)
        let down = try #require(WorkoutLogic.steppedWeight(hundred, steps: -1, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: down, in: .lb) == 95)

        // 42.5 kg is shown as 93.5 lb; one step up shows 98.5 lb.
        let next = try #require(WorkoutLogic.steppedWeight(42.5, steps: 1, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: 42.5, in: .lb) == 93.5)
        #expect(Units.displayValue(kilograms: next, in: .lb) == 98.5)

        // A blank weight becomes one step.
        let first = try #require(WorkoutLogic.steppedWeight(nil, steps: 1, stepKg: 2.5, unit: .lb))
        #expect(Units.displayValue(kilograms: first, in: .lb) == 5)
    }

    @Test("− and + move the reps by one; a blank value starts at the bottom of the rep range")
    func steppedReps() {
        #expect(WorkoutLogic.steppedReps(10, steps: 1, repMin: 8) == 11)
        #expect(WorkoutLogic.steppedReps(10, steps: -1, repMin: 8) == 9)
        #expect(WorkoutLogic.steppedReps(0, steps: -1, repMin: 8) == 0)
        #expect(WorkoutLogic.steppedReps(nil, steps: 1, repMin: 8) == 8)
        #expect(WorkoutLogic.steppedReps(nil, steps: 1, repMin: 0) == 1)
        #expect(WorkoutLogic.steppedReps(nil, steps: -1, repMin: 8) == nil)
        #expect(WorkoutLogic.steppedReps(999, steps: 1, repMin: 8) == 999)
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

    }

    @Test("A weight field shows the stored weight in the display unit and reads typed text in that unit")
    func weightFields() throws {
        #expect(WorkoutLogic.weightFieldText(nil, unit: .kg) == "")
        #expect(WorkoutLogic.weightFieldText(42.5, unit: .kg) == "42.5")
        #expect(WorkoutLogic.weightFieldText(40, unit: .kg) == "40")
        #expect(WorkoutLogic.weightFieldText(42.5, unit: .lb) == "93.5")
    }

    @Test("The first digit replaces the number, quick keys are all kept, and the field is written again only for what is no number")
    func typedOverTheOldNumber() {
        let start = WorkoutLogic.untouchedField
        #expect(WorkoutLogic.sanitizedDecimal(start + "5") == "5")
        #expect(WorkoutLogic.sanitizedDecimal(start + "52,5") == "52.5")
        #expect(WorkoutLogic.sanitizedDecimal(start + ".") == "0.")
        #expect(WorkoutLogic.sanitizedDecimal("") == "")
        for text in [start + "11", start + "52,5", start + ".", ""] {
            #expect(!WorkoutLogic.holdsMore(text, than: WorkoutLogic.sanitizedDecimal(text)))
        }
        #expect(WorkoutLogic.holdsMore(start + "12345", than: "1234"))
        #expect(WorkoutLogic.holdsMore(start + "4a", than: "4"))
    }

    @Test("A half answer marks two neighbours, no answer none")
    func answers() {
        #expect(AnswerChoice.range(of: nil) == nil)
        #expect(AnswerChoice.range(of: 0) == 0...0)
        #expect(AnswerChoice.range(of: 1.5) == 1...2)
        #expect(AnswerChoice.range(of: 4) == 4...4)
    }

    // MARK: The places on the screen (contract 3, 12)

    private static let phones: [(Double, Double, Double, Double)] = [
        (375, 667, 20, 0), (375, 812, 44, 34), (390, 844, 47, 34), (393, 852, 59, 34), (402, 874, 59, 34), (440, 956, 59, 34),
    ]

    @Test("Nothing covers anything on any phone, with normal and with large text", arguments: phones, [false, true])
    func places(phone: (width: Double, height: Double, top: Double, bottom: Double), isLargeText: Bool) {
        let places = WorkoutPlaces(block: PrintGeometry(width: phone.width, height: phone.height, top: phone.top, bottom: phone.bottom, isLargeText: isLargeText))
        let block = places.block
        for (hasStatus, hasWeight) in [(false, false), (false, true), (true, false), (true, true)] {
            let figure = places.figure(hasStatus: hasStatus, hasWeight: hasWeight)
            #expect(figure.minY >= block.nameTop + 32)
            #expect(figure.maxY <= (hasWeight ? block.weightTop - 17 : block.edge - 55))
            #expect(figure.height > 150)
        }
        #expect(places.nextZone(hasWeight: true) + 44 <= block.weightTop + 0.5)
        #expect(places.nextFigure.height >= (phone.height < 700 ? 60 : 90))
        // The rest window ends above the edge of the screen.
        #expect(block.windowChoiceTop + 44 <= phone.height - phone.bottom)
        #expect(places.summaryTop + places.summarySize * 1.13 + 120 < places.height - places.finishHeight - places.endQuestionHeight)
    }

    /// By the contract a name shrinks to 19 points and then ends with "…". Only the two longest may come to that.
    @MainActor
    @Test("A name has all the room beside Undo", arguments: [375.0, 402.0])
    func namesBesideUndo(width: Double) {
        let undo = WorkoutPageTop.undoWidth(WorkoutText.undo(language: .english), scale: 1)
        let room = WorkoutPageTop.nameRoom(in: width - 48, undo: undo)
        #expect(room + WorkoutPageTop.chevron + WorkoutPageTop.gap + undo == width - 48)
        #expect(WorkoutPageTop.nameRoom(in: width - 48, undo: nil) == width - 48 - WorkoutPageTop.chevron)
        let cut = SeedData.exerciseLibrary().map(\.name).filter { Double(WordFit.width($0, size: 19, weight: .medium)) > room }
        #expect(Set(cut).isSubset(of: ["Calf Raises on the leg press", "Incline Chest Press Machine"]), "\(cut)")
    }

    @Test("The numbers at the end never read as one number, and each has its place for a finger", arguments: 1...12)
    func summaryRow(count: Int) {
        for (width, size) in [(327.0, 44.0), (354, 36), (354, 22)] {
            let widths = (0..<count).map { [1.18, 0.59, 1.77][$0 % 3] }
            let row = SummaryRow(widths, size: size, room: width)
            #expect(row.cells.count == count && row.size <= size)
            // Where the digits stand, with the first one at the margin.
            var x = -row.lead, end = -Double.infinity
            for (cell, number) in zip(row.cells, widths) {
                let start = x + (cell - number * row.size) / 2
                #expect(start - end >= 0.4 * row.size, "\(count) numbers at \(width)")
                end = start + number * row.size
                x += cell
            }
            #expect(end <= width + 0.01, "\(count) numbers at \(width)")
            if count <= 5 { #expect(row.cells.allSatisfy { $0 >= 44 }) }
        }
    }

    private static func marks(_ reps: [Int?]) -> [WorkoutPicture.Mark] { reps.map { .init(id: UUID(), isWarmup: false, reps: $0) } }

    @Test("The marks begin where reading begins and end at the margin, in both directions")
    func marksLayout() throws {
        let marks = Self.marks([11, 9, nil])
        let english = MarksLayout(marks, width: 402, y: 480, isRightToLeft: false, plain: nil) { $0 > 9 ? 1.1 : 0.58 }
        #expect(abs(english.maxX - 378) < 0.01)
        #expect(english.places.map(\.x) == english.places.map(\.x).sorted())
        #expect(english.places.map(\.reps) == [11, 9, nil])
        let hebrew = MarksLayout(marks, width: 402, y: 480, isRightToLeft: true, plain: nil) { $0 > 9 ? 1.1 : 0.58 }
        #expect(abs(hebrew.minX - 24) < 0.01)
        #expect(hebrew.places.map(\.x) == hebrew.places.map(\.x).sorted(by: >))
        // The printed set is a mark, and the number lands where it will stand.
        let resting = MarksLayout(marks, width: 402, y: 480, isRightToLeft: false, plain: marks[0].id) { _ in 1 }
        #expect(resting.places[0].reps == nil && resting.places[0].isDone && resting.places[0].width == 17)
        #expect(english.place(of: marks[0].id)?.size == MarksLayout.digits)
        #expect(english.place(of: UUID()) == nil)
    }

    @Test("More than four sets stand in two rows")
    func marksInTwoRows() {
        let layout = MarksLayout(Self.marks([10, 10, 10, nil, nil]), width: 375, y: 355, isRightToLeft: false, plain: nil) { _ in 1.1 }
        #expect(Set(layout.places.map(\.y)).count == 2)
        #expect(layout.places.count(where: { $0.y < 355 }) == 2)
        #expect(layout.maxX - layout.minX < 140)
    }
}
