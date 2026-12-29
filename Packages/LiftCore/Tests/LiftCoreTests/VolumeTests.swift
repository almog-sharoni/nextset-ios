import Foundation
import Testing
@testable import LiftCore

private typealias K = ProgressionKit

@Suite("Volume")
struct VolumeTests {
    // MARK: One set

    @Test func aSetIsWeightTimesReps() {
        #expect(Volume.volume(of: K.set(40, 12), loadType: .total) == 480)
        #expect(Volume.volume(of: K.set(42.5, 10), loadType: .total) == 425)
        #expect(Volume.volume(of: K.set(100, 1), loadType: .total) == 100)
    }

    @Test func multipliers() {
        #expect(Volume.multiplier(for: .total) == 1)
        #expect(Volume.multiplier(for: .perHand) == 2)
        #expect(Volume.multiplier(for: .perLeg) == 1)
        #expect(Volume.multiplier(for: .platesOnly) == 1)
        #expect(Volume.multiplier(for: .assistance) == nil)
    }

    @Test func perHandCountsBothHands() {
        #expect(Volume.volume(of: K.set(20, 10), loadType: .perHand) == 400)
    }

    @Test func perLegCountsTheLoggedWeightOnce() {
        #expect(Volume.volume(of: K.set(60, 10), loadType: .perLeg) == 600)
    }

    @Test func platesOnlyCountsTheLoggedPlates() {
        #expect(Volume.volume(of: K.set(80, 5), loadType: .platesOnly) == 400)
    }

    @Test func assistanceHasNoVolume() {
        #expect(Volume.volume(of: K.set(30, 8), loadType: .assistance) == nil)
        #expect(Volume.volume(of: K.sets(30, [8, 8, 7]), loadType: .assistance) == nil)
        #expect(Volume.volume(of: K.entry(K.assistedPullUp, K.sets(30, [8, 8])), loadType: .assistance) == nil)
    }

    @Test func warmUpsNeverCount() {
        #expect(Volume.volume(of: K.set(20, 10, type: .warmup), loadType: .total) == nil)
    }

    @Test(arguments: [SetType.working, .drop, .failure])
    func workingDropAndFailureSetsCount(type: SetType) {
        #expect(Volume.volume(of: K.set(40, 10, type: type), loadType: .total) == 400)
    }

    @Test func aSetThatIsNotDoneDoesNotCount() {
        #expect(Volume.volume(of: K.set(40, 12, done: false), loadType: .total) == nil)
    }

    @Test func aSetWithAMissingValueDoesNotCount() {
        #expect(Volume.volume(of: K.set(nil, 12), loadType: .total) == nil)
        #expect(Volume.volume(of: K.set(40, nil), loadType: .total) == nil)
        #expect(Volume.volume(of: K.set(nil, nil), loadType: .total) == nil)
    }

    @Test func aMissingRIRDoesNotMatter() {
        #expect(Volume.volume(of: K.set(40, 12, rir: nil), loadType: .total) == 480)
    }

    @Test func zeroWeightOrZeroRepsIsZeroVolumeNotMissing() {
        #expect(Volume.volume(of: K.set(0, 12), loadType: .total) == 0)
        #expect(Volume.volume(of: K.set(40, 0), loadType: .total) == 0)
    }

    @Test func impossibleValuesDoNotCount() {
        #expect(Volume.volume(of: K.set(-5, 12), loadType: .total) == nil)
        #expect(Volume.volume(of: K.set(40, -1), loadType: .total) == nil)
        #expect(Volume.volume(of: K.set(.nan, 12), loadType: .total) == nil)
        #expect(Volume.volume(of: K.set(.infinity, 12), loadType: .total) == nil)
    }

    // MARK: Several sets

    @Test func setsAreSummed() {
        #expect(Volume.volume(of: K.sets(40, [12, 12, 11]), loadType: .total) == 1400)
        #expect(Volume.volume(of: K.sets(20, [10, 9]), loadType: .perHand) == 760)
    }

    @Test func onlyTheCountingSetsAreSummed() {
        let sets = [
            K.set(20, 10, type: .warmup),
            K.set(40, 12),
            K.set(40, 11),
            K.set(40, 10, done: false),
            K.set(30, 8, type: .drop),
            K.set(40, 6, type: .failure),
            K.set(nil, 12),
        ]
        #expect(Volume.volume(of: sets, loadType: .total) == 1400.0)
    }

    @Test func noCountingSetIsZeroNotMissing() {
        #expect(Volume.volume(of: [SetRecord](), loadType: .total) == 0)
        #expect(Volume.volume(of: [K.set(40, 12, done: false), K.set(20, 10, type: .warmup)], loadType: .total) == 0)
        #expect(Volume.volume(of: [SetRecord](), loadType: .assistance) == nil)
    }

    @Test func volumeOfAWorkoutExercise() {
        let entry = K.entry(K.chestPress, K.sets(40, [12, 12, 11]) + [K.set(20, 10, type: .warmup)])
        #expect(Volume.volume(of: entry, loadType: .total) == 1400)
        #expect(Volume.volume(of: entry, loadType: .perHand) == 2800)
    }

    // MARK: A workout

