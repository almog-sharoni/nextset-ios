import Foundation
import Testing
@testable import LiftCore

/// Regression tests for the findings of the second LiftCore review (weekly review, trend, rest
/// timer, schedule, nutrition). Each test failed before its fix.
@Suite("Review regressions: stalled lifts")
struct ReviewStalledRegressionTests {
    static func session(_ n: Int, _ month: Int, _ day: Int, _ reps: [Int?], weight: Double = 50) -> WorkoutRecord {
        let start = TimeFixtures.local(2026, month, day, 18)
        return WorkoutRecord(
            id: Fixed.uuid(3000 + n), planDayID: ScheduleFixtures.upperA, name: "W", colorHex: "#C8202F",
            startedAt: start, endedAt: start.addingTimeInterval(3600), status: .done,
            exercises: [ProgressionKit.entry(SessionKit.chestPress, ProgressionKit.sets(weight, reps))],
            updatedAt: Fixed.now
        )
    }

    @Test("double progression (more reps on later sets at the same weight) is not stalled")
    func doubleProgressionIsNotStalled() {
        let week = CalendarWeek(containing: TimeFixtures.key("2026-06-03"))
        let workouts = [
            Self.session(1, 5, 17, [12, 10, 9]),
            Self.session(2, 5, 24, [12, 11, 10]),
            Self.session(3, 5, 31, [12, 12, 11]),
        ]
        let stalled = WeeklyReview.stalledLifts(
            asOf: week, workouts: workouts, exercises: SessionKit.library, calendar: TimeFixtures.jerusalem
        )
        #expect(stalled.isEmpty)
    }
}

@Suite("Review regressions: weekly rate with gaps")
struct ReviewWeeklyRateRegressionTests {
    let calendar = TimeFixtures.jerusalem
    let now = TimeFixtures.local(2026, 5, 20, 9)
    let today = TimeFixtures.key("2026-05-20")

    /// True weight: 80 kg today, losing exactly 0.1 kg per day.
    func weighIns(daysAgo: [Int]) -> [BodyMeasurementRecord] {
        daysAgo.enumerated().map { index, ago in
            let key = today.adding(days: -ago)
            return BodyMeasurementRecord(
                id: Fixed.uuid(4000 + index), date: TimeFixtures.local(key.year, key.month, key.day, 7), kind: .weight,
                value: 80 + 0.1 * Double(ago), updatedAt: Fixed.now
            )
        }
    }

    /// Goal: exactly 0.7 kg/week needed (7 kg below the current average, 70 days away).
    func summary(_ m: [BodyMeasurementRecord]) -> WeightTrendSummary {
        let probe = Trend.weightSummary(measurements: m, goal: nil, now: now, calendar: calendar)
        let target = probe.currentAverageKg! - 7
        let goal = GoalRecord(
            id: Fixed.uuid(4999), targetMinKg: target, targetMaxKg: target,
            targetDate: TimeFixtures.local(2026, 7, 29, 12), updatedAt: Fixed.now
        )
        return Trend.weightSummary(measurements: m, goal: goal, now: now, calendar: calendar)
    }

    @Test(
        "a linear loss is on track whichever days were weighed",
        arguments: [Array(0..<14), Array(0...8), [8, 7, 6, 5], [13, 12, 1, 0]]
    )
    func aLinearLossIsOnTrackWhicheverDaysWereWeighed(daysAgo: [Int]) {
        let result = summary(weighIns(daysAgo: daysAgo))
        #expect(TimeFixtures.close(result.weeklyRateKg, -0.7))
        #expect(result.judgement == .onTrack)
    }
}

@Suite("Review regressions: weekly cardio")
struct ReviewCardioRegressionTests {
    @Test("the cardio total and 'target met' do not depend on the record ids")
    func cardioTargetMetDoesNotDependOnIds() {
        let week = CalendarWeek(containing: TimeFixtures.key("2026-06-03"))
        var rng = SyntheticRandom(seed: 11)
        let goal = GoalRecord(id: Fixed.uuid(4999), weeklyCardioMinutes: 60, updatedAt: Fixed.now)
        var met: Set<Bool> = []
        var sums: Set<Double> = []
        for _ in 0..<300 {
            let entries = [10.2, 10.4, 39.4].map { minutes in
                CardioRecord(
                    id: rng.uuid(), date: TimeFixtures.local(2026, 6, 2, 7), type: CardioType.walk.rawValue,
                    minutes: minutes, updatedAt: Fixed.now
                )
            }
            let result = WeeklyReview.cardio(
                in: week, workouts: [], cardio: entries, goal: goal, calendar: TimeFixtures.jerusalem
            )
            met.insert(result.isMet!)
            sums.insert(result.minutes!)
        }
        #expect(sums.count == 1)
        #expect(met.count == 1)
    }
}

@Suite("Review regressions: trend judgement")
struct ReviewJudgeRegressionTests {
    @Test("standing still or moving away from the goal is never on track")
    func movingAwayFromTheGoalIsNeverOnTrack() {
        // Needs to lose 0.075 kg per week.
        #expect(Trend.judge(rate: 0, needed: -0.075) == .slowerThanNeeded)
        #expect(Trend.judge(rate: 0.02, needed: -0.075) == .slowerThanNeeded)
    }

