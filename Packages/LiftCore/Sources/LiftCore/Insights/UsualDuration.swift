import Foundation

/// How long a workout of a plan day usually takes (docs/DESIGN.md 6.1): the one rule for every screen that says it.
///
/// - With finished workouts of the day: the mean of the last ``sessionWindow`` of them. Durations under 5 minutes or
///   over 4 hours (a test, a forgotten end) are not sessions.
/// - Otherwise an **estimate** from the plan: ``minutesPerSet`` for every planned set.
///
/// Both are rounded to 5 minutes.
public struct UsualDuration: Hashable, Sendable {
    public enum Basis: Hashable, Sendable {
        /// The mean of this many sessions.
        case history(sessions: Int)
        /// From the planned sets.
        case estimate
    }

    public var minutes: Int
    public var basis: Basis

    public var isEstimate: Bool { basis == .estimate }

    public static let sessionWindow = 4
    public static let minutesPerSet = 3
    private static let believable: ClosedRange<TimeInterval> = 300...14_400

    /// `nil` when there is no history and the day has no sets.
    public static func of(planDay: PlanDayRecord, history: [WorkoutRecord], now: Date) -> UsualDuration? {
        let durations = History.chronological(history, before: now)
            .filter { $0.planDayID == planDay.id }
            .compactMap(\.duration)
            .filter { believable.contains($0) }
            .suffix(sessionWindow)
        if !durations.isEmpty {
            let mean = durations.reduce(0, +) / Double(durations.count) / 60
            return UsualDuration(minutes: rounded(mean), basis: .history(sessions: durations.count))
        }
        let sets = planDay.items.reduce(0) { $0 + max(0, $1.plannedSets) }
        return sets > 0 ? UsualDuration(minutes: rounded(Double(sets * minutesPerSet)), basis: .estimate) : nil
    }

    private static func rounded(_ minutes: Double) -> Int {
        max(5, Int((minutes / 5).rounded()) * 5)
    }
}
