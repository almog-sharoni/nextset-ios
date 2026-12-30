import Foundation

// WeeklyReview (ARCHITECTURE 3.2, Release 2): "sets per muscle group, workouts done, cardio, weight
// trend and lifts that have stalled" for one calendar week.
//
// What belongs to a week is decided by `Schedule`'s week math: a workout belongs to the local day
// it was started on, a cardio entry to the local day of its date. Like everywhere in `History`,
// only finished workouts and only sets marked done are counted.
//
// A review of a past week is stable: nothing that happened after the week's last day is read for
// the sets, the workouts, the cardio or the stalled lifts, and the weight trend is read on the
// week's last day.
//
// Stalled lifts. A lift has stalled when its last three counted sessions show no improvement:
//
// - A counted session is a finished workout, not in a planned lighter week, in which the exercise
//   has at least one scored set (done, not a warm-up, with a weight and reps). A lighter week is
//   left out because it is lighter on purpose; a session without recorded weights says nothing.
// - The oldest of the three is the baseline. A later session is an improvement when its top weight
//   is better (heavier; for assistance exercises lighter), or, at the same top weight, it has more
//   reps in its best set or more reps over all its sets at that weight, or its best estimated
//   one-rep max is higher. The total counts because double progression fills the later sets first
//   (12/10/9, then 12/11/10, then 12/12/11 at one weight is steady progress, although the best set
//   stays at 12). Assistance exercises have no estimated one-rep max, so for them only weight and
//   reps count.
// - The lift has stalled when neither of the two later sessions improves on the baseline.
// - Fewer than three counted sessions is never "stalled".
// - Only exercises trained in the last four weeks are looked at: the newest counted session must
//   belong to the review week or one of the three weeks before it. Archived exercises and exercises
//   that are not in the library are left out.

// MARK: - Values

/// The working sets done for one muscle group in a week.
public struct MuscleGroupSets: Hashable, Sendable, Identifiable {
    /// The muscle group.
    public var muscleGroup: MuscleGroup
    /// The number of working sets marked done. Warm-up, drop and failure sets are not counted.
    public var workingSets: Int

    /// The muscle group.
    public var id: MuscleGroup { muscleGroup }

    /// Creates a count.
    public init(muscleGroup: MuscleGroup, workingSets: Int) {
        self.muscleGroup = muscleGroup
        self.workingSets = workingSets
    }
}

/// The cardio of a week against the weekly target.
public struct WeeklyCardio: Hashable, Sendable {
    /// The minutes of cardio done: the sum of the entries that have a duration. `nil` when no entry
    /// has one (missing is not zero).
    public var minutes: Double?
    /// The weekly target from ``GoalRecord/weeklyCardioMinutes``; `nil` when no positive target is set.
    public var targetMinutes: Int?
    /// The number of cardio entries in the week.
    public var entryCount: Int
    /// The number of entries without a duration. When not `0`, ``minutes`` is a lower bound.
    public var entriesWithoutMinutes: Int

    /// The minutes left to reach the target, never negative; `nil` without a target. With nothing
    /// recorded the whole target is left.
    public var remainingMinutes: Double? {
        targetMinutes.map { max(0, Double($0) - (minutes ?? 0)) }
    }

    /// Whether the minutes done have reached the target; `nil` without a target.
    public var isMet: Bool? {
        targetMinutes.map { (minutes ?? 0) >= Double($0) }
    }

    /// Creates the value. Normally produced by ``WeeklyReview``.
    public init(minutes: Double?, targetMinutes: Int?, entryCount: Int, entriesWithoutMinutes: Int) {
        self.minutes = minutes
        self.targetMinutes = targetMinutes
        self.entryCount = entryCount
        self.entriesWithoutMinutes = entriesWithoutMinutes
    }
}

/// A lift that has stalled: its last three counted sessions show no improvement.
public struct StalledLift: Hashable, Sendable, Identifiable {
    /// The exercise.
    public var exercise: ExerciseRecord
    /// The sessions that were compared, oldest first. The first one is the baseline.
    public var sessions: [ExerciseSeriesPoint]

    /// The exercise's id.
    public var id: UUID { exercise.id }

    /// When the newest of the compared sessions was started; `nil` only for an empty list.
    public var lastTrained: Date? { sessions.last?.date }

    /// The top weight of the newest compared session (for assistance exercises the least assistance).
    public var topWeightKg: Double? { sessions.last?.topWeightKg }

