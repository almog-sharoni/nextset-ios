import Foundation
import LiftCore
import LiftData
import Observation
import UIKit

/// The rest timer of the app: one timer, started when a set is marked done (docs/DESIGN.md 4.2).
///
/// The timer is a LiftCore ``RestTimerState``: it is defined by the instant it ends, not by a count of
/// ticks, so it stays right while the app is in the background. Every change is written to
/// `SharedSettings.restTimerState` at once, so the timer survives a relaunch (``restoreAfterLaunch()``)
/// and the widgets and the Live Activity can read it.
///
/// One instance per launch, in ``AppServices`` (`services.restTimer`). The workout screen shows it.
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
/// **What happens around the timer** (docs/SPEC.md, "Rest timer"). On every start, +30 s and skip the
/// controller
/// - schedules or replaces the ONE local notification at the end of the rest (`RestTimerNotifying`;
///   the permission is asked for the first time a rest starts, never earlier, and the timer works
///   without it),
/// - starts, updates or ends the Live Activity (`RestTimerActivityDriving`),
/// - with "Loud alert (alarm)" switched on (``setLoudAlert(_:)``, off by default) schedules an alarm
///   of the system INSTEAD of the notification (`RestTimerAlarming`); the notification stays the
///   fallback whenever the alarm is not allowed or cannot be scheduled,
/// - and, when the rest ends while the app is in front, plays the haptic and the sound itself
///   (`RestTimerFeedbackPlaying`); the system shows no notification in the foreground, so the two never
///   happen together.
///
/// A rest that ran to its end stays as "rest over" for a few seconds (``overMessageDuration``) and is
/// then removed. All of this goes through a ``RestTimerEnvironment``: the real services in the
/// product, nothing at all in a test launch, fakes in the unit tests.
///
/// The type name, `init(settings:clock:)`, the property `state` and the methods of the first three
/// sections are the contract the logging screen codes against.
@MainActor
@Observable
final class RestTimerController {
    /// How long "rest over" stays on screen before the timer is removed.
    static let overMessageDuration: TimeInterval = 8
    /// The same while VoiceOver runs: long enough to hear it and reach the buttons.
    static let voiceOverOverMessageDuration: TimeInterval = 20
    /// How long the Lock Screen keeps "rest over" when the rest ended while the app was in the
    /// background and still running.
    static let lockScreenOverDuration: TimeInterval = 120
    /// A rest that ended longer ago than this gets no sound and no haptic any more: the moment passed.
    static let feedbackTolerance: TimeInterval = 3

    /// The current timer: running, finished or skipped. `nil` when there is none.
    ///
    /// A finished timer stays for a few seconds (``overMessageDuration``), until the next one starts or
    /// until ``clear()`` is called, so the bar can say that the rest is over. Use ``isRunning(at:)`` to
    /// tell the two apart.
    private(set) var state: RestTimerState?
    /// The set that comes after a rest, for the Lock Screen; set by ``AppServices``.
    @ObservationIgnored var nextSet: (@MainActor (RestTimerState) -> RestTimerAttributes.ContentState.NextSet?)?
    /// Called when a button changed the rest ("+30 s", "Skip", also on the Lock Screen), so that the exercise keeps it; set
    /// by ``AppServices``. This controller holds the one rest that is shown and sounds, not the rests of all exercises.
    @ObservationIgnored var didChange: (@MainActor (RestTimerState) -> Void)?

    /// Whether the app may show the "rest over" notification; `nil` until it was first looked up
    /// (``refreshAlertStatus()``, or the first rest). The Settings screen shows a hint for `.denied`.
    private(set) var notificationPermission: RestTimerNotificationPermission?

    /// Whether the user allows Live Activities for the app; `true` until it was first looked up.
    private(set) var liveActivitiesEnabled = true

    /// Whether the app may schedule alarms; `nil` until "Loud alert (alarm)" was switched on once.
    /// The Settings screen shows a hint for `.denied` while the setting is on.
    private(set) var alarmPermission: RestTimerAlarmPermission?

