import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// What the new workout screen asks of its model: the dial, the print and the one sheet.
@MainActor
@Suite("Workout model: dial, print block, pages")
struct WorkoutPageModelTests {
    private typealias World = WorkoutModelTests.World

    @Test("The number of the dial is saved with the set; the sets after it keep their plan, and one Undo brings both back")
    func logWithReps() throws {
        let world = try World()
        try world.fill(weight: 40, reps: 10)
        let model = world.model()
        let first = try #require(model.currentSet)
        #expect(model.plannedReps == 10 && model.dialReps == 10)
        #expect(model.printPhase == .lifting())

        model.dialReps = 8
        #expect(try world.set(0, 0).reps == 10, "moving the dial stores nothing")
        model.log(reps: 8)
        #expect(try world.set(0, 0).reps == 8)
        #expect(try world.set(0, 0).isDone)
        #expect(try world.set(0, 1).reps == 10)
        #expect(model.dialReps == 10, "the next set starts at its plan")
        #expect(model.question?.set.id == first.id)

        guard case .resting(let printed, let rest) = model.printPhase else {
            Issue.record("no rest: \(model.printPhase)")
            return
        }
        #expect(printed.id == first.id && printed.number == 8 && printed.isNew)
        #expect(printed.caption == nil, "the question stands there")
        #expect(rest.start == world.time.date && rest.end > rest.start)

        model.undo()
        #expect(try world.set(0, 0).reps == 10)
        #expect(try !world.set(0, 0).isDone)
        #expect(model.printPhase == .lifting(after: .undo))
        #expect(model.dialReps == 8, "the dial stands where it was saved")
    }

    @Test("A page that is asked for twice stands there once")
    func samePageTwice() throws {
        let world = try World()
        let model = world.model()
        model.openPage(.addExercise)
        model.openPage(.addExercise)
        #expect(model.isListOpen && model.listPath == [.addExercise])
        model.openPage(.end)
        #expect(model.listPath == [.addExercise, .end])
    }

    @Test("A set without a weight is saved as it is, and asks for the weight afterwards")
    func logWithoutWeight() throws {
        let world = try World()
        let model = world.model()
        try #require(model.currentSet?.weightKg == nil)
        model.log(reps: 9)
        #expect(model.failure == nil)
        #expect(try world.set(0, 0).isDone)
        #expect(try world.set(0, 0).weightKg == nil)
        #expect(try world.set(0, 0).reps == 9)
        model.setAnswer(2, of: try world.set(0, 0).id)
        guard case .resting(let printed, _) = model.printPhase else {
            Issue.record("no rest")
            return
        }
        #expect(printed.caption == WorkoutText.whichWeight())
    }

    @Test("A correction and a changed answer are one step each; 0 repetitions have no answer")
    func correctAndAnswer() throws {
        let world = try World()
        try world.fill()
        let model = world.model()
        model.log(reps: 10)
        let id = try world.set(0, 0).id
        model.correct(9, of: id)
        #expect(try world.set(0, 0).reps == 9)
        #expect(model.question?.set.id == id, "the question is still open")
        model.setAnswer(2, of: id)
        #expect(try world.set(0, 0).rir == 2)
        #expect(model.question == nil)
        model.setAnswer(4, of: id)
        #expect(try world.set(0, 0).rir == 4)
        model.correct(0, of: id)
        #expect(try world.set(0, 0).reps == 0)
        #expect(try world.set(0, 0).rir == nil)

        model.undo()
        #expect(try world.set(0, 0).reps == 9)
        #expect(try world.set(0, 0).rir == 4)
        model.undo()
        #expect(try world.set(0, 0).rir == 2)
        model.undo()
        #expect(model.question?.set.id == id)
        model.undo()
        #expect(try world.set(0, 0).reps == 10)
        #expect(try world.set(0, 0).isDone)
        model.undo()
        #expect(try !world.set(0, 0).isDone)
    }

    @Test("After the last set of an exercise the next one is there at once, and the print still tells the old one")
    func lastSetOfExercise() throws {
        let world = try World()
        try world.fill()
        let model = world.model()
        let entry = try #require(model.currentEntry)
        for _ in entry.sets {
            model.log(reps: 10)
            world.pass(5)
        }
        #expect(model.entryID == model.entries[1].id)
        guard case .resting(let printed, _) = model.printPhase else {
            Issue.record("no rest: \(model.printPhase)")
            return
        }
        #expect(printed.id == entry.orderedSets.last?.id)
        #expect(printed.weight == .lastOfExercise)
    }

    @Test("\"Start now\" ends the rest with a small push, a rest that runs out with a large one")
    func restEnds() throws {
        let world = try World()
        try world.fill()
        let model = world.model()
        model.log(reps: 10)
        model.startNow()
        #expect(model.printPhase == .lifting(after: .startedEarly))
        model.log(reps: 10)
        guard case .resting(_, let rest) = model.printPhase else {
            Issue.record("no rest")
            return
        }
        model.isTouched = true
        world.pass(rest.end.timeIntervalSince(rest.start))
        guard case .resting = model.printPhase else {
            Issue.record("the next set did not wait for the finger")
            return
        }
        model.isTouched = false
        #expect(model.printPhase == .lifting(after: .restOver))
        model.isListOpen = true
        #expect(model.printPhase == .lifting())
    }

