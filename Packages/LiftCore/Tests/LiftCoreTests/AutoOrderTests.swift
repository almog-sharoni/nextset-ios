import Foundation
import Testing
@testable import LiftCore

/// The first set of an exercise moves it ahead of the exercises nobody has started (WorkoutLog.swift).
@Suite("Session: the order follows what is logged")
struct AutoOrderTests {
    private typealias F = RestFixtures

    /// Exercises 1, 2, 3 … with two sets each; `groups` are supersets by exercise number.
    private func start(_ count: Int = 5, groups: [Int: Int] = [:], types: [SetType] = [.working, .working]) -> LoggedWorkout {
        LoggedWorkout(
            workout: F.workout((1...count).map { F.exercise($0, rest: 90, group: groups[$0], order: $0 - 1, types: types) }),
            log: WorkoutLog()
        )
    }

    private func order(_ logged: LoggedWorkout) -> [Int] {
        logged.workout.orderedExercises.map { entry in (1...9).first { F.exerciseID($0) == entry.id } ?? 0 }
    }

    private func log(_ exercise: Int, _ set: Int, _ logged: LoggedWorkout, at seconds: Double = 60) -> LoggedWorkout {
        WorkoutEditor.logSet(F.setID(exercise, set), in: logged, rest: nil, now: Fixed.time(seconds)).logged
    }

    private func log(_ exercise: Int, _ logged: LoggedWorkout) -> LoggedWorkout { log(exercise, 1, logged) }

    private func undo(_ logged: LoggedWorkout) throws -> (logged: LoggedWorkout, undone: WorkoutUndone) {
        try #require(WorkoutEditor.undoLastStep(in: logged, now: Fixed.time(900)))
    }

    private func move(_ exercise: Int, to index: Int, _ logged: LoggedWorkout) -> LoggedWorkout {
        LoggedWorkout(
            workout: WorkoutEditor.moveExercise(F.exerciseID(exercise), toIndex: index, in: logged.workout, now: Fixed.time(300)),
            log: logged.log
        )
    }

    // MARK: The move

    @Test func theFirstSetMovesTheExerciseAheadOfTheSkippedOnes() throws {
        let logged = log(3, start())
        #expect(order(logged) == [3, 1, 2, 4, 5])
        #expect(logged.workout.exercises.map(\.order).sorted() == [0, 1, 2, 3, 4])
        let step = try #require(logged.log.steps.last?.move)
        #expect(step.movedIDs == [F.exerciseID(3)])
        #expect(step.skippedIDs == [F.exerciseID(1), F.exerciseID(2)])
        // The next one that is started early goes behind the last started one, not to the top.
        let second = log(5, logged)
        #expect(order(second) == [3, 5, 1, 2, 4])
        #expect(second.log.steps.last?.move?.skippedIDs == [F.exerciseID(1), F.exerciseID(2), F.exerciseID(4)])
        // Back to a skipped one that has another skipped one in front, then to that one.
        let third = log(2, second)
        #expect(order(third) == [3, 5, 2, 1, 4])
        let fourth = log(1, third)
        #expect(order(fourth) == [3, 5, 2, 1, 4])
        #expect(fourth.log.steps.last?.move == nil)
    }

    @Test func aWarmUpCountsAsStarted() {
        let logged = log(3, start(types: [.warmup, .working]))
        #expect(order(logged) == [3, 1, 2, 4, 5])
        #expect(order(log(3, 2, logged)) == [3, 1, 2, 4, 5])
        #expect(log(3, 2, logged).log.steps.last?.move == nil)
    }

