import Foundation
import Testing
@testable import LiftCore

private typealias Kit = ProgressionKit
private typealias S = SessionKit

/// The numbers of the next set (docs/DESIGN.md 5.1, 5.6, 5.7).
@Suite("Session: entering weight and reps, warm-up first, offers taken and withdrawn")
struct SetEntryTests {
    private let later = S.now.addingTimeInterval(60)
    private var history: [WorkoutRecord] { [S.chestHistory(day: -7, weight: 40, reps: [12, 11, 10])] }

    private func chest(_ workout: WorkoutRecord) -> WorkoutExerciseRecord { S.entry(S.chestPress, in: workout) }

    @Test func aWeightGoesToEveryOpenNormalSet() {
        var workout = S.start(S.chestDay, history: history)
        let sets = chest(workout).orderedSets
        workout = WorkoutEditor.markSetDone(sets[0].id, in: workout, now: later).workout
        // Typed on set 3: set 2 takes it too, set 1 is done and keeps its own.
        #expect(WorkoutEditor.setsTaking(weightKg: 45, from: sets[2].id, in: workout).map(\.id) == [sets[1].id])
        workout = WorkoutEditor.enterWeight(45, forSet: sets[2].id, in: workout, now: later)
        #expect(chest(workout).orderedSets.map(\.weightKg) == [40, 45, 45])
        #expect(chest(workout).orderedSets.map(\.reps) == [12, 11, 10])
    }

    @Test func aWarmUpGoesFirstAndKeepsItsWeight() throws {
        var past = history
        past[0].exercises[0].sets.insert(
            SetRecord(id: UUID(), order: -1, type: .warmup, weightKg: 20, reps: 12, rir: nil, completedAt: past[0].startedAt, updatedAt: past[0].startedAt), at: 0
        )
        // Started without that history: no warm-up is prefilled.
        var workout = S.start(S.chestDay, history: history)
        let first = try #require(WorkoutEditor.addWarmup(toExercise: chest(workout).id, in: workout, history: past, now: later))
        #expect(chest(first.workout).orderedSets.map(\.type) == [.warmup, .working, .working, .working])
        #expect(chest(first.workout).orderedSets.first?.id == first.setID)
        #expect(chest(first.workout).orderedSets.first?.weightKg == 20)
        #expect(chest(first.workout).orderedSets.map(\.order) == [0, 1, 2, 3])
        #expect(first.workout.countedSetCount == 3)

        workout = WorkoutEditor.enterWeight(25, forSet: first.setID, in: first.workout, now: later)
        #expect(chest(workout).orderedSets.map(\.weightKg) == [25, 40, 40, 40])
        // The next one stands behind it, with its numbers.
        let second = try #require(WorkoutEditor.addWarmup(toExercise: chest(workout).id, in: workout, history: past, now: later))
        #expect(chest(second.workout).orderedSets.map(\.weightKg) == [25, 25, 40, 40, 40])
        #expect(chest(second.workout).orderedSets[1].id == second.setID)

        let done = WorkoutEditor.markSetDone(first.setID, in: second.workout, now: later).workout
        #expect(done.countedDoneSetCount == 0)
        #expect(done.doneSetCount == 1)
    }

    @Test func aWarmUpWithoutAnyBeforeIsBlankWithTheLowestReps() throws {
        let workout = S.start(S.chestDay, history: history)
        let result = try #require(WorkoutEditor.addWarmup(toExercise: chest(workout).id, in: workout, history: history, now: later))
        #expect(chest(result.workout).orderedSets.first?.weightKg == nil)
        #expect(chest(result.workout).orderedSets.first?.reps == 10)
    }

    @Test func theFirstTimeHasTheLowestRepsAlsoAfterTakingItEasy() {
        var workout = S.start(S.chestDay)
        #expect(S.values(chest(workout)) == Array(repeating: SetValues(nil, 10), count: 3))
        workout = WorkoutEditor.setNotFeelingWell(true, in: workout, exercises: S.library, history: [], now: later)
        #expect(S.values(chest(workout)) == Array(repeating: SetValues(nil, 10), count: 3))
    }

