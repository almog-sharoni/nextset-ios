import Foundation
import LiftCore

/// Which workouts of an exercise may be set side by side (docs/DESIGN.md 6.3). An exercise is often done on a hard day
/// and on an easy one; comparing the one with the other says nothing about getting stronger. Pure functions.
enum FairComparison {
    /// One session as strength: the top weight, then the best reps at it, then the reps at it in total (the order of
    /// the progress report in LiftCore).
    struct Strength {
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

        func isBelow(_ other: Strength) -> Bool {
            if !Units.isSameWeight(weight, other.weight) {
                return lessIsBetter ? weight > other.weight : weight < other.weight
            }
            return (bestReps, totalReps) < (other.bestReps, other.totalReps)
        }
    }

    /// Two sessions a change may be measured between.
    struct Pair {
        var before: ExerciseSession
        var after: ExerciseSession
        var loadType: LoadType

        var isUp: Bool {
            Strength(before, loadType: loadType).isBelow(Strength(after, loadType: loadType))
        }
    }

    /// The pair of the sessions of one exercise (oldest first). Lighter weeks, days of not feeling well and sessions
    /// without a weight and reps are left out. From four sessions on, the better of the first two stands against the
    /// better of the last two. With two or three, the first and the last count only when both are the same workout of
    /// the plan (or neither is one of the plan). Otherwise `nil`: nothing fair to say.
    static func pair(_ sessions: [ExerciseSession], loadType: LoadType) -> Pair? {
        let counted = sessions.filter { !$0.isDeload && !$0.notFeelingWell && !$0.scoredSets.isEmpty }
        guard counted.count >= 2, let first = counted.first, let last = counted.last else { return nil }
        guard counted.count >= 4 else {
            return first.planDayID == last.planDayID ? Pair(before: first, after: last, loadType: loadType) : nil
        }
        func isBelow(_ a: ExerciseSession, _ b: ExerciseSession) -> Bool {
            Strength(a, loadType: loadType).isBelow(Strength(b, loadType: loadType))
        }
        // Of two equal ones: the earlier at the start, the later at the end.
        let before = isBelow(counted[0], counted[1]) ? counted[1] : counted[0]
        let after = isBelow(last, counted[counted.count - 2]) ? counted[counted.count - 2] : last
        return Pair(before: before, after: after, loadType: loadType)
    }

    /// How a week of the chart is counted: 0 for the seven days that end with the day of `newest`, 1 for the seven
    /// before them, and so on. The last window is always whole.
    static func window(of date: Date, newest: Date, calendar: Calendar) -> Int {
        DayKey(date, calendar: calendar).days(to: DayKey(newest, calendar: calendar)) / 7
    }

    /// One point for each seven days, the best of them, oldest first. A lighter week counts only when its window has
    /// nothing else. Of equal values the one with more reps, then the later one.
    /// - Parameters:
    ///   - points: Sessions with a value, oldest first.
    ///   - newest: The day the windows are counted back from.
    static func weekly(
        _ points: [ExerciseSeriesPoint], newest: Date, lowerIsBetter: Bool, calendar: Calendar,
        value: (ExerciseSeriesPoint) -> Double?
    ) -> [ExerciseSeriesPoint] {
        var best: [Int: ExerciseSeriesPoint] = [:]
        for point in points {
            guard let new = value(point) else { continue }
            let key = window(of: point.date, newest: newest, calendar: calendar)
            guard let old = best[key], let current = value(old) else {
                best[key] = point
                continue
            }
            if point.isDeload != old.isDeload {
                if old.isDeload { best[key] = point }
            } else if new != current {
                if lowerIsBetter ? new < current : new > current { best[key] = point }
            } else if (point.repsAtTopWeight ?? 0) >= (old.repsAtTopWeight ?? 0) {
                best[key] = point
            }
        }
        return best.values.sorted { $0.date < $1.date }
    }

    /// The newest session of an exercise and the one it is compared with: the time before of the same workout of the
    /// plan, and when there is none the time before anywhere. Lighter weeks are never compared with.
    struct LastTime {
        var newest: ExerciseSession
        /// `nil` when there is nothing fair to compare with, also when the newest session is a lighter week.
        var before: ExerciseSession?
        /// Sessions with a set that is not a warm-up.
        var count: Int
    }

    static func lastTime(of exerciseID: UUID, in history: [WorkoutRecord]) -> LastTime? {
        let sessions = History.sessions(of: exerciseID, in: history)
            .filter { session in session.sets.contains { $0.type != .warmup } }
        guard let newest = sessions.last else { return nil }
        let before = newest.isDeload ? nil : History.lastSession(
            of: exerciseID, planDayID: newest.planDayID, in: history, before: newest.date, includeDeloads: false
        )?.session
        return LastTime(newest: newest, before: before, count: sessions.count)
    }
}