    @Test func theUsualOrderWritesNothingExtra() {
        var logged = start(3)
        for exercise in 1...3 {
            for set in 1...2 {
                let before = logged.workout
                logged = log(exercise, set, logged, at: Double(exercise * 100 + set))
                #expect(logged.workout == WorkoutEditor.markSetDone(
                    F.setID(exercise, set), in: before, now: Fixed.time(Double(exercise * 100 + set))
                ).workout, "Only the set changed")
                #expect(logged.log.steps.last?.move == nil)
            }
        }
        #expect(order(logged) == [1, 2, 3])
    }

    @Test func whatHasStartedNeverMovesByItself() {
        // Exercise 3 was started, then dragged to the end by hand.
        let dragged = move(3, to: 4, log(3, start()))
        #expect(order(dragged) == [1, 2, 4, 5, 3])
        #expect(order(log(3, 2, dragged)) == [1, 2, 4, 5, 3])
        // The first set of 4 passes 1 and 2, and never moves down behind 3.
        #expect(order(log(4, dragged)) == [4, 1, 2, 5, 3])
        #expect(order(log(1, dragged)) == [1, 2, 4, 5, 3])
        // An unstarted one in front of a started one, by hand: only what stands between is passed.
        let between = move(3, to: 1, log(3, start()))
        #expect(order(between) == [1, 3, 2, 4, 5])
        #expect(order(log(5, between)) == [1, 3, 5, 2, 4])
        #expect(order(log(2, between)) == [1, 3, 2, 4, 5])
    }

    @Test func notDoneAndDeleteLeaveTheOrder() {
        let logged = log(3, start())
        let reopened = WorkoutEditor.reopenSet(F.setID(3, 1), in: logged, rest: nil, now: Fixed.time(70))
        #expect(order(reopened) == [3, 1, 2, 4, 5])
        #expect(order(log(3, reopened)) == [3, 1, 2, 4, 5])
        #expect(order(WorkoutEditor.deleteSet(F.setID(3, 1), in: logged, rest: nil, now: Fixed.time(70))) == [3, 1, 2, 4, 5])
    }

    @Test func aFinishedWorkoutIsNotReordered() {
        var past = start()
        past.workout.status = .done
        past.workout.endedAt = Fixed.time(1_800)
        #expect(order(log(3, past)) == [1, 2, 3, 4, 5])
        #expect(order(LoggedWorkout(
            workout: WorkoutEditor.markSetDone(F.setID(3, 1), in: start().workout, now: Fixed.now).workout, log: WorkoutLog()
        )) == [1, 2, 3, 4, 5], "Only logging on the workout screen moves")
    }

    // MARK: Supersets

    @Test func aSupersetMovesAsAWholeAndKeepsTakingTurns() throws {
        let ready = start(groups: [3: 1, 4: 1])
        for first in [3, 4] {
            let logged = log(first, ready)
            #expect(order(logged) == [3, 4, 1, 2, 5])
            #expect(logged.log.steps.last?.move?.movedIDs == [F.exerciseID(3), F.exerciseID(4)])
            #expect(order(try undo(logged).logged) == [1, 2, 3, 4, 5])
        }
        let first = WorkoutEditor.logSet(F.setID(3, 1), in: ready, rest: nil, now: Fixed.time(60))
        #expect(first.restDecision == .continueSuperset(nextWorkoutExerciseID: F.exerciseID(4)))
        let second = WorkoutEditor.logSet(F.setID(4, 1), in: first.logged, rest: nil, now: Fixed.time(90))
        #expect(second.restDecision == .start(seconds: 90))
        #expect(second.logged.log.steps.last?.move == nil, "The superset has started")
        #expect(order(second.logged) == [3, 4, 1, 2, 5])
        // One exercise of it is not done yet: the next one still goes behind the whole superset.
        #expect(order(log(5, first.logged)) == [3, 4, 5, 1, 2])
        // A single exercise passes a superset as a whole.
        #expect(order(log(5, start(groups: [1: 1, 2: 1]))) == [5, 1, 2, 3, 4])
    }

    @Test func aSupersetWithSomethingInBetween() {
        let ready = start(groups: [2: 1, 4: 1])
        #expect(order(log(2, ready)) == [2, 4, 1, 3, 5])
        #expect(order(log(4, ready)) == [2, 4, 1, 3, 5])
        #expect(order(log(1, start(groups: [1: 1, 4: 1]))) == [1, 2, 3, 4, 5], "Nothing stands in front of it")
    }

    // MARK: Undo

    @Test func undoPutsTheOrderBackExactly() throws {
        let ready = move(4, to: 1, start())
        #expect(order(ready) == [1, 4, 2, 3, 5])
        let logged = log(3, ready)
        #expect(order(logged) == [3, 1, 4, 2, 5])
        let answered = WorkoutEditor.answerQuestion(2, in: logged, rest: nil, now: Fixed.time(70))
        // The app was closed in between.
        let data = try JSONEncoder().encode(answered.log)
        let restored = LoggedWorkout(workout: answered.workout, log: try JSONDecoder().decode(WorkoutLog.self, from: data))
        #expect(restored == answered)
        let answer = try undo(restored)
        #expect(order(answer.logged) == [3, 1, 4, 2, 5])
        #expect(!answer.undone.movedBack)
        let set = try undo(answer.logged)
        #expect(order(set.logged) == [1, 4, 2, 3, 5])
        #expect(set.undone.movedBack)
        #expect(set.logged.workout.exercises.map(\.order) == ready.workout.exercises.map(\.order))
        #expect(set.logged.workout.exercises.flatMap(\.sets).allSatisfy { !$0.isDone })
    }

    @Test func undoGoesBackMoveByMove() throws {
        var logged = log(2, log(5, log(3, start())))
        #expect(order(logged) == [3, 5, 2, 1, 4])
        for expected in [[3, 5, 1, 2, 4], [3, 1, 2, 4, 5], [1, 2, 3, 4, 5]] {
            logged = try undo(logged).logged
            #expect(order(logged) == expected)
        }
    }

    @Test func undoOfALaterSetLeavesTheOrder() throws {
        let undone = try undo(log(3, 2, log(3, start())))
        #expect(order(undone.logged) == [3, 1, 2, 4, 5])
        #expect(!undone.undone.movedBack)
    }

    @Test func anOrderMadeByHandSurvivesUndo() throws {
        let dragged = move(5, to: 1, log(3, start()))
        #expect(order(dragged) == [3, 5, 1, 2, 4])
        let undone = try undo(dragged)
        #expect(order(undone.logged) == [3, 5, 1, 2, 4], "The set is open again, the order made by hand stays")
        #expect(!undone.undone.movedBack)
        #expect(undone.logged.workout.exercises.flatMap(\.sets).allSatisfy { !$0.isDone })
        // Nothing is stuck: the next set that is logged puts its exercise first.
        #expect(order(log(1, undone.logged)) == [1, 3, 5, 2, 4])
        // Dragged and dragged back: nothing was changed.
        #expect(order(try undo(move(5, to: 4, dragged)).logged) == [1, 2, 3, 4, 5])
    }

    @Test func undoAfterAnExerciseWasTakenOutOrAdded() throws {
        var without = log(3, start())
        without.workout = WorkoutEditor.removeExercise(F.exerciseID(1), from: without.workout, now: Fixed.time(80))
        #expect(order(try undo(without).logged) == [2, 3, 4, 5])
        var added = log(3, start())
        added.workout = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.legPress), to: added.workout, history: [], now: Fixed.time(80)
        ).workout
        #expect(order(try undo(added).logged) == [1, 2, 3, 4, 5, 0])
        // Swapped: another list, so its order stands.
        var swapped = log(3, start())
        swapped.workout = try #require(WorkoutEditor.swapExercise(
            F.exerciseID(1), with: SessionKit.exercise(SessionKit.legPress), in: swapped.workout, history: [], now: Fixed.time(80)
        )).workout
        #expect(order(try undo(swapped).logged) == [3, 0, 2, 4, 5])
    }

    @Test func logsFromBeforeStillDecode() throws {
        let logged = log(1, start())
        let data = try JSONEncoder().encode(logged.log)
        #expect(!String(decoding: data, as: UTF8.self).contains("\"move\""), "The usual order adds nothing to the log")
        #expect(try JSONDecoder().decode(WorkoutLog.self, from: data) == logged.log)
        // A log without the field for a set that did move: the set comes back, the order stays.
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(log(3, start()).log)) as? [String: Any])
        var steps = try #require(json["steps"] as? [[String: Any]])
        #expect(steps[0].removeValue(forKey: "move") != nil)
        json["steps"] = steps
        let old = try JSONDecoder().decode(WorkoutLog.self, from: JSONSerialization.data(withJSONObject: json))
        let undone = try undo(LoggedWorkout(workout: log(3, start()).workout, log: old))
        #expect(order(undone.logged) == [3, 1, 2, 4, 5])
    }

    // MARK: Numbers and reasons

    /// Three exercises that all may go up: the first two do, the third is offered it.
    private func startWithThreeIncreases() -> (LoggedWorkout, history: [WorkoutRecord]) {
        let started = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        return (LoggedWorkout(workout: started, log: WorkoutLog()), SessionKit.increaseHistory)
    }

    private func values(_ workout: WorkoutRecord) -> [UUID: [SetValues]] {
        Dictionary(uniqueKeysWithValues: workout.exercises.map { ($0.id, SessionKit.values($0)) })
    }

    private func isBeyond(_ workout: WorkoutRecord) -> [UUID: Bool?] {
        Dictionary(uniqueKeysWithValues: workout.exercises.map { ($0.id, $0.suggestion?.exceedsRecommendedIncreases) })
    }

    @Test func theMoveChangesNoNumberAndNoReason() throws {
        let (ready, history) = startWithThreeIncreases()
        let third = ready.workout.orderedExercises[2]
        #expect(third.suggestion?.exceedsRecommendedIncreases == true)
        let logged = WorkoutEditor.logSet(third.sets[0].id, in: ready, rest: nil, now: SessionKit.later).logged
        #expect(logged.workout.orderedExercises[0].id == third.id)
        #expect(values(logged.workout) == values(ready.workout))
        #expect(isBeyond(logged.workout) == isBeyond(ready.workout), "It stayed at last time's weight: the two others still go up")
        #expect(logged.workout.exercises.map(\.suggestion) == ready.workout.exercises.map(\.suggestion))

        // Nor does something that is added or swapped later.
        let added = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.legPress), to: logged.workout, history: history, now: SessionKit.evenLater
        ).workout
        for entry in logged.workout.exercises {
            #expect(values(added)[entry.id] == SessionKit.values(entry))
            #expect(isBeyond(added)[entry.id] == entry.suggestion?.exceedsRecommendedIncreases)
        }
        let undone = try undo(logged).logged.workout
        #expect(undone.orderedExercises.map(\.id) == ready.workout.orderedExercises.map(\.id))
        #expect(undone.exercises.map(\.suggestion) == ready.workout.exercises.map(\.suggestion))
        #expect(values(undone) == values(ready.workout))
    }

    @Test func anIncreaseThatWasTakenCountsButLowersNobody() throws {
        let (ready, history) = startWithThreeIncreases()
        let entries = ready.workout.orderedExercises
        let taken = LoggedWorkout(
            workout: WorkoutEditor.applySuggestion(toExercise: entries[2].id, in: ready.workout, now: SessionKit.later), log: ready.log
        )
        let logged = WorkoutEditor.logSet(entries[2].sets[0].id, in: taken, rest: nil, now: SessionKit.later).logged
        #expect(logged.workout.orderedExercises.map(\.id) == [entries[2].id, entries[0].id, entries[1].id])
        #expect(values(logged.workout) == values(taken.workout))
        #expect(logged.workout.orderedExercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [true, false, true],
                "What was started keeps what it says; the second one that is left is the third step up now")
        // It holds the increase, so the screen says "a bit heavier" and offers nothing.
        #expect(logged.workout.orderedExercises.allSatisfy { $0.holdsIncrease(loadType: .total) })

        // Adding and swapping do not take the prefilled weight away.
        let added = WorkoutEditor.addExercise(
            SessionKit.exercise(SessionKit.legPress), to: logged.workout, history: history, now: SessionKit.evenLater
        ).workout
        for entry in logged.workout.exercises { #expect(values(added)[entry.id] == SessionKit.values(entry)) }
        let undone = try undo(logged).logged.workout
        #expect(undone.exercises.map(\.suggestion) == taken.workout.exercises.map(\.suggestion))
        #expect(values(undone) == values(taken.workout))
    }

    // MARK: What was really done

    @Test func theFinishedWorkoutKeepsTheOrderThatWasDone() throws {
        var logged = log(3, 1, start(3), at: 60)
        logged = log(1, 1, log(3, 2, logged, at: 120), at: 180)
        #expect(order(logged) == [3, 1, 2])
        let finished = WorkoutFinisher.finish(logged.workout, now: Fixed.time(900)).workout
        #expect(finished.orderedExercises.map(\.id) == [F.exerciseID(3), F.exerciseID(1)])
        let times = finished.orderedExercises.flatMap(\.doneSets).compactMap(\.completedAt)
        #expect(times == times.sorted())
    }

    @Test func walksAreNotTouched() {
        var ready = start()
        ready.workout.cardio = [CardioRecord(date: Fixed.now, type: "walk", minutes: 10, updatedAt: Fixed.now)]
        #expect(log(3, ready).workout.cardio == ready.workout.cardio)
    }
}
