import Foundation
import Testing
@testable import LiftCore

// Tests for the coverage gaps the three LiftCore reviews listed: behaviour that was right (or was
// fixed together with a finding) but that no test stated. Each test pins one of them.

// MARK: - Progression

@Suite("Review coverage: progression rules")
struct ReviewCoverageProgressionTests {
    typealias K = ProgressionKit

    /// SPEC rule 6: "If the last session was itself an increase and RIR fell below 2, offer the
    /// previous weight as well." An import that only has dates gives two workouts the same start
    /// time; they are still one after the other.
    @Test("rule 6 works for two workouts that started at the same instant")
    func ruleSixWorksForWorkoutsThatStartedAtTheSameInstant() {
        // Same start and end: the id decides the order (smaller id text first).
        let earlier = K.simple(day: -7, weight: 40, reps: [12, 12, 12], id: Fixed.uuid(501))
        let later = K.simple(day: -7, weight: 42.5, reps: [10, 9, 9], rir: 1, id: Fixed.uuid(502))
        #expect(History.isOrderedBefore(earlier, later))
        for history in [[earlier, later], [later, earlier]] {
            let suggestion = K.suggest(history)
            #expect(suggestion.kind == .hold)
            #expect(suggestion.reason == .increaseTooHard(lowestRIR: 1))
            #expect(suggestion.weightKg == 42.5)
            #expect(suggestion.alternativeWeightKg == 40)
            #expect(suggestion.basedOnWorkoutID == later.id)
        }
    }

    /// SPEC rule 7: "Recommend at most two increases per workout. Allow more, with a notice." The
    /// rule counts the entries of the workout: an exercise that is listed twice and earns a step in
    /// both blocks uses up both recommended increases.
    @Test("rule 7 counts entries: an exercise listed twice can use both recommended increases")
    func ruleSevenCountsEntries() {
        let past = K.workout(day: -7, [
            K.entry(K.chestPress, K.sets(40, [12, 12, 12]), order: 0),
            K.entry(K.chestPress, K.sets(30, [12, 12, 12]), order: 1),
            K.entry(K.latPulldown, K.sets(50, [12, 12, 12]), order: 2),
        ])
        let targets = [K.target(K.chestPress), K.target(K.chestPress), K.target(K.latPulldown)]
        let suggestions = ProgressionEngine.suggestions(for: targets, planDayID: K.upperA, history: [past], before: K.now)
        #expect(suggestions.map(\.kind) == [.increase, .increase, .increase])
        #expect(suggestions.map(\.weightKg) == [42.5, 32.5, 52.5])
        #expect(suggestions.map(\.exceedsRecommendedIncreases) == [false, false, true])
    }

