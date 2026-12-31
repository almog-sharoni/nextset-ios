import Foundation

/// Times of a workout the lifter forgot to end.
public enum WorkoutTimes {
    /// How long after the last logged set "now" stops being a believable end: 2 hours.
    public static let forgottenAfter: TimeInterval = 2 * 3_600

    /// The end to use instead of `now`: the time of the last completed set (or walk or run), when that is more than
    /// ``forgottenAfter`` ago and not before the start. `nil` when "now" is fine.
    public static func suggestedEnd(for workout: WorkoutRecord, now: Date) -> Date? {
        let last = (workout.exercises.flatMap(\.sets).compactMap(\.completedAt) + workout.cardio.map(\.date)).max()
        guard let last, last >= workout.startedAt, now.timeIntervalSince(last) > forgottenAfter else { return nil }
        return last
    }
}