    @Test("When nothing is open the colour stays, and a best set says so")
    func allDone() throws {
        let world = try World(topped: true)
        try world.fill(weight: 42.5, reps: 8)
        let model = world.model()
        while model.currentSet != nil {
            model.log(reps: 8)
            world.pass(200)
        }
        guard case .full(let printed) = model.printPhase else {
            Issue.record("not full: \(model.printPhase)")
            return
        }
        #expect(printed.id == model.entries.last?.orderedSets.last?.id)
        // The heaviest weight so far counts once for each exercise.
        #expect(model.entries.allSatisfy { entry in entry.sets.contains { model.bests.contains($0.id) } })
    }

    @Test("One sheet: a page opens the list with it, a second one lies on top, closing leaves nothing behind")
    func pages() throws {
        let world = try World()
        let model = world.model()
        let entry = try #require(model.currentEntry)
        model.openPage(.swap(entryID: entry.id))
        #expect(model.isListOpen && model.listPath == [.swap(entryID: entry.id)])
        model.openPage(.swapAll(entryID: entry.id))
        #expect(model.listPath.count == 2)
        model.isListOpen = false
        #expect(model.listPath.isEmpty)
        // A page opened from the screen is not the list: the hint of the first set still stands.
        #expect(WorkoutHints.current(for: model)?.id == 1)
    }
}

/// The words of the new screen in both languages.
@Suite("Workout text")
struct WorkoutTextTests {
    /// Without the marks that keep numbers in order.
    private func plain(_ text: String?) -> String? {
        text.map { String($0.unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) && $0.value != 0x200F && $0.value != 0x200E }) }
    }

    @Test("The words of the contract, in English and Hebrew")
    func words() {
        func check(_ english: String, _ hebrew: String, _ text: (DisplayLanguage) -> String?) {
            #expect(plain(text(.english))?.replacing("\u{00A0}", with: " ") == english)
            #expect(plain(text(.hebrew))?.replacing("\u{00A0}", with: " ") == hebrew)
        }
        check("Done", "סיימתי") { WorkoutText.done(language: $0) }
        check("rep", "חזרה") { WorkoutText.repsUnit(1, language: $0) }
        check("reps each side", "חזרות לכל צד") { WorkoutText.repsUnit(8, eachSide: true, language: $0) }
        check("How many more could you do?", "כמה עוד יכולת לעשות?") { WorkoutText.question(language: $0) }
        check("Could do no more", "לא יכולת עוד") { WorkoutText.answer(0, language: $0) }
        check("Could do 2 more", "יכולת עוד 2") { WorkoutText.answer(2, language: $0) }
        check("Could do 2 or 3 more", "יכולת עוד 2 או 3") { WorkoutText.answer(2.5, language: $0) }
        check("Could do 4+ more", "יכולת עוד 4+") { WorkoutText.answer(4, language: $0) }
        check("Between 2 and 3", "בין 2 ל־3") { WorkoutText.between(2, language: $0) }
        check("Always for Chest Press", "תמיד ב־Chest Press") { WorkoutText.always(for: "Chest Press", language: $0) }
        check("2 min ago", "לפני 2 דק׳") { WorkoutText.minutesAgo(2, language: $0) }
        check("Waiting 4:10", "מחכה 4:10") { WorkoutText.waiting(250, language: $0) }
        check("Waiting 12 min", "מחכה 12 דק׳") { WorkoutText.waiting(725, language: $0) }
        check("Lat Pulldown, rest 1:12", "Lat Pulldown, מנוחה 1:12") { WorkoutText.rest(of: "Lat Pulldown", left: 72, language: $0) }
        check("Lat Pulldown is ready", "Lat Pulldown: אפשר להתחיל") { WorkoutText.isReady("Lat Pulldown", language: $0) }
        check("Rest is over", "המנוחה נגמרה") { WorkoutText.restIsOver(language: $0) }
        check("20 min, 3,123 kg", "20 דק׳, 3,123 ק״ג") { WorkoutText.summary(minutes: 20, volumeKg: 3_123, unit: .kg, language: $0) }
        check("Reverse Crunch, set 2", "Reverse Crunch, סט 2") { WorkoutText.set(2, of: "Reverse Crunch", language: $0) }
        check("7 of 20 sets done, 32 min", "בוצעו 7 מתוך 20 סטים, 32 דק׳") { WorkoutText.progress(done: 7, of: 20, minutes: 32, language: $0) }
        check("Done, set 2, 42.5 kilograms", "סיימתי, סט 2, 42.5 kilograms") { WorkoutText.spokenDone(set: 2, weight: "42.5 kilograms", language: $0) }
        check("12 reps, planned 10", "12 חזרות, בתוכנית 10") { WorkoutText.spokenReps(12, planned: 10, language: $0) }
        check("Set 2 saved, 10 reps.", "סט 2 נשמר, 10 חזרות.") { WorkoutText.saved(set: 2, reps: 10, rest: nil, language: $0) }
        check("Lat Pulldown moved up to second place", "Lat Pulldown עבר למקום השני") { WorkoutText.movedUp("Lat Pulldown", to: 2, language: $0) }
    }

    @Test("Numbers with a sign stay in order in Hebrew")
    func isolated() {
        #expect(WorkoutText.answer(4, language: .hebrew)?.contains("\u{2066}4+\u{2069}") == true)
        #expect(WorkoutText.key(4) == "\u{2066}4+\u{2069}")
    }
}
