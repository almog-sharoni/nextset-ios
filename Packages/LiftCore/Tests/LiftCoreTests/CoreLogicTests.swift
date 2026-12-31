import Foundation
import Testing
@testable import LiftCore

private typealias Kit = ProgressionKit

private var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}

private let chest = Kit.chestPress
private let pulldown = Kit.latPulldown
private let row = Kit.dumbbellRow

private let library = [
    Kit.exercise(chest),
    Kit.exercise(pulldown, name: "Lat Pulldown"),
    Kit.exercise(row, name: "Row"),
]

private let lb = Units.kilogramsPerPound

@Suite("Weight steps in lb")
struct WeightStepTests {
    @Test("A kg step becomes the plate pair, a step typed in lb stays")
    func steps() {
        #expect(WeightSteps.displayStep(stepKg: 2.5, unit: .lb) == 5)
        #expect(WeightSteps.displayStep(stepKg: 1.25, unit: .lb) == 2.5)
        #expect(WeightSteps.displayStep(stepKg: 5, unit: .lb) == 10)
        #expect(WeightSteps.displayStep(stepKg: 10 * lb, unit: .lb) == 10)
        #expect(WeightSteps.displayStep(stepKg: 5 * lb, unit: .lb) == 5)
        #expect(WeightSteps.displayStep(stepKg: 2.5, unit: .kg) == 2.5)
        #expect(WeightSteps.stepKg(0, unit: .lb) == 0)
    }

    @Test("An increase in lb is a weight pound plates make")
    func increase() {
        var target = Kit.target()
        target.unit = .lb
        let history = [Kit.simple(day: -7, weight: 100 * lb, reps: [12, 12, 12])]
        let suggestion = Kit.suggest(history, target: target)
        #expect(Units.displayValue(kilograms: suggestion.weightKg ?? 0, in: .lb) == 105)
    }

    @Test("Starting a plan day in lb prefills the pound step")
    func start() {
        let history = [
            SessionKit.chestHistory(day: -7, weight: 100 * lb, reps: [12, 12, 12]),
        ]
        let workout = WorkoutBuilder.start(
            planDay: SessionKit.chestDay, exercises: SessionKit.library, history: history, now: SessionKit.now,
            unit: .lb
        )
        let weight = workout.exercises[0].sets[0].weightKg ?? 0
        #expect(Units.displayValue(kilograms: weight, in: .lb) == 105)
    }
}

@Suite("Finished workouts and undo")
struct FinishedWorkoutEditTests {
    private func done() -> WorkoutRecord {
        var sets = Kit.sets(40, [12, 11])
        sets[0].completedAt = Kit.day(-30).addingTimeInterval(100)
        sets[1].completedAt = Kit.day(-30).addingTimeInterval(400)
        return Kit.workout(day: -30, [Kit.entry(chest, sets)])
    }

