import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing
@testable import NextSet

/// The workout screen on a real store: one tap logs the set that is shown, a second tap never logs another one, undo goes
/// back step by step, and closing the app at any moment loses nothing (docs/DESIGN.md 5).
@MainActor
@Suite("Workout model")
struct WorkoutModelTests {
    /// A seeded store with an open "Upper A", settings of its own and clocks the test moves.
    @MainActor
    final class World {
        let scratch: ScratchDefaults
        let settings: SharedSettings
        let time = TestClock()
        let services: AppServices
        let workoutID: UUID
        var uptime: TimeInterval = 100
        var isVoiceOverOn = false

        /// - Parameter topped: "Upper A" was done a week before with 40 kg and the most repetitions in every set, so that
        ///   every exercise may go up.
        init(unit: WeightUnit = .kg, topped: Bool = false, restTimerEnvironment: RestTimerEnvironment? = nil) throws {
            scratch = try ScratchDefaults()
            settings = SharedSettings(defaults: scratch.defaults)
            settings.weightUnit = unit
            let container = try ModelContainerFactory.make(inMemory: true, cloudSync: false)
            services = AppServices(
                container: container, settings: settings, clock: time.clock, restTimerEnvironment: restTimerEnvironment
            )
            try services.seed.install(examplePlan: true)
            if topped {
                let done = time.date
                let last = try services.workouts.start(planDay: SeedData.PlanID.upperA, now: time.date)
                for entry in last.exercises {
                    for set in entry.sets {
                        try services.workouts.updateSet(set.id, in: last.id, now: time.date) {
                            $0.weightKg = 40
                            $0.reps = entry.repMax
                            $0.rir = 2
                            $0.completedAt = done
                        }
                    }
                }
                try services.workouts.finish(last.id, now: time.date.addingTimeInterval(2_400))
                time.advance(by: 7 * 86_400)
            }
            workoutID = try services.workouts.start(planDay: SeedData.PlanID.upperA, now: time.date).id
        }

        /// A new model reads everything from the store: the app was closed and opened again.
        func model() -> WorkoutModel {
            let model = WorkoutModel(workoutID: workoutID, services: services)
            model.uptime = { [self] in uptime }
            model.isVoiceOverOn = { [self] in isVoiceOverOn }
            model.load()
            return model
        }

        func stored() throws -> WorkoutRecord { try #require(try services.workouts.workout(id: workoutID)) }

        func set(_ exercise: Int, _ set: Int) throws -> SetRecord { try stored().orderedExercises[exercise].orderedSets[set] }

        func pass(_ seconds: TimeInterval) {
            time.advance(by: seconds)
            uptime += seconds
        }

        /// Weight and repetitions of every set, so that the button logs.
        func fill(weight: Double = 40, reps: Int = 10) throws {
            for set in try stored().exercises.flatMap(\.sets) {
                try services.workouts.updateSet(set.id, in: workoutID, now: time.date) {
                    $0.weightKg = weight
                    $0.reps = reps
                }
            }
        }
    }

    // MARK: One tap

    @Test("The first time the button asks for the weight; the weight is for every set, the repetitions stand there")
    func firstTime() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        #expect(model.phase == .ready)
        #expect(model.currentExercise?.name == "Chest Press Machine")
        #expect(model.mainAction == .typeWeight)
        #expect(model.line == .position(number: 1, count: 3, last: nil))
        model.pressMain()
        #expect(model.typing?.field == .weight)
        #expect(try world.stored().doneSetCount == 0)

        model.typed(WorkoutLogic.untouchedField, in: .weight)
        #expect(model.typing?.isWeightUntouched == true)
        model.typed(WorkoutLogic.untouchedField + "4", in: .weight)
        model.typed(WorkoutLogic.untouchedField, in: .weight)
        #expect(model.typing?.weight == "", "The only digit was deleted")
        model.typed(WorkoutLogic.untouchedField + "42", in: .weight)
        #expect(model.typedTakers == [2, 3])
        model.finishTyping()
        #expect(model.typing == nil)
        #expect(try world.stored().orderedExercises[0].sets.allSatisfy { $0.weightKg == 42 })
        #expect(try world.stored().doneSetCount == 0, "Done of the keypad never logs")
        #expect(model.mainAction == .log(number: 1))
    }

