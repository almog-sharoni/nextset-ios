import Foundation

// Session: a set that was logged later than it was done (docs/DECISIONS.md, D-543).
//
// The app cannot know when a set really ended. So it never asks before it logs and never blocks: the set is saved at the
// moment of the tap and a new rest starts. Only when the times say that it was probably done earlier, a ``LateLog`` stands
// beside the rest for ``LateLog/shownFor`` seconds. Doing nothing leaves everything as it is.
//
// Two situations count. In both the set is no warm-up and no drop set, starts a rest, and the set before it in the same
// exercise is no warm-up. It is never the first set of its exercise.
//
// A. ``LateLog/Reason/restStillRuns``: the set before was the newest logged set of the whole workout, more than
//    ``LateLog/catchUp`` seconds ago, at least ``LateLog/usefulRest`` seconds of its rest are left, and either
//    - the set came sooner than it can have been done after a real rest: before the time of the set
//      (``LateLog/setTime(reps:)``) plus a quarter of the rest; or
//    - the rest was ended by hand at most ``LateLog/afterSkip`` seconds ago: too short a time for a set.
// B. ``LateLog/Reason/restLongOver``: every rest of the workout has been over, and no set was logged, for more than
//    ``LateLog/longOver`` and at most ``LateLog/tooLong`` seconds.
//
// Each reason that was shown and not used is not shown again in this workout: who shortens the rest on purpose sees it once.

/// The newest set was probably done before it was logged.
public struct LateLog: Codable, Hashable, Sendable {
    public enum Reason: String, Codable, Hashable, Sendable {
        /// The rest of the set before was simply going on.
        case restStillRuns
        /// Nothing was running or logged for a long time.
        case restLongOver
    }

    /// When the set ended.
    public enum Choice: Codable, Hashable, Sendable {
        /// Before the rest that was running: that rest goes on.
        case keepRest
        /// This many minutes before it was logged.
        case minutesAgo(Int)
    }

    /// A choice with what it does.
    public struct Option: Codable, Hashable, Sendable {
        public var choice: Choice
        /// The time the set gets.
        public var completedAt: Date
        /// When its rest ends then.
        public var restEnd: Date

        /// The seconds of rest that are left with this choice; 0: the rest is over.
        public func remaining(at now: Date) -> TimeInterval { max(0, restEnd.timeIntervalSince(now)) }
    }

    public var setID: UUID
    public var reason: Reason
    /// The better guess, for the one tap.
    public var guess: Option
    /// All choices that are possible, the guess among them.
    public var options: [Option]
    public var loggedAt: Date

    /// How long it is shown.
    public static let shownFor: TimeInterval = 10
    /// Two sets within this time are entered one after the other: one rest, from the last one.
    static let catchUp: TimeInterval = 10
    static let usefulRest: TimeInterval = 10
    static let afterSkip: TimeInterval = 15
    static let longOver: TimeInterval = 120
    static let tooLong: TimeInterval = 1200
    /// The minutes that can be chosen.
    public static let minutes = [1, 2, 3]

    /// Whether to show it at `now`. Somebody who finds things by ear needs longer than ``shownFor``.
    public func isShown(at now: Date, for seconds: TimeInterval = shownFor) -> Bool {
        let age = now.timeIntervalSince(loggedAt)
        return age >= -LoggedWorkout.clockTolerance && age < seconds
    }

    /// About how long a set takes: 10 seconds to get ready and 3 for each repetition, between 20 and 60.
    static func setTime(reps: Int?) -> TimeInterval {
        min(max(10 + 3 * TimeInterval(reps ?? 10), 20), 60)
    }
}

extension LoggedWorkout {
    /// The offer about the set that was logged last, while it is shown.
    public func lateLog(now: Date, shownFor seconds: TimeInterval = LateLog.shownFor) -> LateLog? {
        log.rests.lateLog.flatMap { $0.isShown(at: now, for: seconds) ? $0 : nil }
    }