    @Test("A set ticked again in an old workout keeps a time of that day")
    func completionTime() {
        let workout = done()
        let id = workout.exercises[0].orderedSets[1].id
        let original = workout.exercises[0].orderedSets[1].completedAt
        let unticked = WorkoutEditor.markSetUndone(id, in: workout, now: Kit.now)
        let remembered = WorkoutEditor.markSetDone(id, in: unticked, now: Kit.now, previousCompletion: original)
        #expect(remembered.workout.exercises[0].orderedSets[1].completedAt == original)
        let forgotten = WorkoutEditor.markSetDone(id, in: unticked, now: Kit.now)
        #expect(forgotten.workout.exercises[0].orderedSets[1].completedAt
            == workout.exercises[0].orderedSets[0].completedAt)
    }

    @Test("An open workout ticks with the current time")
    func openTime() {
        let open = Kit.workout(day: 0, status: .open, [Kit.entry(chest, [Kit.set(40, 10, done: false)])])
        let id = open.exercises[0].sets[0].id
        let marked = WorkoutEditor.markSetDone(id, in: open, now: Kit.now, previousCompletion: Kit.day(-1))
        #expect(marked.workout.exercises[0].sets[0].completedAt == Kit.now)
    }

    @Test("Undo brings a set back after its exercise entry is gone")
    func restoreWithoutEntry() {
        var sets = [Kit.set(40, 10), Kit.set(40, 10, done: false)]
        sets[1].order = 1
        let open = Kit.workout(day: 0, status: .open, [
            Kit.entry(chest, sets),
            Kit.entry(pulldown, Kit.sets(50, [10])),
        ])
        let entry = open.exercises[0]
        let removed = entry.orderedSets[0]
        let after = WorkoutEditor.removeSet(removed.id, in: open, now: Kit.now)
        let finished = WorkoutFinisher.finish(after, now: Kit.now).workout
        #expect(finished.exercises.count == 1)
        let restored = WorkoutEditor.restoreSet(removed, from: entry, in: finished, now: Kit.now)
        #expect(restored.orderedExercises.map(\.exerciseID) == [chest, pulldown])
        #expect(restored.orderedExercises[0].sets.map(\.id) == [removed.id])
    }

    @Test("A forgotten end is offered as the time of the last set")
    func suggestedEnd() {
        var workout = done()
        workout.endedAt = nil
        let last = workout.startedAt.addingTimeInterval(400)
        #expect(WorkoutTimes.suggestedEnd(for: workout, now: Kit.now) == last)
        #expect(WorkoutTimes.suggestedEnd(for: workout, now: last.addingTimeInterval(600)) == nil)
        // A walk after the last set counts as well.
        let walk = last.addingTimeInterval(1_200)
        workout.cardio = [CardioRecord(workoutID: workout.id, date: walk, type: "walk", minutes: 10, updatedAt: walk)]
        #expect(WorkoutTimes.suggestedEnd(for: workout, now: Kit.now) == walk)
    }

    @Test("Whether the sets hold a suggested increase")
    func holdsIncrease() {
        var entry = Kit.entry(chest, [Kit.set(40, 10, done: false), Kit.set(40, 10, done: false)])
        #expect(entry.holdsIncrease(loadType: .total), "Nothing is suggested")
        entry.suggestion = Suggestion(kind: .increase, weightKg: 42.5, reason: .unspecified)
        #expect(!entry.holdsIncrease(loadType: .total))
        entry.sets[0].weightKg = 42.5
        #expect(entry.holdsIncrease(loadType: .total))
        entry.sets[0].weightKg = 50
        #expect(entry.holdsIncrease(loadType: .total))
        #expect(!entry.holdsIncrease(loadType: .assistance), "More help is no step up")
        entry.sets[0].weightKg = nil
        #expect(!entry.holdsIncrease(loadType: .total))
    }
}

@Suite("Later sets follow a change")
struct SetFollowUpTests {
    private func workout(_ sets: [SetRecord]) -> WorkoutRecord {
        Kit.workout(day: 0, status: .open, [Kit.entry(chest, sets)])
    }

    private func weights(_ workout: WorkoutRecord) -> [Double?] {
        workout.exercises[0].orderedSets.map(\.weightKg)
    }

    @Test("Open sets with the same weight follow, warm-ups, done and different ones do not")
    func follow() {
        let start = workout([
            Kit.set(40, 10, type: .warmup, done: false),
            Kit.set(40, 12, done: false),
            Kit.set(40, 12, done: false),
            Kit.set(35, 12, done: false),
            Kit.set(40, 12, done: true),
            Kit.set(40, 10, done: false),
        ])
        let id = start.exercises[0].orderedSets[1].id
        let change = WorkoutEditor.changeSet(id, to: .weight(42.5), in: start, now: Kit.now)
        #expect(weights(change.workout) == [40, 42.5, 42.5, 35, 40, 42.5])
        let reverted = WorkoutEditor.revert(change.followUp!, in: change.workout, now: Kit.now)
        #expect(weights(reverted) == [40, 42.5, 40, 35, 40, 40])
    }

    @Test("Blank sets of a first time are filled, and two changes undo as one")
    func blankAndMerge() {
        let start = workout([Kit.set(nil, nil, done: false), Kit.set(nil, nil, done: false)])
        let id = start.exercises[0].orderedSets[0].id
        let first = WorkoutEditor.changeSet(id, to: .weight(20), in: start, now: Kit.now)
        let second = WorkoutEditor.changeSet(id, to: .weight(22.5), in: first.workout, now: Kit.now)
        #expect(weights(second.workout) == [22.5, 22.5])
        let merged = first.followUp!.merging(second.followUp!)
        #expect(weights(WorkoutEditor.revert(merged, in: second.workout, now: Kit.now)) == [22.5, nil])
    }

    @Test("Reps follow reps only; a warm-up moves nothing")
    func reps() {
        let start = workout([Kit.set(40, 12, done: false), Kit.set(45, 12, done: false)])
        let id = start.exercises[0].orderedSets[0].id
        let change = WorkoutEditor.changeSet(id, to: .reps(11), in: start, now: Kit.now)
        #expect(change.workout.exercises[0].orderedSets.map(\.reps) == [11, 11])
        #expect(weights(change.workout) == [40, 45])
        let warm = workout([Kit.set(20, 10, type: .warmup, done: false), Kit.set(20, 10, type: .warmup, done: false)])
        let warmID = warm.exercises[0].orderedSets[0].id
        #expect(WorkoutEditor.changeSet(warmID, to: .weight(25), in: warm, now: Kit.now).followUp == nil)
    }
}