    @Test func aThirdIncreaseCanBeTakenAndWithdrawn() throws {
        var workout = S.start(S.increaseDay, history: S.increaseHistory)
        let third = S.entry(S.latPulldown, in: workout)
        #expect(third.suggestion?.exceedsRecommendedIncreases == true)
        #expect(S.values(third) == [SetValues(50, 10), SetValues(50, 10)])
        #expect(WorkoutEditor.withdrawOffer(forExercise: third.id, in: workout, history: S.increaseHistory, now: later) == workout)
        workout = WorkoutEditor.applySuggestion(toExercise: third.id, in: workout, now: later)
        #expect(S.values(S.entry(S.latPulldown, in: workout)) == [SetValues(52.5, 8), SetValues(52.5, 8)])
        let back = WorkoutEditor.withdrawOffer(forExercise: third.id, in: workout, history: S.increaseHistory, now: later)
        #expect(S.values(S.entry(S.latPulldown, in: back)) == [SetValues(50, 10), SetValues(50, 10)])
        #expect(S.entry(S.latPulldown, in: back).suggestionAccepted == nil)
        // Not once a set is done.
        let logged = WorkoutEditor.markSetDone(third.orderedSets[0].id, in: workout, now: later).workout
        #expect(WorkoutEditor.withdrawOffer(forExercise: third.id, in: logged, history: S.increaseHistory, now: later) == logged)
    }

    @Test func savingAChangedWeightTakesTheOpenSetsAlongInOneStep() throws {
        let workout = S.start(S.chestDay, history: history)
        let sets = chest(workout).orderedSets
        let ready = LoggedWorkout(workout: workout, log: WorkoutLog())
        let logged = WorkoutEditor.logSet(sets[0].id, in: ready, rest: nil, now: later).logged
        let changed = WorkoutEditor.changeLoggedSetAndFollowers(sets[0].id, in: logged, rest: nil, now: later) { $0.weightKg = 50 }
        #expect(chest(changed.workout).orderedSets.map(\.weightKg) == [50, 50, 50])
        #expect(changed.log.steps.count == 2)

        // The steps survive a restart.
        let data = try JSONEncoder().encode(changed.log)
        let restored = LoggedWorkout(workout: changed.workout, log: try JSONDecoder().decode(WorkoutLog.self, from: data))
        let undone = try #require(WorkoutEditor.undoLastStep(in: restored, now: later))
        #expect(chest(undone.logged.workout).orderedSets.map(\.weightKg) == [40, 40, 40])
        #expect(undone.logged.log.questionSetID == sets[0].id)

        // Only the reps changed: nothing follows.
        let reps = WorkoutEditor.changeLoggedSetAndFollowers(sets[0].id, in: logged, rest: nil, now: later) { $0.reps = 9 }
        #expect(chest(reps.workout).orderedSets.map(\.weightKg) == [40, 40, 40])
    }

    @Test func aBodyweightSetIsSavedAsAKnownZero() {
        let workout = S.start(S.chestDay)
        let setID = chest(workout).orderedSets[0].id
        let ready = LoggedWorkout(workout: workout, log: WorkoutLog())
        let logged = WorkoutEditor.logSet(setID, in: ready, rest: nil, isBodyweight: true, now: later).logged
        #expect(chest(logged.workout).orderedSets.map(\.weightKg) == [0, nil, nil])
        #expect(WorkoutEditor.undoLastStep(in: logged, now: later)?.logged.workout.exercises[0].sets[0].weightKg == nil)
    }

    @Test func theSuggestedIncreaseIsOneStepOfTheStepper() {
        // 185 lb and one step is 190 lb, whichever way it is reached.
        for unit in WeightUnit.allCases {
            var target = Kit.target()
            target.unit = unit
            let start = Units.kilograms(fromDisplayValue: 185, in: unit)
            let suggested = Kit.suggest([Kit.simple(day: -7, weight: start, reps: [12, 12, 12])], target: target).weightKg ?? 0
            let stepped = 185 + WeightSteps.displayStep(stepKg: target.stepKg, unit: unit)
            #expect(Units.displayValue(kilograms: suggested, in: unit) == stepped)
        }
    }
}