    @Test("the needed rate is not derived from a single weigh-in")
    func neededRateIsNotDerivedFromASingleWeighIn() {
        let now = TimeFixtures.local(2026, 5, 20, 9)
        let one = [BodyMeasurementRecord(
            id: Fixed.uuid(1), date: TimeFixtures.local(2026, 5, 19, 7), kind: .weight, value: 84, updatedAt: Fixed.now
        )]
        let goal = GoalRecord(
            id: Fixed.uuid(2), targetMinKg: 76, targetMaxKg: 78, targetDate: TimeFixtures.local(2026, 7, 1, 12),
            updatedAt: Fixed.now
        )
        let summary = Trend.weightSummary(measurements: one, goal: goal, now: now, calendar: TimeFixtures.jerusalem)
        #expect(summary.judgement == .insufficientData)
        #expect(summary.neededWeeklyRateKg == nil)
        #expect(summary.kgToGoal == nil)
    }
}

@Suite("Review regressions: superset after a swap")
struct ReviewSupersetSwapRegressionTests {
    static func entry(_ n: Int, _ exerciseID: UUID, order: Int) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: Fixed.uuid(100 + n), exerciseID: exerciseID, order: order, plannedSets: 3, repMin: 10, repMax: 12,
            restSeconds: 90, stepKg: 2.5, supersetGroup: 1, isFromPlan: true,
            sets: (0..<3).map {
                SetRecord(id: Fixed.uuid(n * 1000 + $0), order: $0, weightKg: 20, reps: 10, updatedAt: Fixed.now)
            },
            updatedAt: Fixed.now
        )
    }

    static let workout = WorkoutRecord(
        id: Fixed.uuid(1), name: "Upper", colorHex: "#C8202F", startedAt: Fixed.now,
        exercises: [entry(1, SessionKit.chestPress, order: 0), entry(2, SessionKit.latPulldown, order: 1)],
        updatedAt: Fixed.now
    )

    @Test("after swapping a superset member the next exercise is the new one")
    func afterSwappingASupersetMemberTheNextExerciseIsTheNewOne() throws {
        // Round 1: A1, then B1 (starts the shared rest).
        var step = WorkoutEditor.markSetDone(Fixed.uuid(1000), in: Self.workout, now: Fixed.time(10))
        step = WorkoutEditor.markSetDone(Fixed.uuid(2000), in: step.workout, now: Fixed.time(20))
        #expect(step.restDecision == .start(seconds: 90))
        // B is swapped; it has a done set, so it stays and the new exercise follows it.
        let swap = try #require(WorkoutEditor.swapExercise(
            Fixed.uuid(102), with: SessionKit.exercise(SessionKit.assistedPullUp), in: step.workout, history: [],
            now: Fixed.time(30)
        ))
        #expect(swap.keptOriginal)
        // Round 2: A2. The lifter is sent to the new exercise.
        step = WorkoutEditor.markSetDone(Fixed.uuid(1001), in: swap.workout, now: Fixed.time(40))
        #expect(step.restDecision == .continueSuperset(nextWorkoutExerciseID: swap.newWorkoutExerciseID))
    }
}

@Suite("Review regressions: rest timer state")
struct ReviewRestTimerStateRegressionTests {
    @Test("extending a skipped timer clears wasSkipped even when the clock went back")
    func extendingATimerClearsWasSkipped() {
        var timer = RestTimerState.start(duration: 120, now: Fixed.now)
        timer.skip(now: Fixed.time(60))
        #expect(timer.wasSkipped)
        // The clock went back 30 s before +30 was tapped.
        timer.extend(now: Fixed.time(30))
        #expect(timer.isRunning(at: Fixed.time(30)))
        #expect(!timer.wasSkipped)
    }
}

@Suite("Review regressions: nutrition ties")
struct ReviewNutritionTieRegressionTests {
    @Test("the day total does not depend on the order of the records")
    func dayTotalDoesNotDependOnRecordOrder() {
        let a = NutritionItemRecord(
            id: Fixed.uuid(1), name: "x", proteinGrams: 10, calories: 100, loggedAt: Fixed.now, updatedAt: Fixed.now
        )
        let b = NutritionItemRecord(
            id: Fixed.uuid(1), name: "x", proteinGrams: 30, calories: 300, loggedAt: Fixed.now, updatedAt: Fixed.now
        )
        let r1 = DailyNutritionRecord(id: Fixed.uuid(10), dayKey: "2026-05-20", steps: nil, items: [a], updatedAt: Fixed.now)
        let r2 = DailyNutritionRecord(id: Fixed.uuid(11), dayKey: "2026-05-20", steps: nil, items: [b], updatedAt: Fixed.now)
        let first = Nutrition.daySummary(dayKey: "2026-05-20", records: [r1, r2], goal: nil)
        let second = Nutrition.daySummary(dayKey: "2026-05-20", records: [r2, r1], goal: nil)
        #expect(first.protein.total == second.protein.total)
        #expect(first.calories.total == second.calories.total)
    }
}