@Suite("Usual duration")
struct UsualDurationTests {
    private func session(_ day: Int, minutes: Double) -> WorkoutRecord {
        var workout = Kit.simple(day: day, weight: 40, reps: [10])
        workout.planDayID = SessionKit.upperA
        workout.endedAt = workout.startedAt.addingTimeInterval(minutes * 60)
        return workout
    }

    @Test("Median of the last sessions")
    func median() {
        let history = [session(-30, minutes: 90), session(-21, minutes: 50), session(-14, minutes: 44),
                       session(-7, minutes: 48), session(-3, minutes: 700)]
        let result = UsualDuration.of(
            planDay: SessionKit.chestDay, exercises: SessionKit.library, history: history, now: Kit.now
        )
        #expect(result?.minutes == 49)
        #expect(result?.basis == .history(sessions: 4))
    }

    @Test("Without history an estimate from sets and rest")
    func estimate() {
        // 3 + 2 + 2 sets of 45 s, rests 3 × 150 + 2 × 90 + 1 × 90 (none after the last) = 1035 s.
        let day = SessionKit.standardDay
        let result = UsualDuration.of(
            planDay: day, exercises: SessionKit.library, history: [session(-7, minutes: 45)], now: Kit.now
        )
        #expect(result?.basis == .estimate)
        #expect(result?.isEstimate == true)
        #expect((result?.minutes ?? 0) % 5 == 0)
        #expect(UsualDuration.of(planDay: SessionKit.planDay([]), exercises: SessionKit.library,
                                 history: [], now: Kit.now) == nil)
    }
}

@Suite("Highlight of the day")
struct DayHighlightTests {
    private func highlight(_ history: [WorkoutRecord]) -> DayHighlight? {
        let workout = SessionKit.start(SessionKit.standardDay, history: history)
        return DayHighlight.of(
            entries: workout.exercises, planDayID: SessionKit.upperA, exercises: SessionKit.library,
            history: history, now: SessionKit.now
        )
    }

    @Test("An increase that is due wins")
    func due() {
        #expect(highlight(SessionKit.increaseHistory)
            == .increaseDue(exerciseID: SessionKit.chestPress, weightKg: 42.5, previousWeightKg: 40))
    }

    @Test("Otherwise the one closest to going up")
    func close() {
        let history = [Kit.workout(day: -7, planDay: SessionKit.upperA, [
            Kit.entry(SessionKit.chestPress, Kit.sets(40, [10, 10, 10])),
            Kit.entry(SessionKit.latPulldown, Kit.sets(50, [10, 9]), planned: 2, repMin: 8, repMax: 10),
        ])]
        guard case let .closeToIncrease(id, weight, missing, _) = highlight(history) else {
            Issue.record("no close highlight")
            return
        }
        #expect(id == SessionKit.latPulldown)
        #expect(weight == 50)
        #expect(missing == 1)
    }

    @Test("Otherwise the first never done")
    func first() {
        #expect(highlight([]) == .firstTime(exerciseID: SessionKit.chestPress))
    }
}

@Suite("After a workout")
struct WorkoutComparisonTests {
    private func workout(_ day: Int, _ entries: [(UUID, Double?, [Int?])], isDeload: Bool = false) -> WorkoutRecord {
        Kit.workout(day: day, isDeload: isDeload, entries.map { Kit.entry($0.0, Kit.sets($0.1, $0.2)) })
    }

    @Test("More weight, more reps, less and first time")
    func outcomes() {
        let history = [workout(-7, [(chest, 40, [10, 10]), (pulldown, 50, [10, 10])])]
        let now = workout(0, [(chest, 42.5, [8, 8]), (pulldown, 50, [10, 9]), (row, 20, [10])])
        let result = WorkoutComparison.of(workout: now, history: history + [now], exercises: library)
        #expect(result.exercises.map(\.outcome) == [.moreWeight, .less, .firstTime])
        #expect(result.moreCount == 1)
        #expect(result.comparedCount == 2)
        #expect(result.bestRecord?.kind == .heaviestWeight)
        #expect(result.bestRecord?.exerciseID == chest)
    }

    @Test("Less assistance is more")
    func assistance() {
        let assisted = [Kit.exercise(chest, loadType: .assistance)]
        let history = [workout(-7, [(chest, 30, [8])])]
        let result = WorkoutComparison.of(
            workout: workout(0, [(chest, 25, [8])]), history: history, exercises: assisted
        )
        #expect(result.exercises.map(\.outcome) == [.moreWeight])
    }

    @Test("A lighter week is not compared")
    func deload() {
        let history = [workout(-7, [(chest, 40, [10])])]
        let result = WorkoutComparison.of(
            workout: workout(0, [(chest, 35, [10])], isDeload: true), history: history, exercises: library
        )
        #expect(result.comparedCount == 0)
    }
}