    /// The history view shows what was done last, a planned lighter week included. The engine and
    /// the prefill build on the last session that was not a lighter week. `includeDeloads: false`
    /// is the switch that makes the two agree.
    @Test("the last result without lighter weeks is the session the suggestion is based on")
    func lastResultWithoutLighterWeeksIsTheSuggestionsSession() throws {
        let normal = K.simple(day: -14, weight: 40, reps: [12, 12, 12])
        let lighter = K.workout(day: -7, isDeload: true, [K.entry(K.chestPress, K.sets(35, [12, 12, 12]))])
        let history = [lighter, normal]

        let shown = try #require(History.lastResult(
            of: K.chestPress, planDayID: K.upperA, loadType: .total, in: history, before: K.now
        ))
        #expect(shown.workoutID == lighter.id)

        let basis = try #require(History.lastResult(
            of: K.chestPress, planDayID: K.upperA, loadType: .total, in: history, before: K.now, includeDeloads: false
        ))
        #expect(basis.workoutID == normal.id)
        #expect(K.suggest(history).basedOnWorkoutID == normal.id)
        let reference = ProgressionEngine.referenceSessions(
            for: [K.chestPress], planDayID: K.upperA, history: history, before: K.now
        )
        #expect(reference.first??.session.workoutID == normal.id)
    }

    /// SPEC rule 4: "If the lowest RIR was below 2, keep the weight." An extra working set beyond
    /// the plan counts: it was done in that session.
    @Test("an extra, lighter working set with a low RIR keeps the weight; with RIR 2 the step is earned")
    func extraLighterWorkingSetIsJudgedByItsRIR() {
        func history(extraRIR: Double) -> [WorkoutRecord] {
            [K.workout(day: -7, [K.entry(K.chestPress, K.sets(40, [12, 12, 12], rir: 2) + [K.set(30, 15, rir: extraRIR)])])]
        }
        let kept = K.suggest(history(extraRIR: 1))
        #expect(kept.kind == .hold)
        #expect(kept.reason == .lowRIR(lowestRIR: 1))
        #expect(kept.weightKg == 40)

        let earned = K.suggest(history(extraRIR: 2))
        #expect(earned.kind == .increase)
        #expect(earned.weightKg == 42.5)
    }

    /// Stored values are not range-checked, so the engine has to cope with anything a `Double`
    /// can hold.
    @Test(
        "non-finite and unusable inputs never give an increase to a non-finite or equal weight",
        arguments: [
            (Double.infinity, 2.5), (-Double.infinity, 2.5), (Double.nan, 2.5),
            (40.0, 0.0), (40.0, -2.5), (40.0, Double.nan), (40.0, Double.infinity),
            (Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude), (1e300, 1e-300), (40.0, 1e-9),
        ]
    )
    func unusableInputsNeverGiveABrokenIncrease(weight: Double, step: Double) {
        for loadType in LoadType.allCases {
            let history = [K.simple(day: -7, weight: weight, reps: [12, 12, 12])]
            let suggestion = K.suggest(history, target: K.target(loadType: loadType, step: step))
            if let suggested = suggestion.weightKg, suggestion.kind == .increase {
                #expect(suggested.isFinite)
                #expect(suggested != weight)
            }
            if let next = ProgressionEngine.increasedWeight(from: weight, stepKg: step, loadType: loadType) {
                #expect(next.isFinite)
                #expect(loadType.lessWeightIsProgress ? next < weight : next > weight)
            }
            if weight.isFinite {
                #expect(ProgressionEngine.deloadWeight(from: weight, stepKg: step, loadType: loadType).isFinite)
            }
        }
    }

    /// The properties the reviewer checked by hand with random histories, as a seeded test.
    @Test("random histories: the engine does not depend on input order and never breaks its limits")
    func randomHistoriesKeepTheEngineWithinItsLimits() {
        var random = SyntheticRandom(seed: 20_260_528)
        let weights: [Double?] = [nil, 20, 37.5, 40, 42.5, 45]
        let repsChoices: [Int?] = [nil, 8, 10, 11, 12, 13]
        let rirChoices: [Double?] = [nil, 0, 1, 1.5, 2, 3]
        for round in 0..<600 {
            let loadType = LoadType.allCases[Int(random.next() % UInt64(LoadType.allCases.count))]
            var history: [WorkoutRecord] = []
            for index in 0..<Int(random.next() % 5) {
                let weight = weights[Int(random.next() % UInt64(weights.count))]
                var sets: [SetRecord] = []
                for _ in 0..<(1 + Int(random.next() % 4)) {
                    sets.append(K.set(
                        random.next() % 6 == 0 ? weights[Int(random.next() % UInt64(weights.count))] : weight,
                        repsChoices[Int(random.next() % UInt64(repsChoices.count))],
                        rir: rirChoices[Int(random.next() % UInt64(rirChoices.count))],
                        type: random.next() % 8 == 0 ? .warmup : .working,
                        done: random.next() % 10 != 0,
                        id: random.uuid()
                    ))
                }
                history.append(K.workout(
                    day: -1 - Int(random.next() % 4) * 7,
                    planDay: random.next() % 3 == 0 ? K.upperB : K.upperA,
                    isDeload: random.next() % 6 == 0,
                    id: Fixed.uuid(60_000 + round * 10 + index),
                    [K.entry(K.chestPress, sets, id: random.uuid())]
                ))
            }
            let target = K.target(loadType: loadType)
            let suggestion = K.suggest(history, target: target)
            #expect(K.suggest(history.reversed(), target: target) == suggestion, "order, round \(round)")
            #expect(K.suggest(history, target: target, notFeelingWell: true).kind != .increase, "unwell, round \(round)")
            #expect(K.suggest(history, target: target, isDeload: true).kind != .increase, "deload, round \(round)")

            guard suggestion.kind == .increase else { continue }
            let reference = History.lastSession(
                of: K.chestPress, planDayID: K.upperA, in: history, before: K.now, includeDeloads: false
            )?.session
            let counted = reference?.sets.filter { $0.type.countsTowardsProgression } ?? []
            #expect(counted.count >= target.plannedSets, "sets, round \(round)")
            #expect(counted.allSatisfy { $0.weightKg != nil && $0.reps != nil && $0.rir != nil }, "blank, round \(round)")
            #expect(counted.allSatisfy { ($0.rir ?? 0) >= 2 }, "RIR, round \(round)")
            let from = reference?.referenceWeightKg(loadType: loadType)
            if let from, let to = suggestion.weightKg {
                if loadType == .assistance {
                    #expect(to < from && to >= 0, "assistance, round \(round)")
                } else {
                    #expect(to > from, "load, round \(round)")
                }
            } else {
                Issue.record("an increase without a weight, round \(round)")
            }
        }
    }
}

