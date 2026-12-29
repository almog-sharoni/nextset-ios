import Foundation
import Testing
@testable import LiftCore

@Suite("E1RM")
struct E1RMTests {
    @Test func oneRepIsTheWeightItself() {
        #expect(E1RM.estimate(weightKg: 100, reps: 1) == 100)
        #expect(E1RM.estimate(weightKg: 42.5, reps: 1) == 42.5)
    }

    @Test(arguments: [(100.0, 10, 133.33333333333334), (60.0, 5, 70.0), (40.0, 12, 56.0), (30.0, 15, 45.0),
                      (90.0, 2, 96.0), (42.5, 6, 51.0), (100.0, 3, 110.0)])
    func epleyFormula(weight: Double, reps: Int, expected: Double) {
        let estimate = E1RM.estimate(weightKg: weight, reps: reps)
        #expect(estimate != nil)
        #expect(abs((estimate ?? 0) - expected) < 1e-9)
        #expect(abs((estimate ?? 0) - weight * (1 + Double(reps) / 30)) < 1e-9)
    }

    @Test func fifteenRepsIsTheLastDefinedCount() {
        #expect(E1RM.maximumReps == 15)
        #expect(E1RM.estimate(weightKg: 40, reps: 15) != nil)
        #expect(E1RM.estimate(weightKg: 40, reps: 16) == nil)
        #expect(E1RM.estimate(weightKg: 40, reps: 30) == nil)
    }

    @Test(arguments: [0, -1, -10])
    func lessThanOneRepIsNotDefined(reps: Int) {
        #expect(E1RM.estimate(weightKg: 40, reps: reps) == nil)
    }

    @Test func assistanceHasNoEstimate() {
        for reps in [1, 5, 10, 15] {
            #expect(E1RM.estimate(weightKg: 30, reps: reps, loadType: .assistance) == nil)
        }
    }

    @Test(arguments: [LoadType.total, .perHand, .perLeg, .platesOnly])
    func everyOtherLoadTypeUsesTheLoggedWeight(loadType: LoadType) {
        #expect(abs((E1RM.estimate(weightKg: 60, reps: 5, loadType: loadType) ?? 0) - 70) < 1e-9)
    }

    @Test(arguments: [0.0, -5.0, Double.nan, Double.infinity])
    func aWeightThatIsNotPositiveAndFiniteHasNoEstimate(weight: Double) {
        #expect(E1RM.estimate(weightKg: weight, reps: 5) == nil)
        #expect(E1RM.estimate(weightKg: weight, reps: 1) == nil)
    }

    @Test func moreRepsOrMoreWeightGiveAHigherEstimate() {
        var previous = 0.0
        for reps in 1...15 {
            let estimate = E1RM.estimate(weightKg: 50, reps: reps) ?? 0
            #expect(estimate > previous)
            previous = estimate
        }
        #expect((E1RM.estimate(weightKg: 52.5, reps: 8) ?? 0) > (E1RM.estimate(weightKg: 50, reps: 8) ?? 0))
    }

    @Test func estimateForASet() {
        let set = ProgressionKit.set(60, 5)
        #expect(E1RM.estimate(for: set, loadType: .total) == E1RM.estimate(weightKg: 60, reps: 5))
        #expect(E1RM.estimate(for: set, loadType: .total) != nil)
        #expect(E1RM.estimate(for: set, loadType: .assistance) == nil)
        // The set's type and done state are not judged here.
        #expect(E1RM.estimate(for: ProgressionKit.set(60, 5, type: .warmup, done: false), loadType: .total)
            == E1RM.estimate(weightKg: 60, reps: 5))
    }

    @Test func aSetWithAMissingValueHasNoEstimate() {
        #expect(E1RM.estimate(for: ProgressionKit.set(nil, 5), loadType: .total) == nil)
        #expect(E1RM.estimate(for: ProgressionKit.set(60, nil), loadType: .total) == nil)
        #expect(E1RM.estimate(for: ProgressionKit.set(nil, nil), loadType: .total) == nil)
        #expect(E1RM.estimate(for: ProgressionKit.set(60, 20), loadType: .total) == nil)
    }
}