@Suite("How am I doing")
struct ProgressReportTests {
    private func history(_ weights: [UUID: [Double]]) -> [WorkoutRecord] {
        (0..<5).map { index in
            Kit.workout(day: -29 + index * 7, weights.sorted { $0.key.uuidString < $1.key.uuidString }.compactMap { id, values in
                index < values.count ? Kit.entry(id, Kit.sets(values[index], [10, 10])) : nil
            })
        }
    }

    private func strength(_ weights: [UUID: [Double]]) -> ProgressReport.Strength {
        ProgressReport.strength(workouts: history(weights), exercises: library, now: Kit.now, calendar: utc)
    }

    @Test("Stronger, steady, less")
    func verdicts() {
        let up = [40.0, 40, 42.5, 42.5, 45]
        let flat = [50.0, 50, 50, 50, 50]
        let down = [30.0, 30, 27.5, 27.5, 25]
        let stronger = strength([chest: up, pulldown: up, row: flat])
        #expect(stronger.verdict == .stronger)
        #expect(stronger.wentUp.count == 2 && stronger.comparedCount == 3)
        #expect(strength([chest: flat, pulldown: up, row: down]).verdict == .steady)
        #expect(strength([chest: down, pulldown: down, row: flat]).verdict == .less)
    }

    @Test("One lucky day does not make a verdict, and thin data makes none")
    func thin() {
        let spike = [40.0, 40, 45, 40, 40]
        #expect(strength([chest: spike, pulldown: spike, row: spike]).verdict == .steady)
        let thin = strength([chest: [40, 45, 50], pulldown: [40, 45, 50], row: [40, 45, 50]])
        #expect(thin.verdict == .notEnoughData)
        #expect(thin.exercisesNeeded == 3)
    }

    private func plan(days: Int) -> PlanRecord {
        PlanRecord(name: "P", isActive: true, days: (0..<days).map {
            PlanDayRecord(name: "D\($0)", colorHex: "#C8202F", sortOrder: $0, updatedAt: Fixed.now)
        }, updatedAt: Fixed.now)
    }

    @Test("Attendance counts finished weeks since the first log only")
    func attendance() {
        // Fixed.now is a Thursday; weeks start on Sunday.
        let days = [-18, -16, -11, -9, -4, -2, 0]
        let workouts = days.map { Kit.simple(day: $0, weight: 40, reps: [10]) }
        let result = ProgressReport.attendance(
            workouts: workouts, plan: plan(days: 2), now: Kit.now, calendar: utc, firstWeekday: 1
        )
        #expect(result.weeks == 2)
        #expect(result.done == 4)
        #expect(result.planned == 4)
        #expect(result.doneThisWeek == 3)
        #expect(result.verdict == .onPlan)
        let new = ProgressReport.attendance(
            workouts: [Kit.simple(day: -4, weight: 40, reps: [10])], plan: plan(days: 2), now: Kit.now,
            calendar: utc, firstWeekday: 1
        )
        #expect(new.verdict == .notEnoughData)
        #expect(new.planned == 0)
    }

    private func weighIn(_ day: Int, _ value: Double) -> BodyMeasurementRecord {
        BodyMeasurementRecord(date: Kit.day(day), kind: .weight, value: value, updatedAt: Fixed.now)
    }

    @Test("Body weight compares averages at least three weeks apart")
    func bodyWeight() {
        let recent = [weighIn(0, 79), weighIn(-2, 79.2)]
        let earlier = [weighIn(-42, 80.4), weighIn(-44, 80.2)]
        let result = ProgressReport.bodyWeight(measurements: recent + earlier, now: Kit.now, calendar: utc)
        #expect(result.verdict == .down)
        #expect(abs((result.changeKg ?? 0) + 1.2) < 0.001)
        #expect(ProgressReport.bodyWeight(measurements: recent, now: Kit.now, calendar: utc).verdict
            == .notEnoughData(.longerHistory))
        #expect(ProgressReport.bodyWeight(measurements: [weighIn(0, 79)], now: Kit.now, calendar: utc).verdict
            == .notEnoughData(.recentWeighIns))
    }

    @Test("Sets per muscle group for any period follow the weekly rule")
    func muscles() {
        let workouts = [Kit.simple(day: -1, weight: 40, reps: [10, 10]), Kit.simple(day: -20, weight: 40, reps: [10])]
        let today = DayKey(Kit.now, calendar: utc)
        let result = WeeklyReview.setsPerMuscleGroup(
            from: today.adding(days: -6), through: today, workouts: workouts, exercises: library, calendar: utc
        )
        #expect(result.first { $0.muscleGroup == .chest }?.workingSets == 2)
    }
}