    @ObservationIgnored private let settings: SharedSettings
    @ObservationIgnored private let clock: AppClock
    @ObservationIgnored private let environment: RestTimerEnvironment

    /// The timer whose end was already acted on (feedback, Live Activity), so it happens once.
    @ObservationIgnored private var handledEnd: RestTimerState?
    /// Since when "rest over" is on screen; `nil` while the rest runs or ended out of sight.
    @ObservationIgnored private var overSince: Date?
    /// Sleeps until the rest ends, or until "rest over" has been shown long enough.
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    /// The chain of updates of the notification and the Live Activity; the latest one wins.
    @ObservationIgnored private var syncTask: Task<Void, Never>?
    /// The calls to the Live Activity, one after the other (``updateActivity(_:)``).
    @ObservationIgnored private var activityTask: Task<Void, Never>?
    @ObservationIgnored private var syncGeneration = 0
    /// Set by a start: the next update may show the system's permission prompt.
    @ObservationIgnored private var mayAskForPermission = false
    @ObservationIgnored private var isConnectedToSystem = false
    /// The timer the alarm of the system is scheduled for ("Loud alert"); `nil` when there is none.
    @ObservationIgnored private var alarmTimer: RestTimerState?
    /// The sound that alarm was scheduled with.
    @ObservationIgnored private var alarmSound: RestSound?
    /// Set when the user comes back to the app after the rest ended: an alarm that rings is stopped.
    @ObservationIgnored private var silencesAlarm = false

    /// Creates the controller. It holds no timer until ``restoreAfterLaunch()`` or a `start`.
    /// - Parameters:
    ///   - settings: Where the timer is persisted (`SharedSettings.restTimerState`).
    ///   - clock: The clock of the app (`AppServices.clock`).
    ///   - environment: The notification, the Live Activity and the feedback. `nil` (the default)
    ///     chooses by the launch: the real services in the product, none in a test launch
    ///     (`RestTimerEnvironment.forLaunch()`).
    init(settings: SharedSettings, clock: AppClock = .system, environment: RestTimerEnvironment? = nil) {
        self.settings = settings
        self.clock = clock
        self.environment = environment ?? .forLaunch()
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
        store(
            RestTimerState.start(
                duration: TimeInterval(seconds),
                now: clock.now(),
                exerciseName: exerciseName,
                exerciseID: exerciseID,
                workoutID: workoutID,
                workoutExerciseID: workoutExerciseID,
                setID: setID
            ),
            isStart: true
        )
        return true
    }

    /// Makes `timer` the current timer, replacing any earlier one: for a state that LiftCore built
    /// (`RestTimerRules.timer(afterCompletingSet:in:exerciseName:now:)`).
    func start(_ timer: RestTimerState) {
        store(timer, isStart: true)
    }

    // MARK: Changing

    /// Adds seconds to the rest (the "+30" button). On a timer that is over, a positive value starts a
    /// new rest of that length for the same exercise (`RestTimerState.extend(by:now:)`). Does nothing
    /// without a timer.
    /// - Parameter seconds: Seconds to add; 30 by default.
    func extend(by seconds: Int = 30) {
        guard var timer = state else { return }
        timer.extend(by: TimeInterval(seconds), now: clock.now())
        didChange?(timer)
        store(timer)
    }

    /// Ends the rest now (`RestTimerState.skip(now:)`). The state stays, marked `wasSkipped`. Does
    /// nothing without a timer or when the timer is over already.
    func skip() {
        guard var timer = state else { return }
        timer.skip(now: clock.now())
        didChange?(timer)
        store(timer)
    }

    /// Removes the timer: after the workout was finished or discarded, or when the "rest is over"
    /// message was dismissed. The notification and the Live Activity go with it.
    func clear() {
        store(nil)
    }

    /// Removes the timer when it belongs to `workoutID`: for the screens that delete or discard a
    /// workout that may not be the one the timer was started for.
    func clear(ifWorkout workoutID: UUID) {
        guard state?.workoutID == workoutID else { return }
        store(nil)
    }

