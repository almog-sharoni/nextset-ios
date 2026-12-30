import Foundation

/// How long a workout of a plan day usually takes.
///
/// - With at least ``minimumSessions`` finished workouts of the day: the median duration of the last
///   ``sessionWindow`` of them. Durations under 5 minutes or over 4 hours (a test, a forgotten end)
///   are not sessions.
/// - Otherwise an **estimate** from the plan: ``secondsPerSet`` for every planned set and the rest
///   time after every set but the last; in a superset one rest (the longest) per round. Rounded to
///   5 minutes.
public struct UsualDuration: Hashable, Sendable {
    public enum Basis: Hashable, Sendable {
        /// The median of this many sessions.
        case history(sessions: Int)
        /// From sets and rest times: the screen has to say it is an estimate.
        case estimate
    }

    public var seconds: TimeInterval
    public var basis: Basis

    public var minutes: Int { Int((seconds / 60).rounded()) }
    public var isEstimate: Bool { basis == .estimate }

    public static let minimumSessions = 3
    public static let sessionWindow = 5
    public static let secondsPerSet = 45
    private static let believable: ClosedRange<TimeInterval> = 300...14_400

    /// `nil` when there is no history and the day has no sets.
    public static func of(
        planDay: PlanDayRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        now: Date
    ) -> UsualDuration? {
        let durations = History.chronological(history, before: now)
            .filter { $0.planDayID == planDay.id }
            .compactMap(\.duration)
            .filter { believable.contains($0) }
            .suffix(sessionWindow)
        if durations.count >= minimumSessions {
            let sorted = durations.sorted()
            let middle = sorted.count / 2
            let median = sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
            return UsualDuration(seconds: median, basis: .history(sessions: sorted.count))
        }

        let library = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        var total = 0
        var lastRest = 0
        var seenGroups: Set<Int> = []
        let items = planDay.orderedItems.filter { library[$0.exerciseID] != nil }
        for item in items {
            var members = [item]
            if let group = item.supersetGroup {
                guard seenGroups.insert(group).inserted else { continue }
                members = items.filter { $0.supersetGroup == group }
            }
            let rounds = members.map { max(0, $0.plannedSets) }.max() ?? 0
            let sets = members.reduce(0) { $0 + max(0, $1.plannedSets) }
            guard sets > 0 else { continue }
            let rest = members.compactMap { member in
                library[member.exerciseID].map { max(0, member.restSeconds(for: $0)) }
            }.max() ?? 0
            total += sets * secondsPerSet + rounds * rest
            lastRest = rest
        }
        guard total > 0 else { return nil }
        let step = 300.0
        let seconds = max(step, ((Double(total - lastRest)) / step).rounded() * step)
        return UsualDuration(seconds: seconds, basis: .estimate)
    }
}
