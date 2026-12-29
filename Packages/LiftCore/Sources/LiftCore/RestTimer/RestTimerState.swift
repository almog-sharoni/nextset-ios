import Foundation

/// A rest timer, stored as the instant it ends.
///
/// The state never holds a running count (SPEC: "store the end time, not a running count, so it
/// stays right after the app is suspended"). Everything that changes with time (``remaining(at:)``,
/// ``isRunning(at:)``, ``isFinished(at:)``, ``progress(at:)``) is computed from ``endDate`` and the
/// `now` the caller passes. `Date` is an absolute instant, so a timer that runs across a clock
/// change (daylight saving, a new time zone) still lasts exactly as long as it was set for.
///
/// The value is `Codable` so that the app, the Live Activity and the widget extension can share it
/// through the App Group. Decoding needs only `endDate`; every other key has a neutral default.
public struct RestTimerState: Codable, Hashable, Sendable {
    /// When the rest started. After an extension of a timer that had already ended, this is the
    /// moment of that extension.
    public var startDate: Date
    /// When the rest ends. This is the single source of truth for the countdown.
    public var endDate: Date
    /// The name of the exercise the rest belongs to, as shown on the Lock Screen. Exercise names are
    /// data and are not localized.
    public var exerciseName: String
    /// The ``ExerciseRecord/id`` of that exercise, if known.
    public var exerciseID: UUID?
    /// The ``WorkoutRecord/id`` the rest belongs to, if known.
    public var workoutID: UUID?
    /// The ``WorkoutExerciseRecord/id`` the rest belongs to, if known.
    public var workoutExerciseID: UUID?
    /// The ``SetRecord/id`` whose completion started the rest, if known.
    public var setID: UUID?
    /// `true` when the rest was ended early with ``skip(now:)``. A skipped timer is finished, but
    /// no alert should be played for it.
    public var wasSkipped: Bool

    // MARK: Creating a timer

    /// Creates a timer from its stored values. `endDate` before `startDate` is read as a timer of
    /// zero length that ended at `endDate`.
    public init(
        startDate: Date,
        endDate: Date,
        exerciseName: String = "",
        exerciseID: UUID? = nil,
        workoutID: UUID? = nil,
        workoutExerciseID: UUID? = nil,
        setID: UUID? = nil,
        wasSkipped: Bool = false
    ) {
        self.startDate = min(startDate, endDate)
        self.endDate = endDate
        self.exerciseName = exerciseName
        self.exerciseID = exerciseID
        self.workoutID = workoutID
        self.workoutExerciseID = workoutExerciseID
        self.setID = setID
        self.wasSkipped = wasSkipped
    }

    /// Starts a rest of `duration` seconds at `now`: the timer ends at `now + duration`.
    /// - Parameters:
    ///   - duration: The rest in seconds. A negative or non-finite value is read as `0`, which gives
    ///     a timer that is already finished.
    ///   - now: The current time.
    ///   - exerciseName: The name of the exercise the rest belongs to.
    ///   - exerciseID: The exercise, if known.
    ///   - workoutID: The workout, if known.
    ///   - workoutExerciseID: The workout exercise, if known.
    ///   - setID: The set whose completion started the rest, if known.
    public static func start(
        duration: TimeInterval,
        now: Date,
        exerciseName: String = "",
        exerciseID: UUID? = nil,
        workoutID: UUID? = nil,
        workoutExerciseID: UUID? = nil,
        setID: UUID? = nil
    ) -> RestTimerState {
        RestTimerState(
            startDate: now,
            endDate: now.addingTimeInterval(sanitized(duration)),
            exerciseName: exerciseName,
            exerciseID: exerciseID,
            workoutID: workoutID,
            workoutExerciseID: workoutExerciseID,
            setID: setID
        )
    }

    // MARK: Reading the timer

    /// The length of the rest in seconds, extensions included: ``endDate`` minus ``startDate``.
    public var duration: TimeInterval { max(0, endDate.timeIntervalSince(startDate)) }

    /// The seconds left at `now`: never negative, and never more than ``duration`` (so a clock that
    /// was set back cannot make the rest longer than it was set for).
    public func remaining(at now: Date) -> TimeInterval {
        min(duration, max(0, endDate.timeIntervalSince(now)))
    }

