import Foundation
import LiftCore
import LiftData
import Observation

/// The rest timer of the app: one timer, started when a set is marked done (docs/DESIGN.md 4.2).
///
/// The timer is a LiftCore ``RestTimerState``: it is defined by the instant it ends, not by a count of
/// ticks, so it stays right while the app is in the background. Every change is written to
/// `SharedSettings.restTimerState` at once, so the timer survives a relaunch (``restoreAfterLaunch()``)
/// and the widgets and the Live Activity can read it.
///
/// One instance per launch, in ``AppServices`` (`services.restTimer`). `RestTimerBar` shows it.
///
/// ```swift
/// // The logging screen, after the tick of a set:
/// let completion = try services.workouts.markSetDone(set.id, in: workout.id, now: services.now())
/// services.restTimer.start(
///     completion.restDecision,
///     exerciseName: exercise.name,
///     exerciseID: exercise.id,
///     workoutID: workout.id,
///     workoutExerciseID: entry.id,
///     setID: set.id
/// )
/// // After finishing or discarding the workout:
/// services.restTimer.clear()
/// ```
///
/// **Seam.** This is a small working implementation: state and persistence. The rest-timer feature
/// replaces the inside (notification at the end, Live Activity, sound and haptics) and keeps the type
/// name, `init(settings:clock:)`, the property `state` and the methods below as they are.
@MainActor
@Observable
final class RestTimerController {
    /// The current timer: running, finished or skipped. `nil` when there is none.
    ///
    /// A finished timer stays until the next one starts or ``clear()`` is called, so the bar can say
    /// that the rest is over. Use ``isRunning(at:)`` to tell the two apart.
    private(set) var state: RestTimerState?

    @ObservationIgnored private let settings: SharedSettings
    @ObservationIgnored private let clock: AppClock

    /// Creates the controller. It holds no timer until ``restoreAfterLaunch()`` or a `start`.
    /// - Parameters:
    ///   - settings: Where the timer is persisted (`SharedSettings.restTimerState`).
    ///   - clock: The clock of the app (`AppServices.clock`).
    init(settings: SharedSettings, clock: AppClock = .system) {
        self.settings = settings
        self.clock = clock
    }

    // MARK: Starting

    /// Acts on the rest decision of a completed set (`SetCompletion.restDecision` from
    /// `WorkoutStore.markSetDone`).
    ///
    /// - `.start(seconds:)` starts a new timer of that length now, replacing any earlier one.
    /// - `.continueSuperset` and `.noRest` start nothing and leave a running timer as it is.
    /// - Parameters:
    ///   - decision: What LiftCore decided.
    ///   - exerciseName: The name of the exercise the rest belongs to (shown by the bar and, later, on
    ///     the Lock Screen).
    ///   - exerciseID: The exercise (`ExerciseRecord.id`).
    ///   - workoutID: The workout.
    ///   - workoutExerciseID: The exercise entry of the workout (`WorkoutExerciseRecord.id`).
    ///   - setID: The set that was marked done.
    /// - Returns: `true` when a timer was started.
    @discardableResult
    func start(
        _ decision: RestDecision,
        exerciseName: String,
        exerciseID: UUID? = nil,
        workoutID: UUID? = nil,
        workoutExerciseID: UUID? = nil,
        setID: UUID? = nil
    ) -> Bool {
        guard let seconds = decision.seconds else { return false }
        return start(
            seconds: seconds,
            exerciseName: exerciseName,
            exerciseID: exerciseID,
            workoutID: workoutID,
            workoutExerciseID: workoutExerciseID,
            setID: setID
        )
    }

    /// Starts a timer of `seconds` now, replacing any earlier one. Zero or less starts nothing.
    /// - Returns: `true` when a timer was started.
    @discardableResult
    func start(
        seconds: Int,
        exerciseName: String,
        exerciseID: UUID? = nil,
        workoutID: UUID? = nil,
        workoutExerciseID: UUID? = nil,
        setID: UUID? = nil
    ) -> Bool {
        guard seconds > 0 else { return false }
        store(RestTimerState.start(
            duration: TimeInterval(seconds),
            now: clock.now(),
            exerciseName: exerciseName,
            exerciseID: exerciseID,
            workoutID: workoutID,
            workoutExerciseID: workoutExerciseID,
            setID: setID
        ))
        return true
    }

    /// Makes `timer` the current timer, replacing any earlier one: for a state that LiftCore built
    /// (`RestTimerRules.timer(afterCompletingSet:in:exerciseName:now:)`).
    func start(_ timer: RestTimerState) {
        store(timer)
    }

    // MARK: Changing

    /// Adds seconds to the rest (the "+30" button). On a timer that is over, a positive value starts a
    /// new rest of that length for the same exercise (`RestTimerState.extend(by:now:)`). Does nothing
    /// without a timer.
    /// - Parameter seconds: Seconds to add; 30 by default.
    func extend(by seconds: Int = 30) {
        guard var timer = state else { return }
        timer.extend(by: TimeInterval(seconds), now: clock.now())
        store(timer)
    }

    /// Ends the rest now (`RestTimerState.skip(now:)`). The state stays, marked `wasSkipped`. Does
    /// nothing without a timer or when the timer is over already.
    func skip() {
        guard var timer = state else { return }
        timer.skip(now: clock.now())
        store(timer)
    }

    /// Removes the timer: after the workout was finished or discarded, or when the "rest is over"
    /// message was dismissed.
    func clear() {
        store(nil)
    }

    /// Removes the timer when it belongs to `workoutID`: for the screens that delete or discard a
    /// workout that may not be the one the timer was started for.
    func clear(ifWorkout workoutID: UUID) {
        guard state?.workoutID == workoutID else { return }
        store(nil)
    }

    // MARK: Reading

    /// The seconds left at `now`; `0` without a timer.
    func remaining(at now: Date) -> TimeInterval {
        state?.remaining(at: now) ?? 0
    }

    /// The seconds left at `now` as a whole number for display, rounded up; `0` without a timer.
    func secondsRemaining(at now: Date) -> Int {
        state?.secondsRemaining(at: now) ?? 0
    }

    /// `true` while a timer exists and has not ended at `now`.
    func isRunning(at now: Date) -> Bool {
        state?.isRunning(at: now) ?? false
    }

    /// `true` when a timer exists, ran to its end (was not skipped) and is over at `now`: the moment
    /// to say "rest over".
    func isOver(at now: Date) -> Bool {
        guard let state else { return false }
        return state.isFinished(at: now) && !state.wasSkipped
    }

    /// How much of the rest has passed at `now`, `0` to `1`; `1` without a timer.
    func progress(at now: Date) -> Double {
        state?.progress(at: now) ?? 1
    }

    // MARK: Launch

    /// Reads the persisted timer after a launch. A timer that is still running goes on; one that ended
    /// (or was skipped) while the app was not running is removed, so an old "rest over" is never shown.
    func restoreAfterLaunch() {
        guard let saved = settings.restTimerState else {
            state = nil
            return
        }
        if saved.isRunning(at: clock.now()) {
            state = saved
        } else {
            store(nil)
        }
    }

    private func store(_ timer: RestTimerState?) {
        state = timer
        settings.restTimerState = timer
    }
}
