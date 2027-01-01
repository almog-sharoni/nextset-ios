import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

private extension PrintPhase {
    /// The set that is printed, in the rest and at the end.
    var saved: PrintedSet? {
        switch self {
        case .lifting: nil
        case .resting(let set, _), .full(let set): set
        }
    }

    var span: RestSpan? { if case .resting(_, let rest) = self { rest } else { nil } }
}

/// The tables of the contract about what stands on the screen: what Undo takes back (4.4), what happens when a rest ends
/// (4.8) and which phase belongs to which workout (10). Everything on a real store.
@MainActor
@Suite("Workout: print, end of the rest, Undo")
struct WorkoutPhaseTests {
    private typealias World = WorkoutModelTests.World

    private func open(topped: Bool = false, weight: Double = 40, reps: Int = 10) throws -> (world: World, model: WorkoutModel) {
        let world = try World(topped: topped)
        try world.fill(weight: weight, reps: reps)
        return (world, world.model())
    }

    /// Logs the first set of the first exercise; its rest lasts 150 seconds.
    private func resting() throws -> (world: World, model: WorkoutModel, setID: UUID) {
        let (world, model) = try open()
        model.log(reps: 10)
        return (world, model, try world.set(0, 0).id)
    }

    // MARK: Which phase (10)

    @Test("A set is open and no rest runs: lifting")
    func lifting() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        #expect(model.printPhase == .lifting())
    }

    @Test("A set was saved: its number is printed and the clock runs from that moment; only right after saving it is new")
    func restAfterASet() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        let start = world.time.date
        #expect(model.printPhase.saved?.id == id && model.printPhase.saved?.isNew == true)
        #expect(model.printPhase.saved?.weight == .normal)
        #expect(model.printPhase.span == RestSpan(start: start, end: start.addingTimeInterval(150)))
        world.pass(20)
        // Closed and opened: the same rest and the same question, without a print.
        let again = world.model()
        #expect(again.printPhase.saved?.id == id && again.printPhase.saved?.isNew == false)
        #expect(again.printPhase.span == RestSpan(start: start, end: start.addingTimeInterval(150)))
        #expect(again.question?.set.id == id && again.printPhase.saved?.caption == nil)
    }

    @Test("The rest ended by itself, by \"Start now\", by Undo")
    func arrivals() throws {
        let (world, model, _) = try resting()
        defer { world.scratch.remove() }
        world.pass(150)
        #expect(model.printPhase == .lifting(after: .restOver))
        // Also when the timer has forgotten it.
        world.pass(30)
        world.services.restTimer.clear()
        #expect(model.printPhase == .lifting(after: .restOver))
        model.log(reps: 10)
        model.startNow()
        #expect(model.printPhase == .lifting(after: .startedEarly))
        model.log(reps: 10)
        model.undo()
        #expect(model.printPhase == .lifting(after: .undo))
    }

    @Test("A set without a rest is printed for a moment, and then the next one comes")
    func withoutRest() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for entry in model.entries.prefix(2) {
            try world.services.workouts.updateExercise(entry.id, in: world.workoutID, now: world.time.date) { $0.supersetGroup = 1 }
        }
        model.load()
        model.log(reps: 9)
        #expect(model.currentIndex == 1 && model.printPhase.saved?.number == 9 && model.printPhase.saved?.isNew == true)
        #expect(model.printPhase.span?.remaining(at: world.time.date) == 0)
        world.pass(0.8)
        #expect(model.printPhase.saved?.number == 9)
        world.pass(0.2)
        #expect(model.printPhase == .lifting())
        // The round is complete: the rest, with the number of this set.
        model.log(reps: 8)
        #expect(model.currentIndex == 0 && model.printPhase.saved?.number == 8)
        #expect((model.printPhase.span?.remaining(at: world.time.date) ?? 0) > 60)
    }

    @Test("Nothing is open: full, and Undo opens the last set again")
    func full() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        while model.currentSet != nil {
            model.log(reps: 10)
            world.pass(200)
        }
        let last = try #require(model.entries.last?.orderedSets.last)
        #expect(model.printPhase.saved?.id == last.id && model.printPhase.span == nil)
        #expect(model.question?.set.id == last.id, "The last set is asked about at the end")
        model.undo()
        #expect(model.printPhase == .lifting(after: .undo) && model.currentSet?.id == last.id)
    }

    @Test("How heavy the print is: normal, the last set of an exercise, a record")
    func weights() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for number in 1...3 {
            model.log(reps: 10)
            #expect(model.printPhase.saved?.weight == (number < 3 ? .normal : .lastOfExercise))
            world.pass(200)
        }
        let (other, best) = try open(topped: true, weight: 42.5, reps: 8)
        defer { other.scratch.remove() }
        best.log(reps: 8)
        #expect(best.printPhase.saved?.weight == .best)
    }

    // MARK: Who is asked (4.4)

    @Test("The question stands at most 0.8 seconds after the tap, 1.3 after a new best")
    func soonAsked() {
        #expect(PrintedSet.Weight.normal.settles <= 0.8 && PrintedSet.Weight.lastOfExercise.settles <= 0.8)
        #expect(PrintedSet.Weight.best.settles <= 1.3)
    }

    @Test("Answered, answered again or not at all: the rest ends at the same second")
    func questionCostsNoRest() throws {
        for answers in [[], [2.0], [2.0, 0.0]] {
            let (world, model, id) = try resting()
            defer { world.scratch.remove() }
            let end = try #require(model.printPhase.span?.end)
            for answer in answers {
                world.pass(7)
                model.setAnswer(answer, of: id)
            }
            #expect(model.printPhase.span?.end == end && world.services.restTimer.state?.endDate == end)
            world.time.advance(by: end.timeIntervalSince(world.time.date) - 1)
            #expect(model.printPhase.span != nil)
            world.pass(1)
            #expect(model.printPhase == .lifting(after: .restOver))
        }
    }

    @Test("Warm-ups, sets to failure and 0 repetitions are not asked about; drop sets are", arguments: [
        (SetType.working, 10, true), (.drop, 10, true), (.warmup, 10, false), (.failure, 10, false), (.working, 0, false),
    ])
    func asked(type: SetType, reps: Int, isAsked: Bool) throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        model.setType(type, of: try world.set(0, 0).id)
        model.log(reps: reps)
        #expect((model.question != nil) == isAsked)
        #expect(model.printPhase.saved?.caption == (isAsked ? nil : WorkoutText.repsUnit(reps)))
    }

    @Test("The question goes with an answer, with the next set and with 0, never with time")
    func questionGoes() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(149)
        #expect(model.question?.set.id == id)
        model.correct(0, of: id)
        #expect(model.question == nil)
        model.undo()
        #expect(model.question?.set.id == id)
        let end = model.printPhase.span?.end
        model.setAnswer(2, of: id)
        #expect(model.question == nil && model.printPhase.saved?.caption == WorkoutText.repsUnit(10))
        #expect(model.printPhase.span?.end == end, "An answer does not move the rest")
        world.pass(1)
        model.log(reps: 10)
        let second = try world.set(0, 1).id
        #expect(model.question?.set.id == second)
    }

    // MARK: Undo (4.4)

    /// What a person can see of the workout.
    private struct Seen: Equatable {
        struct Values: Equatable {
            var id: UUID, type: SetType, weight: Double?, reps: Int?, rir: Double?, done: Date?
        }
        var place: UUID?
        var order: [UUID]
        var sets: [Values]
        var question: UUID?
        var printed: UUID?
        var number: Int?
        var restEnd: Date?
        var dial: Int

        @MainActor
        init(_ world: World, _ model: WorkoutModel) throws {
            let stored = try world.stored()
            place = model.entryID
            order = stored.orderedExercises.map(\.id)
            sets = stored.orderedExercises.flatMap(\.orderedSets).map {
                Values(id: $0.id, type: $0.type, weight: $0.weightKg, reps: $0.reps, rir: $0.rir, done: $0.completedAt)
            }
            question = model.question?.set.id
            printed = model.printPhase.saved?.id
            number = model.printPhase.saved?.number
            if case .running(let state) = model.rest { restEnd = state.endDate }
            dial = model.dialReps
        }
    }

    @Test("Undo through every state of the rest, in order, back to an untouched workout: the same rest, order, place and dial")
    func undoEverything() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        // An exercise that is logged before its turn moves up.
        model.go(to: model.entries[2].id)
        model.dialReps = 8
        let first = try #require(model.currentSet?.id)
        let actions: [@MainActor () throws -> Void] = [
            { model.log(reps: 8) },
            { model.setAnswer(2, of: first) },
            { model.setAnswer(4, of: first) },
            { model.correct(9, of: first) },
            { model.startNow() },
            { model.log(reps: 10) },
            { model.setEnded(.keepRest) },
            { model.correct(0, of: try #require(model.printPhase.saved?.id)) },
        ]
        var seen: [Seen] = []
        for (index, action) in actions.enumerated() {
            seen.append(try Seen(world, model))
            try action()
            #expect(try Seen(world, model) != seen[index], "step \(index) does something")
            world.pass(5)
        }
        for index in actions.indices.reversed() {
            #expect(model.lastStep != nil)
            model.undo()
            #expect(try Seen(world, model) == seen[index], "back before step \(index)")
            world.pass(5)
        }
        #expect(model.lastStep == nil && world.services.restTimer.state == nil)
        #expect(try world.stored().doneSetCount == 0)
    }

    @Test("After an answer Undo brings the question back, after a changed answer the older one, after a correction the older number")
    func undoInTheRest() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        model.setAnswer(2, of: id)
        model.undo()
        #expect(model.question?.set.id == id && model.printPhase.saved?.caption == nil)
        model.setAnswer(2, of: id)
        model.setAnswer(3, of: id)
        model.undo()
        #expect(model.location(ofSet: id)?.set.rir == 2 && model.question == nil)
        model.correct(7, of: id)
        model.undo()
        #expect(model.printPhase.saved?.number == 10)
        #expect(model.location(ofSet: id)?.set.rir == 2)
    }

    @Test("Undo of a correction after the last set of an exercise leaves the next one in its place")
    func undoKeepsThePlace() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for number in 1...3 {
            model.log(reps: 10)
            world.pass(number < 3 ? 150 : 30)
        }
        let next = model.entryID, last = try world.set(0, 2).id
        #expect(model.currentIndex == 1)
        model.correct(9, of: last)
        #expect(model.printPhase.saved?.number == 9)
        model.undo()
        #expect(model.entryID == next && model.printPhase.saved?.number == 10)
        model.undo()
        #expect(model.currentIndex == 0 && model.currentSet?.id == last, "The set itself is open again, on its exercise")
    }

    @Test("\"Start now\" is stored and comes back where the rest would be; once it would be over, Undo takes the set")
    func undoStartNow() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        let end = try #require(model.printPhase.span?.end)
        world.pass(30)
        model.startNow()
        #expect(world.services.restTimer.isRunning(at: world.time.date) == false)
        world.pass(10)
        let again = world.model()
        #expect(again.printPhase == .lifting())
        again.undo()
        #expect(again.printPhase.saved?.id == id && again.printPhase.saved?.isNew == false && again.printPhase.span?.end == end)
        #expect(again.question?.set.id == id)
        #expect(world.services.restTimer.state?.endDate == end, "It will sound at the same second")

        again.startNow()
        world.pass(200)
        again.undo()
        #expect(again.printPhase == .lifting(after: .undo) && again.currentSet?.id == id)
    }

    @Test("An older rest of another exercise goes on when a set is taken back")
    func undoBringsTheOlderRest() throws {
        let (world, model, _) = try resting()
        defer { world.scratch.remove() }
        let older = try #require(world.services.restTimer.state)
        world.pass(20)
        model.go(to: model.entries[1].id)
        model.log(reps: 10)
        #expect(world.services.restTimer.state?.workoutExerciseID == model.entries[1].id)
        world.pass(5)
        model.undo()
        #expect(world.services.restTimer.state == older && model.printPhase == .lifting(after: .undo))
    }

    // MARK: The end of the rest (4.8)

    @Test("A finger is on the dial of the printed number: the clock stands at 0:00, the number is stored, then the next set comes")
    func fingerOnThePrintedNumber() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(140)
        model.isTouched = true
        world.pass(11)
        #expect(model.printPhase.saved?.id == id && model.printPhase.span?.remaining(at: world.time.date) == 0)
        // Long after the timer has forgotten the rest.
        world.pass(20)
        world.services.restTimer.clear()
        #expect(model.printPhase.saved?.id == id)
        model.correct(9, of: id)
        #expect(model.printPhase.saved?.number == 9)
        model.isTouched = false
        #expect(model.printPhase == .lifting(after: .restOver))
        #expect(try world.set(0, 0).reps == 9)
    }

    @Test("A finger is on an answer key: it counts, then the next set comes")
    func fingerOnAKey() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(149)
        model.isTouched = true
        world.pass(2)
        #expect(model.question?.set.id == id && model.printPhase.saved?.caption == nil, "The keys still stand there")
        model.setAnswer(3, of: id)
        model.isTouched = false
        #expect(try world.set(0, 0).rir == 3)
        #expect(model.printPhase == .lifting(after: .restOver))
    }

    @Test("A finger is on plus: a longer rest goes on and ends again")
    func fingerOnPlus() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(149)
        model.isTouched = true
        world.pass(2)
        #expect(model.restSetID == id)
        model.changeRest(by: 15, afterSet: id, always: false)
        #expect(model.printPhase.span?.remaining(at: world.time.date) == 14)
        #expect(world.services.restTimer.isRunning(at: world.time.date))
        model.isTouched = false
        #expect(model.printPhase.saved?.id == id)
        world.pass(14)
        #expect(model.printPhase == .lifting(after: .restOver))
    }

    @Test("Minus and a time that has passed: the rest is over, without a sound, once the finger has left")
    func shorterThanWhatHasPassed() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(100)
        model.isTouched = true
        model.setRest(90, afterSet: id, always: false)
        #expect(model.printPhase.saved?.id == id && model.printPhase.span?.remaining(at: world.time.date) == 0)
        model.isTouched = false
        #expect(model.printPhase == .lifting(after: .startedEarly))
        #expect(!world.services.restTimer.isOver(at: world.time.date))
    }

    @Test("A finger that comes down after the end holds nothing back")
    func fingerAfterTheEnd() throws {
        let (world, model, _) = try resting()
        defer { world.scratch.remove() }
        world.pass(150)
        model.isTouched = true
        #expect(model.printPhase == .lifting(after: .restOver))
    }

    @Test("What the finger does counts: \"Start now\", or the name, which opens the list")
    func fingerElsewhere() throws {
        for opensList in [false, true] {
            let (world, model, _) = try resting()
            defer { world.scratch.remove() }
            world.pass(149)
            model.isTouched = true
            world.pass(2)
            if opensList { model.isListOpen = true } else { model.startNow() }
            model.isTouched = false
            #expect(model.printPhase == .lifting(after: opensList ? .nothing : .startedEarly))
        }
    }

    enum Cover: CaseIterable { case list, page, keypad, keypadOfTheSet }

    @Test("Something is open: the next set stands behind it at once, and closing it shows that without a push", arguments: Cover.allCases)
    func covered(by cover: Cover) throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(100)
        switch cover {
        case .list: model.isListOpen = true
        case .page: model.openPage(.changeSet(setID: id))
        case .keypad: model.openKeypad()
        case .keypadOfTheSet:
            model.openChange(of: id)
            model.openKeypad()
        }
        #expect(model.printPhase.saved?.id == id, "The rest goes on behind it")
        // A finger on the sheet does not hold it.
        model.isTouched = true
        world.pass(50)
        #expect(model.printPhase == .lifting())
        model.isTouched = false
        // It goes on working for its set.
        if cover == .page || cover == .keypadOfTheSet {
            model.editChange { $0.reps = 6 }
            model.finishTyping()
            model.saveChange()
            #expect(try world.set(0, 0).reps == 6)
        }
        model.cancelTyping()
        model.isListOpen = false
        #expect(model.printPhase == .lifting())
    }

    @Test("The print still moves when the rest is over: it ends first")
    func printEndsFirst() throws {
        let (world, model) = try open(topped: true, weight: 42.5, reps: 8)
        defer { world.scratch.remove() }
        try world.services.workouts.updateExercise(model.entries[0].id, in: world.workoutID, now: world.time.date) { $0.restSeconds = 1 }
        model.load()
        model.log(reps: 8)
        #expect(model.printPhase.saved?.weight == .best)
        world.pass(1.05)
        #expect(model.printPhase.saved?.number == 8 && model.printPhase.span?.remaining(at: world.time.date) == 0)
        world.pass(0.2)
        #expect(model.printPhase == .lifting(after: .restOver))
    }

    @Test("Another exercise is on the screen: nothing changes there; back during the rest it stands as it was, after it the next set")
    func otherExercise() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        let a = model.entries[0].id, b = model.entries[1].id
        world.pass(20)
        model.go(to: b)
        #expect(model.printPhase == .lifting())
        #expect(world.services.restTimer.state?.workoutExerciseID == a, "Sound and Lock Screen go on")
        world.pass(10)
        model.go(to: a)
        #expect(model.printPhase.saved?.id == id && model.printPhase.saved?.isNew == false && model.question?.set.id == id)
        #expect(model.printPhase.span?.remaining(at: world.time.date) == 120)
        model.go(to: b)
        world.pass(121)
        #expect(model.printPhase == .lifting())
        model.go(to: a)
        #expect(model.printPhase == .lifting())
    }

    @Test("Between two exercises: choosing another one only changes which comes next")
    func betweenExercises() throws {
        let (world, model) = try open()
        defer { world.scratch.remove() }
        for number in 1...3 {
            model.log(reps: 10)
            if number < 3 { world.pass(151) }
        }
        let last = try world.set(0, 2).id, end = try #require(model.printPhase.span?.end)
        #expect(model.currentIndex == 1)
        world.pass(20)
        model.go(to: model.entries[3].id)
        #expect(model.printPhase.saved?.id == last && model.printPhase.span?.end == end)
        world.pass(140)
        #expect(model.printPhase == .lifting(after: .restOver) && model.currentIndex == 3)
    }

    @Test("Swapping another exercise during the rest changes only the list; swapping the begun one leaves it its sets and its rest")
    func swapDuringTheRest() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(20)
        let first = try #require(model.entryID), phase = model.printPhase
        func another(_ entry: UUID) throws -> UUID {
            try #require(world.services.workouts.swapCandidates(forExercise: entry, in: world.workoutID).first).id
        }
        let second = try another(model.entries[1].id)
        model.swap(model.entries[1].id, with: second)
        #expect(model.entryID == first && model.entries[1].exerciseID == second)
        #expect(model.printPhase == phase && model.question?.set.id == id)

        let other = try another(first)
        model.swap(first, with: other)
        #expect(model.currentExercise?.id == other && model.currentIndex == 1)
        #expect(model.printPhase.saved?.id == id && model.printPhase.span == phase.span, "The rest goes on before the new one")
        #expect(model.question?.set.id == id && model.currentSet != nil)
        #expect(try world.set(0, 0).isDone)
        world.pass(140)
        #expect(model.printPhase == .lifting(after: .restOver) && model.currentExercise?.id == other)
    }

    @Test("More time after the end, from the Lock Screen: the rest is back, and nothing is printed again")
    func moreTimeLater() throws {
        let (world, model, id) = try resting()
        defer { world.scratch.remove() }
        world.pass(152)
        #expect(model.printPhase == .lifting(after: .restOver))
        world.services.restTimer.extend(by: 30)
        model.load()
        #expect(model.printPhase.saved?.id == id && model.printPhase.saved?.isNew == false)
        #expect((model.printPhase.span?.remaining(at: world.time.date) ?? 0) > 20)
    }

    // MARK: Taking turns

    @Test("In turns the number that was just saved is printed, with the rest of the exercise that is next")
    func turns() throws {
        let (world, model, firstOfA) = try resting()
        defer { world.scratch.remove() }
        let a = model.entries[0].id, b = model.entries[1].id
        world.pass(60)
        model.go(to: b)
        model.log(reps: 9)
        let firstOfB = try #require(model.printPhase.saved?.id)
        #expect(firstOfB != firstOfA)
        world.pass(60)
        model.go(to: a)
        model.startNow()
        model.log(reps: 8)
        let second = try world.set(0, 1).id
        #expect(model.turns != nil && model.entryID == b)
        for shown in [model, world.model()] {
            #expect(shown.printPhase.saved?.id == second && shown.printPhase.saved?.number == 8)
            #expect(shown.question?.set.id == second, "The question is about the printed set")
            #expect(shown.restSetID == firstOfB, "The clock is the one of the exercise that comes")
        }
        // Somebody looks at the other one and comes back: its own set.
        model.go(to: a)
        model.go(to: b)
        #expect(model.printPhase.saved?.id == firstOfB)
        model.startNow()
        #expect(model.printPhase == .lifting(after: .startedEarly) && model.entryID == b)
        #expect(model.rest(of: a)?.wasSkipped == false, "The rest of the other one goes on")
    }

    // MARK: Words

    @Test("One wording for the end of a rest in Hebrew: app, widgets, notification and the new screen")
    func hebrewEndOfTheRest() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let widgets = try #require(try FileManager.default.contentsOfDirectory(at: plugIns, includingPropertiesForKeys: nil)
            .compactMap(Bundle.init(url:)).first { $0.path(forResource: "he", ofType: "lproj") != nil })
        let hebrew = try #require(widgets.path(forResource: "he", ofType: "lproj").flatMap(Bundle.init(path:)))
        let app = try #require(Bundle.main.path(forResource: "he", ofType: "lproj").flatMap(Bundle.init(path:)))
        for key in ["Rest over", "End of the rest"] {
            for bundle in [app, hebrew] {
                #expect(bundle.localizedString(forKey: key, value: nil, table: nil) == "המנוחה נגמרה", "\(key) in \(bundle.bundlePath)")
            }
        }
        #expect(WorkoutText.restIsOver(language: .hebrew) == "המנוחה נגמרה")
    }
}