    /// Creates the value. Normally produced by ``WeeklyReview``.
    public init(exercise: ExerciseRecord, sessions: [ExerciseSeriesPoint]) {
        self.exercise = exercise
        self.sessions = sessions
    }
}

/// The review of one calendar week.
public struct WeeklyReviewSummary: Hashable, Sendable {
    /// The week reviewed.
    public var week: CalendarWeek
    /// The working sets done per muscle group: one entry for **every** ``MuscleGroup`` case, in the
    /// order of the cases, also when the count is `0` (a group that was not trained is part of the
    /// review).
    public var setsPerMuscleGroup: [MuscleGroupSets]
    /// Working sets done on exercises that are not in the library, so their muscle group is not
    /// known. They are in no entry of ``setsPerMuscleGroup``.
    public var unattributedWorkingSets: Int
    /// The finished workouts of the week, oldest first, whether from the plan or not.
    public var doneWorkoutIDs: [UUID]
    /// The plan days of the plan that have a finished workout in the week, in plan order.
    public var donePlanDayIDs: [UUID]
    /// The plan days of the plan without a finished workout in the week, in plan order.
    public var openPlanDayIDs: [UUID]
    /// The cardio of the week against the weekly target.
    public var cardio: WeeklyCardio
    /// The body-weight trend (``Trend``), read on the last day of the week, or today when the week
    /// is not over yet.
    public var weightTrend: WeightTrendSummary
    /// The lifts that have stalled, the most recently trained first.
    public var stalledLifts: [StalledLift]

    /// The number of finished workouts in the week, whether from the plan or not.
    public var workoutsDone: Int { doneWorkoutIDs.count }

    /// The number of workouts the plan has per week (its plan days); `0` without a plan.
    public var plannedWorkouts: Int { donePlanDayIDs.count + openPlanDayIDs.count }

    /// The number of the plan's workouts that were done in the week. A plan day done twice counts
    /// once, and a workout outside the plan does not count.
    public var plannedWorkoutsDone: Int { donePlanDayIDs.count }

    /// The number of working sets done in the week, over all exercises.
    public var totalWorkingSets: Int {
        setsPerMuscleGroup.reduce(unattributedWorkingSets) { $0 + $1.workingSets }
    }

    /// The muscle groups with at least one working set, in the order of ``MuscleGroup``'s cases.
    public var trainedMuscleGroups: [MuscleGroupSets] { setsPerMuscleGroup.filter { $0.workingSets > 0 } }

    /// The working sets done for one muscle group.
    public func workingSets(for muscleGroup: MuscleGroup) -> Int {
        setsPerMuscleGroup.first { $0.muscleGroup == muscleGroup }?.workingSets ?? 0
    }

    /// Creates a review. Normally produced by ``WeeklyReview``.
    public init(
        week: CalendarWeek,
        setsPerMuscleGroup: [MuscleGroupSets],
        unattributedWorkingSets: Int,
        doneWorkoutIDs: [UUID],
        donePlanDayIDs: [UUID],
        openPlanDayIDs: [UUID],
        cardio: WeeklyCardio,
        weightTrend: WeightTrendSummary,
        stalledLifts: [StalledLift]
    ) {
        self.week = week
        self.setsPerMuscleGroup = setsPerMuscleGroup
        self.unattributedWorkingSets = unattributedWorkingSets
        self.doneWorkoutIDs = doneWorkoutIDs
        self.donePlanDayIDs = donePlanDayIDs
        self.openPlanDayIDs = openPlanDayIDs
        self.cardio = cardio
        self.weightTrend = weightTrend
        self.stalledLifts = stalledLifts
    }
}

// MARK: - WeeklyReview

/// The weekly review. Pure functions; see the top of this file for the rules.
public enum WeeklyReview {
    /// The number of sessions a lift is judged on. With fewer it is never "stalled".
    public static let stallSessionCount = 3

    /// Only exercises trained in this many weeks, the review week included, can be "stalled".
    public static let stallLookbackWeeks = 4

    // MARK: The whole review