    /// Removes a timer that belongs to a workout which is not the open one any more (finished,
    /// discarded or deleted). A timer without a workout is left alone. `restTimerLifecycle()` calls
    /// this whenever the open workout changes.
    /// - Parameter openWorkoutID: The workout that is open now; `nil` when none is.
    func reconcile(openWorkoutID: UUID?) {
        guard let workoutID = state?.workoutID, workoutID != openWorkoutID else { return }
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

    // MARK: Launch and life cycle

    /// Reads the persisted timer after a launch. A timer that is still running goes on; one that ended
    /// (or was skipped) while the app was not running is removed, so an old "rest over" is never shown.
    ///
    /// In the product this also connects the controller to the app: the buttons of the Live Activity
    /// (`RestTimerIntentBridge`) and the moment the app comes to the front.
    func restoreAfterLaunch() {
        connectToSystemIfNeeded()
        refreshAlertStatusSoon()
        guard let saved = settings.restTimerState else {
            state = nil
            refresh()
            return
        }
        // A button of the Lock Screen may have changed it while the app was not there.
        didChange?(saved)
        if saved.isRunning(at: clock.now()) {
            state = saved
            refresh()
        } else {
            store(nil)
        }
    }

    /// The app came to the front: a rest that ended meanwhile shows "rest over" for a few seconds, its
    /// notification leaves Notification Centre and its Live Activity ends.
    func appDidBecomeActive() {
        if isOver(at: clock.now()) {
            // Coming back to the app answers the alarm.
            silencesAlarm = true
        }
        refresh()
        // The user may come back from the system settings.
        refreshAlertStatusSoon()
    }

    /// A setting that the notification and the alarm depend on changed ("Sound"): what is pending is
    /// written again.
    func alertSettingsDidChange() {
        guard isRunning(at: clock.now()) else { return }
        syncAlerts()
    }

    /// The language of the app was changed: the pending notification or alarm and the Live Activity are
    /// written again.
    func languageDidChange() {
        alarmTimer = nil
        alertSettingsDidChange()
    }

    /// Whether "Loud alert (alarm)" is switched on (`SharedSettings.loudRestAlarmOn`, off by default).
    /// It takes effect while ``alarmPermission`` is `.allowed`.
    var isLoudAlertOn: Bool {
        settings.loudRestAlarmOn
    }

    /// Switches "Loud alert (alarm)": the end of a rest rings as an alarm of the system, which is
    /// heard in silent mode and through a Focus, instead of the notification.
    ///
    /// Switching it on is the one moment the app asks for the permission to schedule alarms. Without
    /// the permission the setting stays on, the notification is used and Settings shows a hint. A
    /// rest that is running gets its alarm (or its notification back) at once.
    /// - Parameter isOn: The new value.
    func setLoudAlert(_ isOn: Bool) async {
        settings.loudRestAlarmOn = isOn
        if isOn {
            var permission = environment.alarm.permission()
            if permission == .notDetermined {
                permission = await environment.alarm.requestPermission()
            }
            alarmPermission = permission
        } else {
            alarmTimer = nil
            await environment.alarm.cancel()
        }
        alertSettingsDidChange()
        await settle()
    }

    /// Looks the notification permission and the Live Activity switch up again, for the hints of the
    /// Settings screen. Never shows a prompt.
    func refreshAlertStatus() async {
        notificationPermission = await environment.notifier.permission()
        liveActivitiesEnabled = environment.activity.isEnabled
        if settings.loudRestAlarmOn {
            // Only with the setting on: the app does not touch alarms otherwise.
            alarmPermission = environment.alarm.permission()
        }
    }

    /// Looks at the clock and acts on it: says "rest over" when the rest just ended, removes the timer
    /// when the message was shown long enough. The controller calls this by itself when the time
    /// comes; tests call it after moving their clock.
    func checkForEnd() {
        refresh()
    }

    /// Performs what a button of the Live Activity asked for and returns when the notification and the
    /// activity are up to date (the system keeps the app awake only that long).
    func perform(_ action: RestTimerIntentAction) async {
        switch action {
        case .extend(let seconds):
            extend(by: seconds)
        case .skip:
            if isRunning(at: clock.now()) {
                skip()
            } else {
                // "Skip" on an activity that had not yet switched to "rest over".
                clear()
            }
        case .dismiss:
            clear()
        case .alarmStopped(let restEnd):
            // Stopping the alarm answers "rest over"; the alarm of an older rest changes nothing.
            if let state, RestTimerIntentAction.alarm(endingAt: restEnd, belongsTo: state, now: clock.now()) {
                clear()
            }
        }
        await settle()
    }

    /// Waits until the notification and the Live Activity match the timer.
    func settle() async {
        var seen = -1
        var seenActivity: Task<Void, Never>?
        repeat {
            seen = syncGeneration
            await syncTask?.value
            seenActivity = activityTask
            await seenActivity?.value
        } while seen != syncGeneration || seenActivity != activityTask
    }

    // MARK: Inside

    private func store(_ timer: RestTimerState?, isStart: Bool = false) {
        state = timer
        settings.restTimerState = timer
        if isStart {
            mayAskForPermission = true
        }
        refresh()
    }

    /// Brings everything in line with the timer and the clock: the watch for the end, the "rest over"
    /// message, the notification and the Live Activity.
    private func refresh() {
        watchTask?.cancel()
        watchTask = nil
        let now = clock.now()
        guard let timer = state, !timer.wasSkipped else {
            handledEnd = nil
            overSince = nil
            syncAlerts()
            return
        }
        if timer.isRunning(at: now) {
            handledEnd = nil
            overSince = nil
            watch(for: timer.remaining(at: now), from: now)
            syncAlerts()
            return
        }
        // The rest is over.
        let isInForeground = environment.isAppInForeground()
        if handledEnd != timer {
            handledEnd = timer
            overSince = isInForeground ? now : nil
            if isInForeground, now.timeIntervalSince(timer.endDate) <= Self.feedbackTolerance {
                // With an alarm for this rest the system rings: the app adds no sound of its own.
                let alarmRings = alarmTimer == timer
                environment.feedback.restEnded(
                    exerciseName: timer.exerciseName,
                    sound: alarmRings ? .silent : settings.restSound,
                    ringsLikeAlarm: settings.loudRestAlarmOn,
                    haptic: settings.hapticsOn && !alarmRings
                )
            }
        } else if overSince == nil, isInForeground {
            // The rest ended while the app was in the background; the user is back now.
            overSince = now
        }
        if let overSince {
            let left = overSince.addingTimeInterval(environment.overMessageDuration()).timeIntervalSince(now)
            if left <= 0 {
                store(nil)
                return
            }
            watch(for: left, from: now)
        }
        syncAlerts()
    }

    private func watch(for seconds: TimeInterval, from scheduled: Date) {
        let sleep = environment.sleep
        watchTask = Task { [weak self] in
            // A little late rather than a little early: at the wake-up the rest must be over.
            await sleep(seconds + 0.05)
            guard !Task.isCancelled else { return }
            self?.watchFired(scheduledAt: scheduled)
        }
    }

    private func watchFired(scheduledAt scheduled: Date) {
        watchTask = nil
        // A clock that stands still (`-uiTestingNow`): no rest ends by itself.
        guard clock.now() > scheduled else { return }
        refresh()
    }

    /// Queues an update of the notification and the Live Activity. Updates run one after the other
    /// and only the latest does the work.
    private func syncAlerts() {
        syncGeneration += 1
        let generation = syncGeneration
        let previous = syncTask
        syncTask = Task { [weak self] in
            await previous?.value
            await self?.applyAlerts(generation: generation)
        }
    }

    private func applyAlerts(generation: Int) async {
        guard generation == syncGeneration else { return }
        let notifier = environment.notifier
        let activity = environment.activity
        let now = clock.now()
        guard let timer = state, !timer.wasSkipped else {
            silencesAlarm = false
            await notifier.cancel()
            await cancelAlarmIfUsed()
            updateActivity { await $0.end() }
            return
        }
        guard timer.isRunning(at: now) else {
            if silencesAlarm {
                silencesAlarm = false
                await cancelAlarmIfUsed()
            }
            if overSince != nil {
                // "Rest over" is on screen in the app: nothing has to say it a second time.
                await notifier.cancel()
                updateActivity { await $0.end() }
            } else {
                // Ended out of sight: the system showed the notification; the Lock Screen says
                // "rest over" for a while.
                var content = RestTimerAttributes.ContentState(timer, isOver: true)
                content.language = settings.languageCode
                let removeAfter = timer.endDate.addingTimeInterval(Self.lockScreenOverDuration)
                updateActivity { await $0.finish(content, removeAfter: removeAfter) }
            }
            return
        }
        let isInForeground = environment.isAppInForeground()
        let mayAsk = mayAskForPermission
        mayAskForPermission = false
        var permission = await notifier.permission()
        if permission == .notDetermined, mayAsk, isInForeground {
            // The first rest: the one moment the app asks (docs/SPEC.md).
            permission = await notifier.requestPermission()
        }
        notificationPermission = permission
        liveActivitiesEnabled = activity.isEnabled
        // The prompt may have been open for a while: a newer update follows when the timer changed.
        guard generation == syncGeneration, state == timer else { return }
        let remaining = timer.remaining(at: clock.now())
        let alarmIsSet = await applyAlarm(for: timer, remaining: remaining)
        // The alarm may have taken a moment: a newer update follows when the timer changed.
        guard generation == syncGeneration, state == timer else { return }
        if permission == .allowed, remaining > 0, !alarmIsSet {
            await notifier.schedule(RestTimerNotificationRequest(
                fireIn: remaining,
                exerciseName: timer.exerciseName,
                sound: settings.restSound
            ))
        } else {
            await notifier.cancel()
        }
        var content = RestTimerAttributes.ContentState(timer)
        content.language = settings.languageCode
        content.next = nextSet?(timer)
        updateActivity { await $0.show(content, staleDate: timer.endDate, mayStart: isInForeground) }
    }

    /// Queues a call to the Live Activity. The calls run in the order they were queued, but apart
    /// from the notification and the alarm: the alert at the end of a rest never waits for ActivityKit.
    private func updateActivity(_ call: @escaping @MainActor (any RestTimerActivityDriving) async -> Void) {
        let previous = activityTask
        let activity = environment.activity
        activityTask = Task {
            await previous?.value
            await call(activity)
        }
    }

    /// Schedules, keeps or removes the alarm of the system for a running rest ("Loud alert").
    /// - Returns: `true` when an alarm will ring at the end of `timer`, so no notification is needed.
    private func applyAlarm(for timer: RestTimerState, remaining: TimeInterval) async -> Bool {
        guard settings.loudRestAlarmOn else {
            await cancelAlarmIfUsed()
            return false
        }
        let permission = environment.alarm.permission()
        alarmPermission = permission
        guard permission == .allowed, remaining >= 1 else {
            alarmTimer = nil
            await environment.alarm.cancel()
            return false
        }
        let sound = settings.restSound
        if alarmTimer == timer, alarmSound == sound {
            return true
        }
        alarmTimer = nil
        if await environment.alarm.schedule(at: timer.endDate, exerciseName: timer.exerciseName, sound: sound) {
            alarmTimer = timer
            alarmSound = sound
            return true
        }
        return false
    }

    /// Removes the alarm when the app may have scheduled one. With "Loud alert" off and no alarm of
    /// this launch the app does not talk to the alarm service at all.
    private func cancelAlarmIfUsed() async {
        guard alarmTimer != nil || settings.loudRestAlarmOn else { return }
        alarmTimer = nil
        await environment.alarm.cancel()
    }

    private func refreshAlertStatusSoon() {
        Task { [weak self] in
            await self?.refreshAlertStatus()
        }
    }

    private func connectToSystemIfNeeded() {
        guard environment.connectsToSystem, !isConnectedToSystem else { return }
        isConnectedToSystem = true
        RestTimerIntentBridge.connect { [weak self] action in
            await self?.perform(action)
        }
        // The controller lives as long as the app, so the observer is never removed.
        _ = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.appDidBecomeActive()
            }
        }
    }
}
