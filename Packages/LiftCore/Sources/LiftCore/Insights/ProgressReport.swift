import Foundation

/// "How am I doing?": strength, attendance and body weight over the last 8 weeks
/// (``windowDays`` days ending today). Typed values only; nothing is claimed from thin data.
public struct ProgressReport: Hashable, Sendable {
    public static let windowDays = 56

    public var strength: Strength
    public var attendance: Attendance
    public var bodyWeight: BodyWeight

    // MARK: Strength

    /// An exercise is **comparable** when it has at least ``Strength/minimumSessions`` sessions in
    /// the window (lighter weeks and "not feeling well" days left out), the first and the last of
    /// them at least ``Strength/minimumSpanDays`` days apart and the last one within
    /// ``Strength/recentDays`` days. The better of its first two sessions is compared with the better
    /// of its last two, so that one bad or lucky day does not decide: top weight first (for
    /// assistance less is better), then reps in the best set, then reps in total at that weight.
    ///
    /// The verdict needs ``Strength/minimumExercises`` comparable exercises. **Stronger**: at least
    /// half went up and more went up than down. **Less**: at least half went down and more went down
    /// than up. Otherwise **steady**.
    public struct Strength: Hashable, Sendable {
        public enum Verdict: Hashable, Sendable {
            case stronger
            case steady
            case less
            case notEnoughData
        }

        public static let minimumSessions = 4
        public static let minimumSpanDays = 21
        public static let recentDays = 28
        public static let minimumExercises = 3

        public var verdict: Verdict
        public var wentUp: [UUID]
        public var stayed: [UUID]
        public var wentDown: [UUID]

        public var comparedCount: Int { wentUp.count + stayed.count + wentDown.count }
        /// How many more exercises need enough sessions before there is a verdict; 0 when there is one.
        public var exercisesNeeded: Int { max(0, Self.minimumExercises - comparedCount) }
    }

    // MARK: Attendance

    /// Done of planned over the finished calendar weeks of the window; the running week is reported
    /// apart. Weeks before the first logged workout do not count, and the week of the first log counts
    /// only when it was complete (a start in mid-week is not a miss). Extra workouts of one week do
    /// not make up for another. Planned is what the active plan asks **now**.
    ///
    /// **On plan**: 85 % or more; **most**: 60 % or more; else **behind**. Needs
    /// ``Attendance/minimumWeeks`` counted weeks.
    public struct Attendance: Hashable, Sendable {
        public enum Verdict: Hashable, Sendable {
            case onPlan
            case most
            case behind
            case noPlan
            case notEnoughData
        }

        public static let minimumWeeks = 2

        public var verdict: Verdict
        public var done: Int
        public var planned: Int
        public var weeks: Int
        public var doneThisWeek: Int
        public var plannedPerWeek: Int

        public var weeksNeeded: Int { max(0, Self.minimumWeeks - weeks) }
    }

    // MARK: Body weight

    /// Averages only: the 7-day average ending today against the oldest 7-day average of the window
    /// that ends at least ``BodyWeight/minimumGapDays`` days earlier. Both need weigh-ins on two
    /// days. A change under ``BodyWeight/steadyKg`` is **steady**. "Up" and "down" are facts, not
    /// praise: the goal is judged by ``Trend``.
    public struct BodyWeight: Hashable, Sendable {
        public enum Verdict: Hashable, Sendable {
            case up
            case down
            case steady
            case notEnoughData(Missing)
        }

        public enum Missing: Hashable, Sendable {
            /// Fewer than two days with a weigh-in in the last 7 days.
            case recentWeighIns
            /// No earlier average at least three weeks back.
            case longerHistory
        }

        public static let minimumGapDays = 21
        public static let steadyKg = 0.5

        public var verdict: Verdict
        public var averageKg: Double?
        public var earlierAverageKg: Double?
        /// `averageKg` minus `earlierAverageKg`.
        public var changeKg: Double?
        /// Days between the ends of the two averages.
        public var days: Int?
    }

    // MARK: Making it

    public static func make(
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        plan: PlanRecord?,
        measurements: [BodyMeasurementRecord],
        now: Date,
        calendar: Calendar,
        firstWeekday: Int
    ) -> ProgressReport {
        ProgressReport(
            strength: strength(workouts: workouts, exercises: exercises, now: now, calendar: calendar),
            attendance: attendance(
                workouts: workouts, plan: plan, now: now, calendar: calendar, firstWeekday: firstWeekday
            ),
            bodyWeight: bodyWeight(measurements: measurements, now: now, calendar: calendar)
        )
    }