    /// The minutes that "Set ended: now, 1, 2, 3 min ago" can offer for the newest set; `[]` when it cannot be corrected. 0 is
    /// the moment it was logged.
    public func minutesSinceSet(now: Date) -> [Int] {
        guard let newest = log.rests.newest, let earliest = earliestEnd(ofSet: newest.setID) else { return [] }
        return [0] + LateLog.minutes.filter { now.addingTimeInterval(-60 * TimeInterval($0)) >= earliest }
    }

    /// The set before of the same exercise, or the start of the workout: a set cannot have ended earlier.
    func earliestEnd(ofSet setID: UUID) -> Date? {
        guard let entry = entry(ofSet: setID) else { return nil }
        let others = workout.exercises.filter { $0.exerciseID == entry.exerciseID }.flatMap(\.sets).filter { $0.id != setID }
        return ([workout.startedAt] + others.compactMap(\.completedAt)).max()
    }

    /// Whether the set `setID`, logged at `now`, was probably done earlier; see the top of this file.
    /// - Parameter before: The workout before it was logged.
    func lateLog(ofSet setID: UUID, before: LoggedWorkout, now: Date) -> LateLog? {
        guard let entry = before.entry(ofSet: setID), let set = entry.sets.first(where: { $0.id == setID }),
              set.type != .warmup, set.type != .drop,
              let length = restLength(afterSet: setID), let earliest = earliestEnd(ofSet: setID),
              let previous = before.newestSet(in: [entry])?.set, previous.type != .warmup, let ended = previous.completedAt,
              let newest = before.newestSet(in: before.workout.exercises)
        else { return nil }
        let minutes = LateLog.minutes.map { minutes in
            let time = now.addingTimeInterval(-60 * TimeInterval(minutes))
            return LateLog.Option(choice: .minutesAgo(minutes), completedAt: time, restEnd: time.addingTimeInterval(length))
        }.filter { $0.completedAt >= earliest }
        func make(_ reason: LateLog.Reason, _ guess: LateLog.Option?, _ options: [LateLog.Option]) -> LateLog? {
            guard let guess, !log.rests.ignoredReasons.contains(reason) else { return nil }
            return LateLog(setID: setID, reason: reason, guess: guess, options: options, loggedAt: now)
        }

        let setTime = LateLog.setTime(reps: set.reps), elapsed = now.timeIntervalSince(ended)
        if newest.set.id == previous.id, elapsed > LateLog.catchUp, let rest = before.rest(of: entry.id, now: now), rest.setID == previous.id,
           let full = before.restLength(afterSet: previous.id), ended.addingTimeInterval(full).timeIntervalSince(now) >= LateLog.usefulRest {
            let isTooSoon = !rest.wasSkipped && elapsed < setTime + full / 4
            let isRightAfterSkip = rest.wasSkipped && (0...LateLog.afterSkip).contains(now.timeIntervalSince(rest.endDate))
            guard isTooSoon || isRightAfterSkip else { return nil }
            let keep = LateLog.Option(choice: .keepRest, completedAt: ended, restEnd: ended.addingTimeInterval(full))
            return make(.restStillRuns, keep, [keep] + minutes)
        }

        // Whatever was logged or running last in the whole workout: who was busy with another exercise did not forget.
        // The rests of all exercises are only asked for when the last logged set is long enough ago for this to matter.
        let done = before.workout.exercises.flatMap(\.sets).compactMap(\.completedAt)
        if let last = done.max(), now.timeIntervalSince(last) <= LateLog.longOver { return nil }
        let restEnds = before.workout.exercises.compactMap { before.rest(of: $0.id, now: now)?.endDate }
        let lastSign = (restEnds + done).max() ?? now
        let over = now.timeIntervalSince(lastSign)
        guard over > LateLog.longOver, over <= LateLog.tooLong else { return nil }
        // Done right after the rest: that long ago it ended.
        let wanted = (over - setTime) / 60
        let guess = minutes.min { left, right in abs(left.minutes - wanted) < abs(right.minutes - wanted) }
        return make(.restLongOver, guess, minutes)
    }
}

private extension LateLog.Option {
    var minutes: Double {
        if case .minutesAgo(let minutes) = choice { return Double(minutes) }
        return 0
    }
}
