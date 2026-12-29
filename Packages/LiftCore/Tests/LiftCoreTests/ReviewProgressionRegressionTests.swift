import Foundation
import Testing
@testable import LiftCore

/// Regression tests for the findings of the first LiftCore review (progression, session prefill,
/// history). Each test failed before its fix.
@Suite("Review regressions: progression and session")
struct ReviewProgressionRegressionTests {
    typealias K = ProgressionKit

    // MARK: Rule 7

    @Test("rule 7: the third increase of a workout is not prefilled")
    func thirdIncreaseIsNotPrefilled() {
        let workout = SessionKit.start(SessionKit.increaseDay, history: SessionKit.increaseHistory)
        #expect(workout.exercises[2].suggestion?.exceedsRecommendedIncreases == true)
        #expect(SessionKit.values(workout.exercises[2]) == [SetValues(50, 10), SetValues(50, 10)])
    }

    // MARK: Not feeling well

    @Test("not feeling well hides increases even when the library is incomplete")
    func notFeelingWellHidesIncreasesEvenWhenTheLibraryIsIncomplete() {
        let past = SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])
        let workout = SessionKit.start(SessionKit.chestDay, history: [past])
        #expect(workout.exercises[0].suggestion?.kind == .increase)
        let on = WorkoutEditor.setNotFeelingWell(true, in: workout, exercises: [], history: [past], now: SessionKit.later)
        #expect(on.notFeelingWell)
        #expect(on.exercises[0].suggestion?.kind != .increase)
    }

    @Test("toggling not feeling well on and off in a repeated workout changes nothing")
    func togglingNotFeelingWellOnAndOffInARepeatedWorkoutChangesNothing() {
        let past = SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])
        let ids = SessionKit.IDs()
        let repeated = WorkoutBuilder.repeatWorkout(
            past: past, exercises: SessionKit.library, history: [past], now: SessionKit.now, idGenerator: ids.next
        )
        let before = SessionKit.values(repeated.exercises[0])
        let on = WorkoutEditor.setNotFeelingWell(true, in: repeated, exercises: SessionKit.library, history: [past], now: SessionKit.later)
        let off = WorkoutEditor.setNotFeelingWell(false, in: on, exercises: SessionKit.library, history: [past], now: SessionKit.evenLater)
        #expect(SessionKit.values(off.exercises[0]) == before)
    }

    @Test("a set the lifter changed is never touched by the switch")
    func aSetTheLifterChangedIsNeverTouchedByTheSwitch() {
        let past = SessionKit.chestHistory(day: -7, weight: 40, reps: [12, 12, 12])
        var workout = SessionKit.start(SessionKit.chestDay, history: [past])
        let setID = workout.exercises[0].orderedSets[0].id
        workout = WorkoutEditor.updateSet(setID, in: workout, now: SessionKit.later) { $0.weightKg = 40; $0.reps = 12 }
        let on = WorkoutEditor.setNotFeelingWell(true, in: workout, exercises: SessionKit.library, history: [past], now: SessionKit.later)
        let off = WorkoutEditor.setNotFeelingWell(false, in: on, exercises: SessionKit.library, history: [past], now: SessionKit.evenLater)
        #expect(SessionKit.values(off.exercises[0])[0] == SetValues(40, 12))
    }

    // MARK: Engine

    @Test("rules 2 and 4: a low RIR on a lighter working set keeps the weight")
    func lowRIROnALighterWorkingSetKeepsTheWeight() {
        let sets = K.sets(40, [12, 12, 12], rir: 3) + [K.set(37.5, 12, rir: 0)]
        let history = [K.workout(day: -7, [K.entry(K.chestPress, sets)])]
        #expect(K.suggest(history).kind == .hold)
    }

    @Test("the volume of a session without weights is unknown, not 0")
    func volumeOfASessionWithoutWeightsIsUnknown() throws {
        let workout = K.workout(day: -1, [K.entry(K.chestPress, [K.set(nil, 12), K.set(nil, 12)])])
        let point = try #require(History.series(of: K.chestPress, loadType: .total, in: [workout]).first)
        #expect(point.topWeightKg == nil)
        #expect(point.volumeKg == nil)
    }

    @Test("rule 5: a NaN RIR is a missing RIR")
    func nanRIRIsMissing() {
        let sets = [K.set(40, 12, rir: 3), K.set(40, 12, rir: 3), K.set(40, 12, rir: .nan)]
        #expect(K.suggest([K.workout(day: -7, [K.entry(K.chestPress, sets)])]).kind == .hold)
    }

    @Test("a suggested weight is always finite")
    func suggestedWeightIsFinite() {
        let s = K.suggest([K.simple(day: -7, weight: Double.greatestFiniteMagnitude, reps: [12, 12, 12])])
        #expect(s.weightKg?.isFinite ?? true)
    }

    @Test("deloadWeight with a tiny step is fast", .timeLimit(.minutes(1)))
    func deloadWeightWithATinyStepIsFast() {
        let elapsed = ContinuousClock().measure {
            _ = ProgressionEngine.deloadWeight(from: 0.0004, stepKg: 1e-13, loadType: .total)
        }
        #expect(elapsed < .milliseconds(50))
    }
}