    /// The seconds left at `now` as a whole number for display, rounded up: it shows `1` until the
    /// very end and `0` only when the timer is finished.
    public func secondsRemaining(at now: Date) -> Int {
        Int(remaining(at: now).rounded(.up))
    }

    /// `true` once `now` has reached ``endDate`` (also after a skip).
    public func isFinished(at now: Date) -> Bool {
        now >= endDate
    }

    /// `true` while `now` is before ``endDate``.
    public func isRunning(at now: Date) -> Bool {
        !isFinished(at: now)
    }

    /// How much of the rest has passed at `now`: `0` at the start, `1` when finished. A timer of
    /// zero length is at `1`.
    public func progress(at now: Date) -> Double {
        let total = duration
        guard total > 0 else { return 1 }
        return 1 - remaining(at: now) / total
    }

    // MARK: Changing the timer

    /// The number of seconds the "+30" button adds.
    public static let defaultExtension: TimeInterval = 30

    /// Adds `seconds` to the rest.
    ///
    /// - While the timer runs, ``endDate`` moves by `seconds`. A negative value shortens the rest,
    ///   but never to before `now`.
    /// - When the timer has already ended (or was skipped), a positive `seconds` starts a new rest
    ///   of that length at `now`, for the same exercise; a negative value changes nothing.
    /// - ``wasSkipped`` is `true` only for a timer that is over: whenever the timer runs after the
    ///   call, it is `false`. (A skipped timer can look as if it were running again when the clock
    ///   was set back after the skip.)
    /// - Parameters:
    ///   - seconds: Seconds to add; 30 by default. A non-finite value changes nothing.
    ///   - now: The current time.
    public mutating func extend(by seconds: TimeInterval = RestTimerState.defaultExtension, now: Date) {
        guard seconds.isFinite else { return }
        if isFinished(at: now) {
            guard seconds > 0 else { return }
            startDate = now
            endDate = now.addingTimeInterval(seconds)
            wasSkipped = false
        } else {
            endDate = max(now, endDate.addingTimeInterval(seconds))
            startDate = min(startDate, endDate)
            if isRunning(at: now) {
                wasSkipped = false
            }
        }
    }

    /// A copy with `seconds` added; see ``extend(by:now:)``.
    public func extended(by seconds: TimeInterval = RestTimerState.defaultExtension, now: Date) -> RestTimerState {
        var copy = self
        copy.extend(by: seconds, now: now)
        return copy
    }

    /// Ends the rest now: ``endDate`` becomes `now` and ``wasSkipped`` becomes `true`. A timer that
    /// has already ended is left as it is.
    /// - Parameter now: The current time.
    public mutating func skip(now: Date) {
        guard isRunning(at: now) else { return }
        endDate = now
        startDate = min(startDate, now)
        wasSkipped = true
    }

    /// A copy that is ended now; see ``skip(now:)``.
    public func skipped(now: Date) -> RestTimerState {
        var copy = self
        copy.skip(now: now)
        return copy
    }

    // MARK: Codable

    private enum CodingKeys: String, CodingKey {
        case startDate, endDate, exerciseName, exerciseID, workoutID, workoutExerciseID, setID, wasSkipped
    }

    /// Decodes a timer. Only `endDate` is required: a missing `startDate` is read as `endDate` (a
    /// timer of unknown length that shows as finished or full), a missing name as `""`, missing ids
    /// as `nil` and a missing `wasSkipped` as `false`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let endDate: Date = try container.require(.endDate)
        self.init(
            startDate: try container.decode(.startDate, or: endDate),
            endDate: endDate,
            exerciseName: try container.decode(.exerciseName, or: ""),
            exerciseID: try container.optional(.exerciseID),
            workoutID: try container.optional(.workoutID),
            workoutExerciseID: try container.optional(.workoutExerciseID),
            setID: try container.optional(.setID),
            wasSkipped: try container.decode(.wasSkipped, or: false)
        )
    }

    private static func sanitized(_ duration: TimeInterval) -> TimeInterval {
        duration.isFinite ? max(0, duration) : 0
    }
}
