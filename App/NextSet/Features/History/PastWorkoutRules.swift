import Foundation
import LiftCore

/// The rules of changing a past workout that do not need a screen.
enum PastWorkoutRules {
    struct Times: Equatable, Sendable {
        var start: Date
        var end: Date?
    }

    /// The longest workout that may end on the day after its start.
    static let longest: TimeInterval = 12 * 3600

    /// Another day or start keeps the length of the workout; nothing ends in the future.
    static func times(movingStartOf workout: WorkoutRecord, to newStart: Date, now: Date) -> Times {
        let start = min(newStart, now)
        let end = workout.endedAt.map { max(start, min(now, $0.addingTimeInterval(start.timeIntervalSince(workout.startedAt)))) }
        return Times(start: start, end: end)
    }

    /// The end a time of day means: on the day of the start, or the day after when the workout went past midnight.
    static func end(at picked: Date, start: Date, now: Date, calendar: Calendar) -> Date {
        let time = calendar.dateComponents([.hour, .minute], from: picked)
        let day = calendar.startOfDay(for: start)
        func moment(on day: Date) -> Date {
            calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? start
        }
        let sameDay = moment(on: day)
        // The seconds of the start do not count: the picker shows hours and minutes only.
        if calendar.compare(sameDay, to: start, toGranularity: .minute) != .orderedAscending {
            return max(start, min(sameDay, now))
        }
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return start }
        let nextDay = moment(on: next)
        return nextDay <= now && nextDay.timeIntervalSince(start) <= longest ? nextDay : start
    }

    /// The time a set gets when its tick comes back: the one it had, else the end of the workout.
    static func tickTime(of setID: UUID, original: WorkoutRecord?, workout: WorkoutRecord?, now: Date) -> Date {
        let before = original?.exercises.flatMap(\.sets).first { $0.id == setID }?.completedAt
        return before ?? workout?.endedAt ?? now
    }

    /// Without a done set and without a walk there is no workout left to keep.
    static func isNothingLeft(of workout: WorkoutRecord) -> Bool {
        workout.doneSetCount == 0 && workout.cardio.isEmpty
    }

    /// The exercises that lost their last set in this change. One that had no set before stays as it was.
    static func emptied(in workout: WorkoutRecord, original: WorkoutRecord?) -> [UUID] {
        let before = Set((original?.exercises ?? []).filter { $0.doneSets.isEmpty }.map(\.id))
        return workout.exercises.filter { $0.doneSets.isEmpty && !before.contains($0.id) }.map(\.id)
    }
}