    @Test("One tap logs the shown set, starts its rest, asks the question, and shows the next set")
    func oneTap() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        world.pass(90)
        model.pressMain()
        let set = try world.set(0, 0)
        #expect(set.completedAt == world.time.date && set.weightKg == 40 && set.reps == 10)
        let rest = try #require(world.services.restTimer.state)
        #expect(rest.setID == set.id && rest.duration == 150 && rest.startDate == world.time.date)
        #expect(model.rest == .running(rest))
        #expect(model.line == .question(name: nil))
        #expect(model.mainAction == .log(number: 2))

        world.pass(1)
        model.answer(2)
        #expect(try world.set(0, 0).rir == 2)
        #expect(model.line == .result(WorkoutWords.setLine(try #require(WorkoutLogic.location(ofSet: set.id, in: world.stored())), exercise: model.currentExercise, showsName: false, unit: .kg), isDone: true))
        world.pass(149)
        #expect(model.rest == .over)
    }

    @Test("Two quick taps log one set; after the lock the next tap logs the next one")
    func lock() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        world.pass(0.1)
        model.pressMain()
        world.pass(0.6)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 1)
        world.pass(0.2)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 2)
        #expect(try world.set(0, 1).isDone && !world.set(0, 2).isDone)
    }

    @Test("A tap that hits an answer in the moment it appears does not count")
    func answerLock() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        model.answer(0)
        #expect(model.question != nil)
        world.pass(0.3)
        model.answer(nil)
        #expect(model.question == nil)
        #expect(try world.set(0, 0).rir == nil)
        #expect(try world.stored().unansweredSets.count == 1)
    }

    // MARK: To the next exercise

    /// Logs the three sets of the first exercise.
    private func logFirstExercise(_ world: World, _ model: WorkoutModel) {
        for _ in 0..<3 {
            model.pressMain()
            world.pass(1)
        }
    }

    @Test("After the last set the next exercise slides in; no tap during the slide or right after it logs a set")
    func slide() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        for _ in 0..<2 {
            model.pressMain()
            world.pass(1)
        }
        model.pressMain()
        let first = model.entryID
        world.pass(0.2)
        model.pressMain()
        await model.waitForSlide()
        #expect(model.entryID != first && model.currentIndex == 1)
        world.pass(0.5)
        model.pressMain()
        world.pass(0.5)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 3, "The lock holds until 0.8 s after the slide")
        // The question of the exercise before can still be answered here.
        #expect(model.line == .question(name: "Chest Press Machine"))
        world.pass(0.5)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 4)
        #expect(try world.set(1, 0).isDone)
    }

    @Test("Nothing slides away under an open sheet; the button then says Next")
    func noSlideUnderASheet() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        logFirstExercise(world, model)
        model.sheet = .exercises
        await model.waitForSlide()
        #expect(model.currentIndex == 0)
        #expect(model.mainAction == .next)
        model.sheet = nil
        model.pressMain()
        #expect(model.currentIndex == 1)
        #expect(try world.stored().doneSetCount == 3)
    }

    @Test("A sheet asked for while another one is closing opens after it, and only once")
    func sheetAfterSheet() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        model.openSheet(.exercises)
        #expect(model.sheet == .exercises)
        model.sheetAppeared()
        model.sheet = nil
        model.openSheet(.addExercise)
        #expect(model.sheet == nil, "The list is still closing")
        model.sheetClosed()
        #expect(model.sheet == .addExercise)
        model.sheetAppeared()
        model.sheet = nil
        model.sheetClosed()
        #expect(model.sheet == nil)
        model.openSheet(.end)
        #expect(model.sheet == .end)
    }

    @Test("With VoiceOver the next exercise waits for the answer")
    func slideWithVoiceOver() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        world.isVoiceOverOn = true
        try world.fill()
        let model = world.model()
        logFirstExercise(world, model)
        await model.waitForSlide()
        #expect(model.currentIndex == 0)
        model.answer(3)
        await model.waitForSlide()
        #expect(model.currentIndex == 1)
    }

    @Test("Going to another exercise by hand hides the line of the one before and logs nothing")
    func byHand() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        world.pass(1)
        model.answer(2)
        model.swipe(1)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 1)
        #expect(model.line == .position(number: 1, count: 3, last: nil))
        #expect(!model.canUndo)
        model.swipe(-1)
        #expect(model.canUndo)
        model.swipe(-1)
        #expect(model.currentIndex == 0, "There is nothing before the first one")
    }

    // MARK: Undo

    @Test("Undo goes back step by step: the answer, the set with its rest, then the set before")
    func undo() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        let rest = try #require(world.services.restTimer.state)
        world.pass(5)
        model.answer(2)
        world.pass(20)
        model.pressMain()
        world.pass(2)
        #expect(model.line == .question(name: nil))

        // The second set: open again, and the rest of the first one goes on.
        model.undo()
        #expect(try world.stored().doneSetCount == 1)
        #expect(world.services.restTimer.state == rest)
        #expect(model.mainAction == .log(number: 2))
        #expect(model.question == nil)

        // The answer: the question stands there again.
        model.undo()
        #expect(try world.set(0, 0).rir == nil)
        #expect(model.line == .question(name: nil))

        // The first set: no rest runs any more.
        model.undo()
        #expect(try world.stored().doneSetCount == 0)
        #expect(world.services.restTimer.state == nil)
        #expect(model.mainAction == .log(number: 1))
        #expect(!model.canUndo)
        model.undo()
        #expect(try world.stored().doneSetCount == 0)
    }

    @Test("Undo after the slide comes back to the exercise of the set")
    func undoAfterSlide() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        logFirstExercise(world, model)
        await model.waitForSlide()
        #expect(model.currentIndex == 1)
        model.undo()
        #expect(model.currentIndex == 0)
        #expect(model.mainAction == .log(number: 3))
        #expect(try world.stored().doneSetCount == 2)
    }

    // MARK: The order follows what is logged

    @Test("An exercise that is logged early moves ahead of the skipped ones; no number and no reason changes; undo puts it back")
    func loggedEarly() throws {
        let world = try World(topped: true)
        defer { world.scratch.remove() }
        let model = world.model()
        let before = model.entries, third = before[2]
        func reasons() -> [UUID: String?] {
            Dictionary(uniqueKeysWithValues: model.entries.map { ($0.id, WorkoutWords.reason($0, exercise: model.exercise($0))) })
        }
        func numbers(_ entries: [WorkoutExerciseRecord]) -> [UUID: [Double?]] {
            Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0.orderedSets.map(\.weightKg)) })
        }
        let said = reasons()
        model.go(to: third.id)
        world.pass(1)
        #expect(try world.stored().orderedExercises == before, "Only looking changes nothing")
        #expect(model.lastMove == nil)

        model.pressMain()
        #expect(model.entryID == third.id && model.currentIndex == 0)
        let moved: [UUID] = [third.id, before[0].id, before[1].id] + before[3...].map(\.id)
        #expect(model.entries.map(\.id) == moved)
        #expect(model.lastMove?.movedIDs == [third.id] && model.lastMove?.skippedIDs == [before[0].id, before[1].id])
        #expect(model.nextEntry?.id == before[0].id)
        #expect(numbers(model.entries) == numbers(before))
        #expect(reasons() == said)
        #expect(model.mainAction == .log(number: 2))
        let plan = try #require(try world.services.plans.planDay(id: SeedData.PlanID.upperA))
        #expect(plan.orderedItems.map(\.exerciseID) == before.map(\.exerciseID))

        // The app was closed: the order, the place and Undo are there again.
        let again = world.model()
        #expect(again.entryID == third.id && again.currentIndex == 0)
        #expect(again.lastMove == nil)
        world.pass(1)
        again.answer(2)
        again.undo()
        #expect(again.currentIndex == 0, "Only the answer was taken back")
        again.undo()
        #expect(again.entries.map(\.id) == before.map(\.id))
        #expect(again.entryID == third.id && again.currentIndex == 2)
        #expect(again.mainAction == .log(number: 1))
        #expect(numbers(again.entries) == numbers(before))
        #expect(again.entries.map(\.suggestion) == before.map(\.suggestion))
    }

    @Test("After an exercise that was logged early comes the skipped one: on the screen, on the Lock Screen and in the saved workout")
    func skippedOneComesNext() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        let before = model.entries
        model.go(to: before[2].id)
        world.pass(1)
        for number in 1...3 {
            model.pressMain()
            #expect(model.lastMove == nil || number == 1)
            let rest = try #require(world.services.restTimer.state)
            let next = try #require(RestTimerNextSet.make(for: rest, services: world.services))
            #expect(next.exerciseName == model.exercise(number < 3 ? before[2] : before[0])?.name)
            #expect(next.number == (number < 3 ? number + 1 : 1))
            world.pass(1)
        }
        await model.waitForSlide()
        #expect(model.entryID == before[0].id && model.currentIndex == 1)
        #expect(WorkoutLogic.firstOpenEntry(in: try world.stored())?.id == before[0].id)
        world.pass(3)
        model.pressMain()
        #expect(model.lastMove == nil, "Nothing was skipped in front of it any more")

        model.finish()
        let done = try world.stored()
        #expect(done.isDone)
        #expect(done.orderedExercises.map(\.exerciseID) == [before[2].exerciseID, before[0].exerciseID])
        #expect(try world.services.workouts.history().first?.orderedExercises.map(\.id) == [before[2].id, before[0].id])
    }

    // MARK: Force quit

    @Test("The app is closed after every single step: exercise, question, rest and undo are all there again")
    func forceQuit() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        world.model().pressMain()
        world.pass(3)

        var model = world.model()
        #expect(model.line == .question(name: nil))
        #expect(world.services.restTimer.state?.isRunning(at: world.time.date) == true)
        model.answer(1)

        model = world.model()
        #expect(model.question == nil && model.canUndo)
        model.pressMain()
        world.pass(1)
        model.pressMain()
        world.pass(1)
        await model.waitForSlide()

        // Closed on the second exercise, with the question of the first one open.
        model = world.model()
        #expect(model.currentIndex == 1)
        #expect(model.line == .question(name: "Chest Press Machine"))
        model.undo()
        #expect(model.currentIndex == 0)
        #expect(try world.stored().doneSetCount == 2)
        #expect(try world.set(0, 0).rir == 1)
    }

    @Test("Numbers that are being typed are kept when the app goes away; the cross brings the old ones back")
    func typingInBackground() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill(weight: 40)
        let model = world.model()
        model.openKeypad(.weight)
        model.typed("5", in: .weight)
        model.typed("52", in: .weight)
        model.keepTypedInBackground()
        #expect(world.model().currentSet?.weightKg == 52)
        #expect(try world.set(0, 2).weightKg == 52)
        model.cancelTyping()
        #expect(try world.stored().orderedExercises[0].sets.allSatisfy { $0.weightKg == 40 })
    }

    // MARK: Numbers

    @Test("A new weight is for this set and the open ones after it with the same weight")
    func weightForTheRest() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill(weight: 40)
        let model = world.model()
        model.pressMain()
        world.pass(1)
        let step = WorkoutLogic.displayStep(stepKg: try #require(model.currentEntry).stepKg, unit: .kg)
        model.step(.weight, by: 1)
        model.step(.reps, by: -1)
        #expect(try world.set(0, 0).weightKg == 40)
        #expect(try world.set(0, 1).weightKg == 40 + step)
        #expect(try world.set(0, 2).weightKg == 40 + step)
        #expect(try world.set(0, 1).reps == 9)
        #expect(try world.set(0, 2).reps == 10)
    }

    @Test("Change a set: nothing is written before Save; Save changes the open sets too, or only this one")
    func changeSet() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill(weight: 40)
        let model = world.model()
        model.pressMain()
        world.pass(1)
        let first = try world.set(0, 0)
        model.choose(first.id)
        model.openKeypad(.weight)
        model.typed("5", in: .weight)
        model.typed("50", in: .weight)
        model.finishTyping()
        #expect(model.changeFollowers == [2, 3])
        #expect(try world.set(0, 0).weightKg == 40)
        model.cancelChange()
        #expect(try world.set(0, 0) == first)

        model.choose(first.id)
        model.editChange { $0.weightKg = 50; $0.rir = 1.5 }
        model.saveChange()
        #expect(model.changing == nil)
        #expect(try world.set(0, 0).weightKg == 50 && world.set(0, 0).rir == 1.5)
        #expect(try world.set(0, 1).weightKg == 50)
        model.undo()
        #expect(try world.set(0, 0).weightKg == 40)

        model.choose(first.id)
        model.editChange { $0.weightKg = 60 }
        model.changeOnlyThisOne()
        #expect(model.changeFollowers == [])
        model.saveChange()
        #expect(try world.set(0, 0).weightKg == 60 && world.set(0, 1).weightKg != 60)
    }

    @Test("A double tap on Save, the cross or Not done of a changed set never logs the next one")
    func changeLock() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        world.pass(5)
        let first = try world.set(0, 0).id
        for close in [{ model.saveChange() }, { model.cancelChange() }, { model.editChange { $0.reps = 8 }; model.saveChange() }] as [@MainActor () -> Void] {
            model.choose(first)
            #expect(model.changing != nil)
            close()
            model.pressMain()
            #expect(try world.stored().doneSetCount == 1)
            world.pass(1)
        }
        model.choose(first)
        model.reopen(first)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 0)
        world.pass(1)
        model.pressMain()
        #expect(try world.stored().doneSetCount == 1, "After the lock the button works again")
    }

    @Test("The cross of the keypad brings the numbers of a changed set back, also after the app was away")
    func changeKeypadCross() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        world.pass(1)
        model.choose(try world.set(0, 0).id)
        model.openKeypad(.weight)
        model.typed("9", in: .weight)
        model.keepTypedInBackground()
        #expect(model.changing?.draft.weightKg == 9)
        model.cancelTyping()
        #expect(model.changing?.draft.weightKg == 40)
    }

    // MARK: Why and offers

    @Test("Sentence and offer follow what the sets hold: two go up by themselves, the third is offered, moving it keeps it an offer")
    func offers() throws {
        let world = try World(topped: true)
        defer { world.scratch.remove() }
        let model = world.model()
        let entries = model.entries
        #expect(entries.allSatisfy { $0.suggestion?.isIncrease == true })
        let first = try #require(entries[0].suggestion?.weightKg), third = try #require(entries[2].suggestion?.weightKg)
        #expect(entries[0].workingSets.allSatisfy { $0.weightKg == first })
        #expect(model.offer == nil)

        model.go(to: entries[2].id)
        #expect(model.offer == .goUp(third))
        #expect(model.reason == WorkoutWords.reason(entries[2], exercise: model.currentExercise))
        model.take(.goUp(third))
        #expect(model.offer == .back(weightKg: 40, reps: entries[2].repMax))
        model.take(.back(weightKg: 40, reps: entries[2].repMax))
        #expect(model.offer == .goUp(third))

        // To the top: it is one of the first two now, but its sets still have the old weight.
        model.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        let moved = try #require(model.currentEntry)
        #expect(moved.suggestion?.exceedsRecommendedIncreases == false)
        #expect(moved.workingSets.allSatisfy { $0.weightKg == 40 })
        #expect(model.offer == .goUp(third))
        let offered = model.reason
        model.take(.goUp(third))
        #expect(model.currentEntry?.workingSets.allSatisfy { $0.weightKg == third } == true)
        #expect(model.reason != offered)
        #expect(model.offer == .back(weightKg: 40, reps: moved.repMax))
    }

    @Test("Back to normal offers the increase again")
    func backToNormal() throws {
        let world = try World(topped: true)
        defer { world.scratch.remove() }
        let model = world.model()
        let weight = try #require(model.currentEntry?.suggestion?.weightKg)
        model.setEasyDay(true)
        #expect(model.currentEntry?.workingSets.allSatisfy { $0.weightKg == 40 } == true)
        model.setEasyDay(false)
        #expect(model.offer == .goUp(weight))
        model.take(.goUp(weight))
        #expect(model.currentEntry?.workingSets.allSatisfy { $0.weightKg == weight } == true)
    }

    @Test("An emptied seat stays empty")
    func seat() throws {
        let world = try World()
        defer { world.scratch.remove() }
        let model = world.model()
        let entry = try #require(model.currentEntry)
        try world.services.exercises.update(entry.exerciseID) { $0.machineSetting = "4" }
        model.setSeat("4", of: entry.id)
        #expect(model.currentEntry.flatMap(model.seat) != nil)
        model.setSeat("", of: entry.id)
        model.load()
        #expect(model.currentEntry.flatMap(model.seat) == nil)
        #expect(try world.services.exercises.exercise(id: entry.exerciseID)?.machineSetting == nil)
    }

    @Test("A set that is not done again and a deleted one stay readable and can be taken back")
    func reopenAndDelete() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        world.pass(1)
        let id = try world.set(0, 0).id
        model.reopen(id)
        #expect(model.line == .result(WorkoutWords.reopened(number: 1), isDone: false))
        #expect(model.mainAction == .log(number: 1))
        model.undo()
        #expect(try world.set(0, 0).isDone)
        model.delete(id)
        #expect(try world.stored().orderedExercises[0].sets.count == 2)
        #expect(model.line == .result(WorkoutWords.deleted(number: 1), isDone: false))
        model.undo()
        #expect(try world.set(0, 0).id == id)
    }

    @Test("A warm-up comes first, has no question and is not counted")
    func warmup() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        #expect(model.canAddWarmup)
        model.addWarmup()
        #expect(model.countedSets.all == 17)
        #expect(model.mainAction != .log(number: 1))
        model.step(.weight, by: 1)
        #expect(try world.set(0, 1).weightKg == 40, "The other sets keep their weight")
        if model.currentSet?.reps == nil { model.step(.reps, by: 1) }
        #expect(model.mainAction == .log(number: nil))
        model.pressMain()
        #expect(model.question == nil)
        #expect(model.countedSets.done == 0)
        #expect(model.mainAction == .log(number: 1))
    }

    // MARK: The workout

    @Test("Swap keeps the plan, leave out goes to the next exercise, and both keep what was done")
    func exercises() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        let entry = try #require(model.entryID)
        let other = try #require(world.services.workouts.swapCandidates(forExercise: entry, in: world.workoutID).first)
        model.swap(entry, with: other.id)
        #expect(model.currentExercise?.id == other.id)
        #expect(model.currentIndex == 0)
        let plan = try #require(try world.services.plans.planDay(id: SeedData.PlanID.upperA))
        #expect(!plan.items.contains { $0.exerciseID == other.id })

        let second = model.entries[1].id
        model.leaveOut(try #require(model.entryID))
        #expect(model.entryID == second)
        model.move(second, up: false)
        #expect(model.currentIndex == 1)
    }

    @Test("End asks while sets are open, saves only what is ticked, and says what was done")
    func finish() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.end()
        #expect(model.sheet == .end && !model.hasSomethingToSave)
        model.sheet = nil
        model.pressMain()
        world.pass(600)
        model.end()
        #expect(model.sheet == .end && model.hasSomethingToSave)
        model.finish()
        let finished = try #require(model.finished)
        #expect(finished.setCount == 1 && finished.minutes == 10 && finished.volumeKg == 400)
        #expect(finished.workout.unansweredSets.count == 1)
        #expect(finished.workout.exercises.count == 1)
        #expect(try world.stored().isDone)
        #expect(world.services.restTimer.state == nil)
        #expect(world.model().finished != nil, "Opened again, it shows the end")
    }

    @Test("A forgotten workout ends with its last set, one that was just trained ends now")
    func forgotten() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        world.pass(600)
        model.pressMain()
        let last = world.time.date
        world.pass(20 * 3_600)
        model.finish()
        #expect(try world.stored().endedAt == last)
        #expect(model.finished?.minutes == 10)

        let other = try World()
        defer { other.scratch.remove() }
        try other.fill()
        let second = other.model()
        second.pressMain()
        other.pass(3_600)
        second.finish()
        #expect(try other.stored().endedAt == other.time.date)
    }

    @Test("With only a warm-up there is something to save, and nothing is counted")
    func warmupOnly() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.addWarmup()
        model.step(.weight, by: 1)
        if model.currentSet?.reps == nil { model.step(.reps, by: 1) }
        model.pressMain()
        #expect(model.hasSomethingToSave && model.hasDoneWarmup)
        #expect(model.countedSets.done == 0)
        model.finish()
        #expect(model.finished?.setCount == 0)
        #expect(try world.stored().isDone)
    }

    @Test("Everything done: the button finishes without a question")
    func allDone() async throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        for _ in 0..<17 {
            model.pressMain()
            await model.waitForSlide()
            world.pass(3)
            model.answer(2)
        }
        #expect(model.isAllDone)
        #expect(model.mainAction == .finish)
        #expect(world.services.restTimer.state == nil, "Nothing is left to rest for")
        model.pressMain()
        #expect(model.finished?.setCount == 17)
        #expect(model.sheet == nil)
    }

    @Test("A discarded workout is gone, and Undo brings it back")
    func discard() throws {
        let world = try World()
        defer { world.scratch.remove() }
        try world.fill()
        let model = world.model()
        model.pressMain()
        model.discard()
        #expect(model.phase == .gone)
        #expect(world.services.restTimer.state == nil)
        #expect(try world.services.workouts.workout(id: world.workoutID) == nil)
        _ = try world.services.undo.performUndo(now: world.time.date)
        #expect(try world.stored().doneSetCount == 1)
        // The open question and the undo steps came back with it.
        let again = world.model()
        #expect(again.question != nil)
        again.undo()
        #expect(try world.stored().doneSetCount == 0)
    }

    // MARK: Screen on

    @Test("The display stays on until nobody touches it for the limit, and never after the workout is closed")
    func screenAwake() async throws {
        var states: [Bool] = []
        let awake = ScreenAwake(limit: 0.05) { states.append($0) }
        awake.touched()
        #expect(states.isEmpty, "Without a workout on screen a touch does nothing")
        awake.start()
        #expect(states == [true])
        try await Task.sleep(for: .seconds(0.3))
        #expect(states == [true, false])
        awake.touched()
        #expect(states.last == true)
        awake.stop()
        #expect(states.last == false)
        awake.touched()
        #expect(states.last == false)
        #expect(ScreenAwake.restAfter == 600)
    }
}