// MARK: - Units

@Suite("Review coverage: display grids")
struct ReviewCoverageUnitsTests {
    @Test("every value of the pound and kilogram grids survives the trip through kilograms")
    func gridValuesRoundTrip() {
        // Loads in pounds, 0 … 2000 in steps of 0.5.
        for step in 0...4000 {
            let typed = Double(step) / 2
            let kilograms = Units.kilograms(fromDisplayValue: typed, in: .lb)
            #expect(Units.displayValue(kilograms: kilograms, in: .lb) == typed, "\(typed) lb")
        }
        // Body weight in pounds, 0 … 500 in steps of 0.1.
        for step in 0...5000 {
            let typed = Double(step) / 10
            let kilograms = Units.kilograms(fromDisplayValue: typed, in: .lb)
            #expect(Units.displayValue(kilograms: kilograms, in: .lb, purpose: .body) == typed, "\(typed) lb body")
        }
        // Kilograms, 0 … 500 in steps of 0.01.
        for step in 0...50_000 {
            let typed = Double(step) / 100
            let kilograms = Units.kilograms(fromDisplayValue: typed, in: .kg)
            #expect(Units.displayValue(kilograms: kilograms, in: .kg) == typed, "\(typed) kg")
        }
    }
}

// MARK: - Supersets

@Suite("Review coverage: superset rounds")
struct ReviewCoverageSupersetTests {
    static func entry(_ n: Int, sets: Int, order: Int, group: Int? = 1) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: Fixed.uuid(300 + n), exerciseID: Fixed.uuid(400 + n), order: order, plannedSets: sets,
            repMin: 10, repMax: 12, restSeconds: 60 * n, stepKg: 2.5, supersetGroup: group, isFromPlan: true,
            sets: (0..<sets).map {
                SetRecord(id: Fixed.uuid(n * 1000 + $0), order: $0, weightKg: 20, reps: 10, updatedAt: Fixed.now)
            },
            updatedAt: Fixed.now
        )
    }

    /// The rule looks only at the set that was just completed (RestTimerRules, top of the file):
    /// while the second member still has an open set in the round, the first member's set sends
    /// the lifter on. Once the open sets are removed, the first member starts the rest itself.
    @Test("a member whose sets are left open holds the round until those sets are removed")
    func memberWithOpenSetsHoldsTheRoundUntilTheyAreRemoved() {
        var workout = WorkoutRecord(
            id: Fixed.uuid(1), name: "Upper", colorHex: "#C8202F", startedAt: Fixed.now,
            exercises: [Self.entry(1, sets: 3, order: 0), Self.entry(2, sets: 3, order: 1)],
            updatedAt: Fixed.now
        )
        // Round 1 is done by both. In round 2 the lifter gives up on the second exercise.
        #expect(RestTimerRules.decision(afterCompletingSet: Fixed.uuid(1000), in: workout)
            == .continueSuperset(nextWorkoutExerciseID: Fixed.uuid(302)))
        #expect(RestTimerRules.decision(afterCompletingSet: Fixed.uuid(2000), in: workout) == .start(seconds: 120))
        #expect(RestTimerRules.decision(afterCompletingSet: Fixed.uuid(1001), in: workout)
            == .continueSuperset(nextWorkoutExerciseID: Fixed.uuid(302)))

        // Removing the two open sets of the second exercise ends its part in rounds 2 and 3.
        workout = WorkoutEditor.removeSet(Fixed.uuid(2001), in: workout, now: Fixed.time(60))
        workout = WorkoutEditor.removeSet(Fixed.uuid(2002), in: workout, now: Fixed.time(61))
        #expect(workout.exercises.first { $0.id == Fixed.uuid(302) }?.sets.count == 1)
        // The shared rest is the longest rest of the group's members.
        #expect(RestTimerRules.decision(afterCompletingSet: Fixed.uuid(1001), in: workout) == .start(seconds: 120))
        #expect(RestTimerRules.decision(afterCompletingSet: Fixed.uuid(1002), in: workout) == .start(seconds: 120))
    }
}