    /// The review of the week that contains `now`.
    /// - Parameters:
    ///   - plan: The active plan; `nil` when there is none.
    ///   - workouts: All workouts, in any order.
    ///   - exercises: The exercise library.
    ///   - cardio: The cardio entries that stand on their own. Cardio stored inside the workouts is
    ///     read from `workouts`; an entry given both ways is counted once.
    ///   - measurements: All body measurements; only weights are read.
    ///   - goal: The goal, if one is set (weekly cardio target, weight goal).
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday.
    public static func review(
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        cardio: [CardioRecord],
        measurements: [BodyMeasurementRecord],
        goal: GoalRecord?,
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = Schedule.defaultFirstWeekday
    ) -> WeeklyReviewSummary {
        review(
            week: Schedule.week(containing: now, calendar: calendar, firstWeekday: firstWeekday),
            plan: plan, workouts: workouts, exercises: exercises, cardio: cardio,
            measurements: measurements, goal: goal, now: now, calendar: calendar
        )
    }

    /// The review of a given week.
    /// - Parameters:
    ///   - week: The week to review.
    ///   - plan: The active plan; `nil` when there is none.
    ///   - workouts: All workouts, in any order.
    ///   - exercises: The exercise library.
    ///   - cardio: The cardio entries that stand on their own. Cardio stored inside the workouts is
    ///     read from `workouts`; an entry given both ways is counted once.
    ///   - measurements: All body measurements; only weights are read.
    ///   - goal: The goal, if one is set (weekly cardio target, weight goal).
    ///   - now: The current time. It only decides on which day the weight trend is read: today
    ///     while the week is not over, else the week's last day.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func review(
        week: CalendarWeek,
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        cardio: [CardioRecord],
        measurements: [BodyMeasurementRecord],
        goal: GoalRecord?,
        now: Date,
        calendar: Calendar
    ) -> WeeklyReviewSummary {
        let doneInWeek = doneWorkouts(workouts, in: week, calendar: calendar)
        let sets = workingSets(in: doneInWeek, exercises: exercises)
        let donePlanDays = Set(doneInWeek.compactMap(\.planDayID))
        let planDays = plan?.orderedDays ?? []
        return WeeklyReviewSummary(
            week: week,
            setsPerMuscleGroup: sets.perGroup,
            unattributedWorkingSets: sets.unattributed,
            doneWorkoutIDs: doneInWeek.map(\.id),
            donePlanDayIDs: planDays.filter { donePlanDays.contains($0.id) }.map(\.id),
            openPlanDayIDs: planDays.filter { !donePlanDays.contains($0.id) }.map(\.id),
            cardio: self.cardio(in: week, workouts: workouts, cardio: cardio, goal: goal, calendar: calendar),
            weightTrend: weightTrend(for: week, measurements: measurements, goal: goal, now: now, calendar: calendar),
            stalledLifts: stalledLifts(asOf: week, workouts: workouts, exercises: exercises, calendar: calendar)
        )
    }

    // MARK: The parts

    /// The working sets done per muscle group in a week: one entry for every ``MuscleGroup`` case,
    /// in the order of the cases, also when the count is `0`.
    ///
    /// Counted are sets of type ``SetType/working`` that are marked done, in finished workouts that
    /// belong to the week. The muscle group is the exercise's ``ExerciseRecord/muscleGroup``
    /// (archived exercises included: what was trained was trained). Sets of exercises that are not
    /// in `exercises` are in no entry.
    /// - Parameters:
    ///   - week: The week.
    ///   - workouts: All workouts, in any order.
    ///   - exercises: The exercise library.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func setsPerMuscleGroup(
        in week: CalendarWeek,
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar
    ) -> [MuscleGroupSets] {
        workingSets(in: doneWorkouts(workouts, in: week, calendar: calendar), exercises: exercises).perGroup
    }

    /// ``setsPerMuscleGroup(in:workouts:exercises:calendar:)`` for any period of days, both ends
    /// included. The same counting rule.
    public static func setsPerMuscleGroup(
        from firstDay: DayKey,
        through lastDay: DayKey,
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar
    ) -> [MuscleGroupSets] {
        let gregorian = DayKey.gregorian(matching: calendar)
        let inPeriod = History.chronological(workouts).filter {
            let day = DayKey($0.startedAt, gregorian: gregorian)
            return day >= firstDay && day <= lastDay
        }
        return workingSets(in: inPeriod, exercises: exercises).perGroup
    }

    /// The cardio of a week against the weekly target.
    ///
    /// Read are the entries of `cardio` and the cardio stored inside `workouts` (of any status: a
    /// cardio entry is a fact once it is logged). An entry with the same id in both, or twice, is
    /// counted once (the version with the newest `updatedAt`). An entry belongs to the local day of
    /// its ``CardioRecord/date``.
    ///
    /// Minutes that are missing, negative or not a finite number are not counted and reported in
    /// ``WeeklyCardio/entriesWithoutMinutes``. A target that is not positive is read as not set.
    /// The minutes are added up in a fixed order (by date, then id), so the total, and with it
    /// ``WeeklyCardio/isMet``, never depends on the order of the input or on the record ids.
    /// - Parameters:
    ///   - week: The week.
    ///   - workouts: All workouts, in any order.
    ///   - cardio: The cardio entries that stand on their own.
    ///   - goal: The goal, for ``GoalRecord/weeklyCardioMinutes``.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func cardio(
        in week: CalendarWeek,
        workouts: [WorkoutRecord],
        cardio: [CardioRecord],
        goal: GoalRecord?,
        calendar: Calendar
    ) -> WeeklyCardio {
        let gregorian = DayKey.gregorian(matching: calendar)
        var newest: [UUID: CardioRecord] = [:]
        for entry in cardio + workouts.flatMap(\.cardio) {
            if let known = newest[entry.id], known.updatedAt >= entry.updatedAt { continue }
            newest[entry.id] = entry
        }
        let inWeek = newest.values.filter { week.contains(DayKey($0.date, gregorian: gregorian)) }
        // Added smallest first: a floating-point sum depends on the order, a dictionary has none,
        // and an order by date or id would let two weeks with the same minutes differ.
        let known = inWeek.compactMap(\.minutes).filter { $0.isFinite && $0 >= 0 }.sorted()
        return WeeklyCardio(
            minutes: known.isEmpty ? nil : known.reduce(0, +),
            targetMinutes: goal?.weeklyCardioMinutes.flatMap { $0 > 0 ? $0 : nil },
            entryCount: inWeek.count,
            entriesWithoutMinutes: inWeek.count - known.count
        )
    }

    /// The lifts that have stalled as of a week (see the rules at the top of this file), the most
    /// recently trained first; lifts trained at the same instant are ordered by name, then id.
    ///
    /// Workouts started after the week's last day are not read, so the answer for a past week does
    /// not change later.
    /// - Parameters:
    ///   - week: The review week.
    ///   - workouts: All workouts, in any order. Only finished ones are read.
    ///   - exercises: The exercise library.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    public static func stalledLifts(
        asOf week: CalendarWeek,
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar
    ) -> [StalledLift] {
        let gregorian = DayKey.gregorian(matching: calendar)
        let lastDay = week.lastDay
        let firstRecentDay = week.adding(weeks: -(stallLookbackWeeks - 1)).firstDay
        let upToWeek = History.chronological(workouts).filter { DayKey($0.startedAt, gregorian: gregorian) <= lastDay }
        let recentlyTrained = Set(
            upToWeek
                .filter { DayKey($0.startedAt, gregorian: gregorian) >= firstRecentDay }
                .flatMap { $0.exercises.map(\.exerciseID) }
        )

        var seen: Set<UUID> = []
        var stalled: [StalledLift] = []
        for exercise in exercises where recentlyTrained.contains(exercise.id) && !exercise.isArchived {
            guard seen.insert(exercise.id).inserted else { continue }
            let counted = History.series(of: exercise.id, loadType: exercise.loadType, in: upToWeek)
                .filter { !$0.isDeload && $0.topWeightKg != nil && $0.repsAtTopWeight != nil }
            let lastSessions = Array(counted.suffix(stallSessionCount))
            guard lastSessions.count == stallSessionCount, let newest = lastSessions.last,
                  DayKey(newest.date, gregorian: gregorian) >= firstRecentDay,
                  isStalled(lastSessions, loadType: exercise.loadType)
            else { continue }
            stalled.append(StalledLift(exercise: exercise, sessions: lastSessions))
        }
        return stalled.sorted { lhs, rhs in
            let lhsDate = lhs.lastTrained ?? .distantPast
            let rhsDate = rhs.lastTrained ?? .distantPast
            if lhsDate != rhsDate { return lhsDate > rhsDate }
            if lhs.exercise.name != rhs.exercise.name { return lhs.exercise.name < rhs.exercise.name }
            return lhs.exercise.id.uuidString < rhs.exercise.id.uuidString
        }
    }

    /// Whether a run of sessions shows no improvement: none of the later sessions is better than
    /// the first one in top weight, in reps at the same top weight (best set or all sets together),
    /// or in estimated one-rep max.
    ///
    /// This is the comparison only. It does not check how many sessions there are or how old they
    /// are; ``stalledLifts(asOf:workouts:exercises:calendar:)`` does. Fewer than two sessions are
    /// never stalled.
    /// - Parameters:
    ///   - sessions: Chart points of one exercise, oldest first (``History/series(of:loadType:in:)``).
    ///   - loadType: The exercise's load type. For ``LoadType/assistance`` less weight is better.
    public static func isStalled(_ sessions: [ExerciseSeriesPoint], loadType: LoadType) -> Bool {
        guard sessions.count >= 2, let baseline = sessions.first else { return false }
        return !sessions.dropFirst().contains { isImprovement($0, over: baseline, loadType: loadType) }
    }

    /// Whether one session is better than an earlier one: a better top weight (heavier; for
    /// ``LoadType/assistance`` lighter); at the same top weight more reps in the best set
    /// (``ExerciseSeriesPoint/repsAtTopWeight``) or more reps over all sets at that weight
    /// (``ExerciseSeriesPoint/totalRepsAtTopWeight``); or a higher estimated one-rep max. A value
    /// that is missing on either side is not compared.
    /// - Parameters:
    ///   - session: The later session.
    ///   - baseline: The earlier session.
    ///   - loadType: The exercise's load type.
    public static func isImprovement(
        _ session: ExerciseSeriesPoint,
        over baseline: ExerciseSeriesPoint,
        loadType: LoadType
    ) -> Bool {
        if let weight = session.topWeightKg, let before = baseline.topWeightKg {
            if ProgressionEngine.isProgress(weight, over: before, loadType: loadType) { return true }
            if Units.isSameWeight(weight, before) {
                if let reps = session.repsAtTopWeight, let repsBefore = baseline.repsAtTopWeight, reps > repsBefore {
                    return true
                }
                if let total = session.totalRepsAtTopWeight, let totalBefore = baseline.totalRepsAtTopWeight,
                   total > totalBefore {
                    return true
                }
            }
        }
        if let estimate = session.bestE1RMKg, let before = baseline.bestE1RMKg,
           estimate > before + Units.weightToleranceKg {
            return true
        }
        return false
    }

    // MARK: Internals

    /// The finished workouts that belong to a day of `week`, oldest first.
    private static func doneWorkouts(_ workouts: [WorkoutRecord], in week: CalendarWeek, calendar: Calendar) -> [WorkoutRecord] {
        Schedule.workouts(workouts, in: week, calendar: calendar).filter(\.isDone)
    }

    /// The done working sets of `workouts` per muscle group (every case, in case order), and those
    /// of exercises that are not in the library.
    private static func workingSets(
        in workouts: [WorkoutRecord],
        exercises: [ExerciseRecord]
    ) -> (perGroup: [MuscleGroupSets], unattributed: Int) {
        let groups = Dictionary(exercises.map { ($0.id, $0.muscleGroup) }, uniquingKeysWith: { _, last in last })
        var counts: [MuscleGroup: Int] = [:]
        var unattributed = 0
        for workout in workouts {
            for entry in workout.exercises {
                let count = entry.doneWorkingSets.count
                if let group = groups[entry.exerciseID] {
                    counts[group, default: 0] += count
                } else {
                    unattributed += count
                }
            }
        }
        let perGroup = MuscleGroup.allCases.map { MuscleGroupSets(muscleGroup: $0, workingSets: counts[$0] ?? 0) }
        return (perGroup, unattributed)
    }

    /// The weight trend read on the last day of `week`, or today while the week is not over.
    private static func weightTrend(
        for week: CalendarWeek,
        measurements: [BodyMeasurementRecord],
        goal: GoalRecord?,
        now: Date,
        calendar: Calendar
    ) -> WeightTrendSummary {
        let today = DayKey(now, calendar: calendar)
        // Any instant of the week's last day reads the trend on that day; half a day after its
        // start is inside the day whatever the clocks do.
        let asOf = today <= week.lastDay ? now : week.lastDay.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        return Trend.weightSummary(measurements: measurements, goal: goal, now: asOf, calendar: calendar)
    }
}