/// The sentences of the workout in both languages.
@MainActor
@Suite("Workout words")
struct WorkoutWordsTests {
    private func plain(_ text: String) -> String { text.replacing("\u{00A0}", with: " ").filter { !"\u{2066}\u{2067}\u{2068}\u{2069}\u{200E}\u{200F}".contains($0) } }

    @Test("Results, answers and followers read as in the design")
    func sentences() {
        #expect(plain(WorkoutWords.result(weightKg: 45, reps: 11, unit: .kg, language: .english)) == "45 kg × 11")
        #expect(plain(WorkoutWords.result(weightKg: 45, reps: 11, unit: .kg, language: .hebrew)) == "45 ק״ג × 11")
        // Read from the right in Hebrew, also when the weight is not known.
        #expect(WorkoutWords.result(weightKg: 45, reps: 11, unit: .kg, language: .hebrew).first == "\u{2067}")
        #expect(WorkoutWords.result(weightKg: 45, reps: 11, unit: .kg, language: .english).first == "\u{2066}")
        #expect(plain(WorkoutWords.result(weightKg: nil, reps: nil, unit: .kg, language: .english)) == "– × –")
        #expect(plain(WorkoutWords.result(weightKg: 0, reps: 12, isBodyweight: true, unit: .kg, language: .english)) == "12 reps")
        let set = SetRecord(order: 0, type: .working, weightKg: 25, reps: 8, updatedAt: .now)
        let assisted = ProgressSamples.exercise(2, name: "Assisted Pull-up", muscleGroup: .back, equipment: .machine, loadType: .assistance, step: 5)
        #expect(plain(WorkoutWords.result(of: set, exercise: assisted, unit: .kg, language: .english)) == "25 kg of help × 8")
        #expect(WorkoutWords.answer(nil, language: .english) == nil)
        #expect(WorkoutWords.answer(0, language: .english) == "no more possible")
        #expect(WorkoutWords.answer(1.5, language: .english) == "1 or 2 more possible")
        #expect(plain(WorkoutWords.answer(4, language: .hebrew) ?? "") == "היו עוד 4+ חזרות")
        #expect(plain(WorkoutWords.followers([2, 3], weightKg: 50, unit: .kg, language: .english) ?? "") == "Sets 2 and 3 change to 50 kg too.")
        #expect(WorkoutWords.followers([], weightKg: 50, unit: .kg) == nil)
        #expect(plain(WorkoutWords.takers([2, 3], language: .hebrew) ?? "") == "גם סטים 2 ו-3 יקבלו את המשקל הזה.")
        #expect(WorkoutWords.numberList([2, 3, 4], language: .english) == "2, 3 and 4")
        #expect(plain(WorkoutWords.finished(sets: 17, minutes: 48, volumeKg: 6_123, unit: .kg, language: .english)) == "17 sets in 48 minutes, 6,123 kg lifted.")
        // Hebrew: a hyphen before digits, none before a word.
        #expect(plain(WorkoutWords.finished(sets: 17, minutes: 48, volumeKg: 0, unit: .kg, language: .hebrew)).contains("ב-48 דקות"))
        #expect(plain(WorkoutWords.finished(sets: 17, minutes: 1, volumeKg: 0, unit: .kg, language: .hebrew)).contains(" בדקה אחת"))
        #expect(plain(WorkoutWords.finished(sets: 1, minutes: 1, volumeKg: 0, unit: .kg, language: .english)) == "1 set in 1 minute.")
        #expect(WorkoutWords.unitLine(.kg, load: .perHand, language: .english) == "kg in each hand")
    }

    @Test("The reason for a weight is one short sentence")
    func reason() {
        var entry = WorkoutExerciseRecord(
            exerciseID: UUID(), order: 0, plannedSets: 3, repMin: 10, repMax: 12, restSeconds: 90, stepKg: 2.5, isFromPlan: true, sets: [], updatedAt: .now
        )
        #expect(WorkoutWords.reason(entry, exercise: nil) == nil)
        entry.suggestion = Suggestion(kind: .firstTime, reason: .noHistory)
        #expect(plain(WorkoutWords.reason(entry, exercise: nil, language: .english) ?? "") == "First time: start light, aim for 10–12.")
        entry.suggestion = Suggestion(kind: .hold, weightKg: 45, reason: .missingRIR(missing: 1, sets: 3))
        #expect(plain(WorkoutWords.reason(entry, exercise: nil, otherWorkout: "Upper B", language: .english) ?? "")
            == "One set has no answer. Same weight. Last time in Upper B.")
    }
}