// MARK: - Training block

@Suite("Review coverage: block status with extreme values")
struct ReviewCoverageBlockTests {
    let calendar = TimeFixtures.jerusalem

    /// Stored block values are not range-checked (a restored file can hold anything).
    @Test(
        "no stored block length or deload interval makes the block calculation trap",
        arguments: [
            (Int.max, Int.max), (Int.max, 4), (Int.max, 2), (4, Int.max), (Int.max - 1, Int.max),
            (1, 2), (0, 0), (-1, -1), (Int.min, Int.min), (Int.min, 4), (4, Int.min),
        ]
    )
    func extremeBlockValuesDoNotTrap(length: Int, deloadEvery: Int) throws {
        let plan = ScheduleFixtures.plan(
            ScheduleFixtures.exampleDays, blockStartDate: TimeFixtures.local(2026, 5, 3, 12),
            blockLengthWeeks: length, deloadEveryWeeks: deloadEvery
        )
        // 2026-05-03 is a Sunday; 2026-05-20 is in the third week of the block.
        let status = try #require(Schedule.blockStatus(plan: plan, now: TimeFixtures.local(2026, 5, 20, 9), calendar: calendar))
        #expect(status.weeksSinceStart == 2)
        #expect(status.blockNumber >= 1)
        #expect(status.weekInBlock >= 1)
        if let weeks = status.weeksUntilDeload {
            #expect(weeks >= 0)
        }
        if length == Int.max {
            #expect(status.blockNumber == 1)
            #expect(status.weekInBlock == 3)
        }
        if length == Int.max, deloadEvery == 4 {
            #expect(status.isDeloadWeek == false)
            #expect(status.weeksUntilDeload == 1)
        }
        if length == 4, deloadEvery == Int.max {
            // No lighter week fits into the block.
            #expect(status.isDeloadWeek == false)
            #expect(status.weeksUntilDeload == nil)
        }
        if length < 1 {
            #expect(status.blockLengthWeeks == nil)
        }
        if deloadEvery < 2 {
            #expect(status.deloadEveryWeeks == nil)
            #expect(status.isDeloadWeek == false)
        }
    }
}

// MARK: - Floor alternatives

@Suite("Review coverage: floor alternatives")
struct ReviewCoverageFloorAlternativesTests {
    /// SPEC: "Never suggest deadlifts or the hip abduction and adduction machines." and rule 9:
    /// "A "not feeling well" switch hides increases and offers alternatives that need no lying on
    /// the floor." The alternatives of rule 9 obey the name rule too, whatever the stored flag says.
    @Test("the alternatives to a floor exercise never include a deadlift or a hip machine")
    func alternativesToAFloorExerciseObeyTheNameRule() throws {
        let floor = SessionKit.exercise(Fixed.uuid(8501), "Glute Bridge", .glutes, floor: true)
        let library = [
            floor,
            SessionKit.exercise(Fixed.uuid(8502), "Hip Thrust Machine", .glutes),
            SessionKit.exercise(Fixed.uuid(8503), "Romanian Deadlift", .glutes),
            SessionKit.exercise(Fixed.uuid(8504), "Hip Abduction Machine", .glutes),
            SessionKit.exercise(Fixed.uuid(8505), "Hip Adduction Machine", .glutes),
            SessionKit.exercise(Fixed.uuid(8506), "RDL", .glutes),
            SessionKit.exercise(Fixed.uuid(8507), "Frog Pump", .glutes, floor: true),
        ]
        #expect(library.allSatisfy { !$0.neverSuggest })
        let day = SessionKit.planDay([SessionKit.item(floor.id, order: 0, sets: 3)])
        let workout = SessionKit.start(day, notFeelingWell: true, library: library)
        let flagged = try #require(SwapCandidates.floorExercises(in: workout, exercises: library, history: []).first)
        #expect(flagged.exercise.id == floor.id)
        #expect(flagged.alternatives.map(\.exercise.name) == ["Hip Thrust Machine"])
    }
}