    private var loadTypes: [UUID: LoadType] {
        [K.chestPress: .total, K.dumbbellRow: .perHand, K.assistedPullUp: .assistance, K.legPress: .perLeg]
    }

    @Test func aWorkoutSumsItsExercises() {
        let workout = K.workout(day: -1, [
            K.entry(K.chestPress, K.sets(40, [12, 12, 11])),          // 1400
            K.entry(K.dumbbellRow, K.sets(20, [10, 10])),             // 800
            K.entry(K.legPress, K.sets(60, [10])),                    // 600
        ])
        #expect(Volume.volume(of: workout, loadTypes: loadTypes) == 2800)
    }

    @Test func assistanceExercisesAddNothingToAWorkout() {
        let workout = K.workout(day: -1, [
            K.entry(K.chestPress, K.sets(40, [12])),
            K.entry(K.assistedPullUp, K.sets(30, [8, 8, 8])),
        ])
        #expect(Volume.volume(of: workout, loadTypes: loadTypes) == 480)
    }

    @Test func anExerciseThatIsNotInTheTableIsReadAsTotal() {
        let workout = K.workout(day: -1, [K.entry(K.dumbbellRow, K.sets(20, [10]))])
        #expect(Volume.volume(of: workout, loadTypes: [:]) == 200)
        #expect(Volume.volume(of: workout, loadTypes: loadTypes) == 400)
    }

    @Test func anEmptyWorkoutHasZeroVolume() {
        #expect(Volume.volume(of: K.workout(day: -1, []), loadTypes: loadTypes) == 0)
        #expect(Volume.volume(of: K.workout(day: -1, [K.entry(K.chestPress, [])]), loadTypes: loadTypes) == 0)
    }

    @Test func theStatusOfTheWorkoutIsNotJudged() {
        // The finish screen shows the volume of the workout that is still open.
        let workout = K.workout(day: 0, status: .open, [K.entry(K.chestPress, K.sets(40, [12, 12]))])
        #expect(Volume.volume(of: workout, loadTypes: loadTypes) == 960)
    }

    @Test func loadTypeTableFromTheLibrary() {
        let table = LoadType.table(for: [
            K.exercise(K.chestPress, loadType: .total),
            K.exercise(K.dumbbellRow, loadType: .perHand),
            K.exercise(K.assistedPullUp, loadType: .assistance),
        ])
        #expect(table == [K.chestPress: .total, K.dumbbellRow: .perHand, K.assistedPullUp: .assistance])
        #expect(LoadType.table(for: [ExerciseRecord]()).isEmpty)
        let twice = LoadType.table(for: [K.exercise(K.chestPress, loadType: .total), K.exercise(K.chestPress, loadType: .perLeg)])
        #expect(twice == [K.chestPress: .perLeg])
    }

    // MARK: Set counts

    private var mixedSets: [SetRecord] {
        [
            K.set(20, 10, type: .warmup),
            K.set(30, 8, type: .warmup),
            K.set(40, 12),
            K.set(40, 12),
            K.set(40, 11),
            K.set(40, 10, done: false),
            K.set(30, 8, type: .drop),
            K.set(40, 6, type: .failure),
            K.set(40, 6, type: .failure, done: false),
        ]
    }

    @Test func setCountsByType() {
        let counts = Volume.setCounts(of: mixedSets)
        #expect(counts == SetCounts(warmup: 2, working: 3, drop: 1, failure: 1))
        #expect(counts.total == 7)
        #expect(counts.withoutWarmups == 5)
    }

    @Test func setCountsCanIncludeSetsThatAreNotDone() {
        let counts = Volume.setCounts(of: mixedSets, doneOnly: false)
        #expect(counts == SetCounts(warmup: 2, working: 4, drop: 1, failure: 2))
        #expect(counts.total == 9)
    }

    @Test func setCountsOfAnExerciseAndAWorkout() {
        let workout = K.workout(day: -1, [
            K.entry(K.chestPress, mixedSets),
            K.entry(K.assistedPullUp, K.sets(30, [8, 8]) + [K.set(nil, nil)]),
        ])
        #expect(Volume.setCounts(of: workout.exercises[0]) == SetCounts(warmup: 2, working: 3, drop: 1, failure: 1))
        // Assistance exercises and sets without values are still done sets.
        #expect(Volume.setCounts(of: workout) == SetCounts(warmup: 2, working: 6, drop: 1, failure: 1))
        #expect(Volume.setCounts(of: workout, doneOnly: false).total == 12)
        #expect(Volume.setCounts(of: K.workout(day: -1, [])) == SetCounts())
    }

    @Test func setCountsValue() {
        var counts = SetCounts()
        #expect(counts.total == 0)
        counts[.working] += 3
        counts[.warmup] = 2
        counts[.drop] += 1
        counts[.failure] += 1
        #expect(counts == SetCounts(warmup: 2, working: 3, drop: 1, failure: 1))
        for type in SetType.allCases { #expect(counts[type] == (type == .working ? 3 : type == .warmup ? 2 : 1)) }
        #expect(counts + SetCounts(warmup: 1, working: 1, drop: 1, failure: 1) == SetCounts(warmup: 3, working: 4, drop: 2, failure: 2))
        requireSendable(SetCounts.self)
    }
}