    public static func strength(
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        now: Date,
        calendar: Calendar
    ) -> Strength {
        let gregorian = DayKey.gregorian(matching: calendar)
        let today = DayKey(now, gregorian: gregorian)
        let firstDay = today.adding(days: -(windowDays - 1))
        let window = History.chronological(workouts).filter {
            let day = DayKey($0.startedAt, gregorian: gregorian)
            return day >= firstDay && day <= today && !$0.isDeload && !$0.notFeelingWell
        }
        var result = Strength(verdict: .notEnoughData, wentUp: [], stayed: [], wentDown: [])
        var seen: Set<UUID> = []
        for exercise in exercises where seen.insert(exercise.id).inserted {
            let loadType = exercise.loadType
            let sessions = History.sessions(of: exercise.id, in: window)
                .filter { $0.topWeightKg(loadType: loadType) != nil }
            guard sessions.count >= Strength.minimumSessions,
                  let first = sessions.first, let last = sessions.last
            else { continue }
            let lastDay = DayKey(last.date, gregorian: gregorian)
            guard DayKey(first.date, gregorian: gregorian).days(to: lastDay) >= Strength.minimumSpanDays,
                  lastDay.days(to: today) <= Strength.recentDays
            else { continue }
            let early = sessions.prefix(2).map { Score($0, loadType: loadType) }
            let late = sessions.suffix(2).map { Score($0, loadType: loadType) }
            let before = early.max { $0.isBelow($1) }!
            let after = late.max { $0.isBelow($1) }!
            if before.isBelow(after) {
                result.wentUp.append(exercise.id)
            } else if after.isBelow(before) {
                result.wentDown.append(exercise.id)
            } else {
                result.stayed.append(exercise.id)
            }
        }
        let compared = result.comparedCount
        guard compared >= Strength.minimumExercises else { return result }
        let up = result.wentUp.count
        let down = result.wentDown.count
        if up * 2 >= compared && up > down {
            result.verdict = .stronger
        } else if down * 2 >= compared && down > up {
            result.verdict = .less
        } else {
            result.verdict = .steady
        }
        return result
    }

    /// One session as strength: top weight, then reps.
    private struct Score {
        var weight: Double
        var bestReps: Int
        var totalReps: Int
        var lessIsBetter: Bool

        init(_ session: ExerciseSession, loadType: LoadType) {
            let top = session.topWeightKg(loadType: loadType) ?? 0
            let reps = session.scoredSets
                .filter { Units.isSameWeight($0.weightKg ?? .nan, top) }
                .compactMap(\.reps)
            weight = top
            bestReps = reps.max() ?? 0
            totalReps = reps.reduce(0, +)
            lessIsBetter = loadType.lessWeightIsProgress
        }

        func isBelow(_ other: Score) -> Bool {
            if !Units.isSameWeight(weight, other.weight) {
                return lessIsBetter ? weight > other.weight : weight < other.weight
            }
            return (bestReps, totalReps) < (other.bestReps, other.totalReps)
        }
    }

    public static func attendance(
        workouts: [WorkoutRecord],
        plan: PlanRecord?,
        now: Date,
        calendar: Calendar,
        firstWeekday: Int
    ) -> Attendance {
        let gregorian = DayKey.gregorian(matching: calendar)
        let thisWeek = Schedule.week(containing: now, calendar: calendar, firstWeekday: firstWeekday)
        let done = History.chronological(workouts)
        let days = done.map { DayKey($0.startedAt, gregorian: gregorian) }
        let perWeek = plan?.days.count ?? 0
        var result = Attendance(
            verdict: .noPlan, done: 0, planned: 0, weeks: 0,
            doneThisWeek: days.count { thisWeek.contains($0) }, plannedPerWeek: perWeek
        )
        guard perWeek > 0 else { return result }
        result.verdict = .notEnoughData
        guard let first = days.first else { return result }
        let windowStart = DayKey(now, gregorian: gregorian).adding(days: -(windowDays - 1))
        for back in 1...(windowDays / 7) {
            let week = thisWeek.adding(weeks: -back)
            // A week is judged only as a whole: it has to lie inside the window or end inside it.
            guard week.lastDay >= windowStart, week.lastDay >= first else { break }
            let count = days.count { week.contains($0) }
            if week.contains(first), count < perWeek { break }
            result.weeks += 1
            result.done += min(count, perWeek)
            result.planned += perWeek
        }
        guard result.weeks >= Attendance.minimumWeeks else { return result }
        let share = Double(result.done) / Double(result.planned)
        result.verdict = share >= 0.85 ? .onPlan : share >= 0.6 ? .most : .behind
        return result
    }

    public static func bodyWeight(
        measurements: [BodyMeasurementRecord],
        now: Date,
        calendar: Calendar
    ) -> BodyWeight {
        let gregorian = DayKey.gregorian(matching: calendar)
        let today = DayKey(now, gregorian: gregorian)
        let daily = Trend.dailyWeights(measurements, calendar: gregorian)
        func average(endingOn day: DayKey) -> Double? {
            let window = Trend.window(endingOn: day, dailyWeights: daily)
            return window.daysWithData >= Trend.minimumDaysPerWindow ? window.averageKg : nil
        }
        var result = BodyWeight(
            verdict: .notEnoughData(.recentWeighIns),
            averageKg: average(endingOn: today), earlierAverageKg: nil, changeKg: nil, days: nil
        )
        guard let latest = result.averageKg else { return result }
        result.verdict = .notEnoughData(.longerHistory)
        // The oldest whole 7-day window of the period first.
        var back = windowDays - Trend.windowDays
        while back >= BodyWeight.minimumGapDays {
            if let earlier = average(endingOn: today.adding(days: -back)) {
                let change = latest - earlier
                result.earlierAverageKg = earlier
                result.changeKg = change
                result.days = back
                result.verdict = abs(change) < BodyWeight.steadyKg ? .steady : change > 0 ? .up : .down
                break
            }
            back -= 1
        }
        return result
    }
}