// MARK: - The same exercise twice

@Suite("Review coverage: the same exercise twice in a workout")
struct ReviewCoverageRepeatedExerciseTests {
    typealias K = ProgressionKit

    /// The last result and the series treat the two blocks of one workout as one session.
    @Test("the last result of an exercise done twice in a workout covers both blocks")
    func lastResultCoversBothBlocks() throws {
        let past = K.workout(day: -7, [
            K.entry(K.chestPress, K.sets(40, [8, 8]), planned: 2, order: 0),
            K.entry(K.chestPress, K.sets(30, [12, 12]), planned: 2, order: 1),
        ])
        let result = try #require(History.lastResult(
            of: K.chestPress, planDayID: K.upperA, loadType: .total, in: [past], before: K.now
        ))
        #expect(result.workoutID == past.id)
        #expect(result.sets.map(\.weightKg) == [40, 40, 30, 30])
        #expect(result.sets.map(\.reps) == [8, 8, 12, 12])
        #expect(History.blocks(of: K.chestPress, in: past).map { $0.sets.count } == [2, 2])

        let point = try #require(History.series(of: K.chestPress, loadType: .total, in: [past]).first)
        #expect(point.topWeightKg == 40)
        #expect(point.volumeKg == 1360.0)
    }
}

// MARK: - Rule 7 through edits

@Suite("Review coverage: rule 7 through edits of a workout")
struct ReviewCoverageIncreaseLimitTests {
    /// The entries whose untouched sets hold the increased weight of their own suggestion.
    static func prefilledIncreases(_ workout: WorkoutRecord) -> [UUID] {
        workout.orderedExercises.filter { entry in
            guard let suggestion = entry.suggestion, suggestion.isIncrease, let weight = suggestion.weightKg else { return false }
            return entry.sets.contains { !$0.isDone && $0.weightKg == weight }
        }.map(\.exerciseID)
    }

    /// SPEC rule 7: "Recommend at most two increases per workout. Allow more, with a notice."
    /// Reordering, removing and restoring move the notice to the entry that is now third; they do
    /// not write sets, so the app never puts more than two increases into the sets by itself.
    @Test("reorder, remove and undo never leave more than two increases written by the app")
    func editsNeverLeaveMoreThanTwoPrefilledIncreases() {
        let history = SessionKit.increaseHistory
        let started = SessionKit.start(SessionKit.increaseDay, history: history)
        #expect(Self.prefilledIncreases(started) == [SessionKit.chestPress, SessionKit.inclinePress])

        // The third exercise is dragged to the top: the notice moves to the one that is now third.
        let third = started.orderedExercises[2]
        let moved = WorkoutEditor.moveExercise(third.id, toIndex: 0, in: started, now: SessionKit.later)
        #expect(SessionKit.exerciseIDs(moved) == [SessionKit.latPulldown, SessionKit.chestPress, SessionKit.inclinePress])
        #expect(moved.orderedExercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true])
        #expect(Self.prefilledIncreases(moved) == [SessionKit.chestPress, SessionKit.inclinePress])
        #expect(SessionKit.values(moved.orderedExercises[0]) == [SetValues(50, 10), SetValues(50, 10)])

        // The first exercise is removed and put back.
        let first = started.orderedExercises[0]
        let removed = WorkoutEditor.removeExercise(first.id, from: started, now: SessionKit.later)
        #expect(removed.orderedExercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false])
        #expect(Self.prefilledIncreases(removed) == [SessionKit.inclinePress])
        let restored = WorkoutEditor.restoreExercise(first, to: removed, now: SessionKit.evenLater)
        #expect(SessionKit.exerciseIDs(restored) == SessionKit.exerciseIDs(started))
        #expect(restored.orderedExercises.map { $0.suggestion?.exceedsRecommendedIncreases } == [false, false, true])
        #expect(Self.prefilledIncreases(restored) == [SessionKit.chestPress, SessionKit.inclinePress])

        // Taking the third increase is the lifter's decision.
        let taken = WorkoutEditor.applySuggestion(toExercise: restored.orderedExercises[2].id, in: restored, now: SessionKit.evenLater)
        #expect(Self.prefilledIncreases(taken).count == 3)
        #expect(taken.orderedExercises[2].suggestionAccepted == true)
    }
}
