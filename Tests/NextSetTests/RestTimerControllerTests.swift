import Foundation
import LiftCore
import LiftData
import Testing
import UserNotifications
@testable import NextSet

// MARK: Fakes

/// A notifier that records what the controller asks for and keeps the one pending request.
@MainActor
final class FakeRestTimerNotifier: RestTimerNotifying {
    /// The permission as the "system" has it.
    var status: RestTimerNotificationPermission
    /// What the user answers when asked.
    var answer: RestTimerNotificationPermission = .allowed
    private(set) var promptCount = 0
    private(set) var scheduled: [RestTimerNotificationRequest] = []
    private(set) var cancelCount = 0
    /// The request that would fire; `nil` after a cancel.
    private(set) var pending: RestTimerNotificationRequest?

    init(status: RestTimerNotificationPermission = .notDetermined) {
        self.status = status
    }

    func permission() async -> RestTimerNotificationPermission { status }

    func requestPermission() async -> RestTimerNotificationPermission {
        promptCount += 1
        status = answer
        return status
    }

    func schedule(_ request: RestTimerNotificationRequest) async {
        scheduled.append(request)
        pending = request
    }

    func cancel() async {
        cancelCount += 1
        pending = nil
    }
}

/// A Live Activity driver that records every call and keeps what would be on screen.
@MainActor
final class FakeRestTimerActivity: RestTimerActivityDriving {
    enum Event: Equatable {
        case show(RestTimerAttributes.ContentState, staleDate: Date?, mayStart: Bool)
        case finish(RestTimerAttributes.ContentState, removeAfter: Date)
        case end
    }

    var isEnabled = true
    /// While `true` no call comes back: a system that takes its time.
    var isStuck = false
    private(set) var events: [Event] = []
    /// What the Lock Screen would show; `nil` when there is no activity.
    private(set) var onScreen: RestTimerAttributes.ContentState?

    private func waitWhileStuck() async {
        while isStuck {
            try? await Task.sleep(for: .milliseconds(2))
        }
    }

    func show(_ content: RestTimerAttributes.ContentState, staleDate: Date?, mayStart: Bool) async {
        await waitWhileStuck()
        events.append(.show(content, staleDate: staleDate, mayStart: mayStart))
        if onScreen != nil || mayStart {
            onScreen = content
        }
    }

    func finish(_ content: RestTimerAttributes.ContentState, removeAfter: Date) async {
        await waitWhileStuck()
        events.append(.finish(content, removeAfter: removeAfter))
        if onScreen != nil {
            onScreen = content
        }
    }

    func end() async {
        await waitWhileStuck()
        events.append(.end)
        onScreen = nil
    }
}

/// An alarm service that records every call and keeps the one alarm that would ring.
@MainActor
final class FakeRestTimerAlarm: RestTimerAlarming {
    struct Alarm: Equatable {
        var endDate: Date
        var exerciseName: String
    }

    /// The permission as the "system" has it.
    var status: RestTimerAlarmPermission = .notDetermined
    /// What the user answers when asked.
    var answer: RestTimerAlarmPermission = .allowed
    /// `false`: the system refuses to schedule.
    var schedules = true
    private(set) var promptCount = 0
    private(set) var scheduled: [Alarm] = []
    private(set) var cancelCount = 0
    /// Every call of any kind: zero while "Loud alert" was never switched on.
    private(set) var callCount = 0
    /// The alarm that would ring; `nil` after a cancel.
    private(set) var pending: Alarm?

    func permission() -> RestTimerAlarmPermission {
        callCount += 1
        return status
    }

    func requestPermission() async -> RestTimerAlarmPermission {
        callCount += 1
        promptCount += 1
        status = answer
        return status
    }

    func schedule(at endDate: Date, exerciseName: String) async -> Bool {
        callCount += 1
        guard schedules else {
            pending = nil
            return false
        }
        let alarm = Alarm(endDate: endDate, exerciseName: exerciseName)
        scheduled.append(alarm)
        pending = alarm
        return true
    }

    func cancel() async {
        callCount += 1
        cancelCount += 1
        pending = nil
    }
}

/// Feedback that records the moments it would have played.
@MainActor
final class FakeRestTimerFeedback: RestTimerFeedbackPlaying {
    struct Call: Equatable {
        var exerciseName: String
        var sound: Bool
        var haptic: Bool
    }

    private(set) var calls: [Call] = []

    func restEnded(exerciseName: String, sound: Bool, haptic: Bool) {
        calls.append(Call(exerciseName: exerciseName, sound: sound, haptic: haptic))
    }
}

/// A rest timer controller on its own settings, with a test clock and fakes for everything outside.
@MainActor
final class RestTimerWorld {
    let scratch: ScratchDefaults
    let settings: SharedSettings
    let time = TestClock()
    let notifier: FakeRestTimerNotifier
    let activity = FakeRestTimerActivity()
    let alarm = FakeRestTimerAlarm()
    let feedback = FakeRestTimerFeedback()
    /// Whether the app is on screen.
    var isInForeground = true
    private(set) var controller: RestTimerController!

    init(permission: RestTimerNotificationPermission = .notDetermined) throws {
        scratch = try ScratchDefaults()
        settings = SharedSettings(defaults: scratch.defaults)
        notifier = FakeRestTimerNotifier(status: permission)
        controller = makeController()
    }

    /// A new controller on the same settings and the same "system", as after a relaunch.
    func makeController() -> RestTimerController {
        RestTimerController(
            settings: SharedSettings(defaults: scratch.defaults),
            clock: time.clock,
            environment: environment
        )
    }

    var environment: RestTimerEnvironment {
        RestTimerEnvironment(
            notifier: notifier,
            activity: activity,
            alarm: alarm,
            feedback: feedback,
            isAppInForeground: { [unowned self] in self.isInForeground },
            // Never wakes by itself: the tests move the clock and call `checkForEnd()`.
            sleep: { _ in try? await Task.sleep(for: .seconds(86_400)) },
            overMessageDuration: { RestTimerController.overMessageDuration },
            connectsToSystem: false
        )
    }

    /// Moves the clock, lets the controller look at it and waits for the notification and activity.
    func pass(_ seconds: TimeInterval) async {
        time.advance(by: seconds)
        controller.checkForEnd()
        await controller.settle()
    }

    func remove() {
        scratch.remove()
    }
}

// MARK: Tests

/// The rest timer with everything around it: the notification at the end, the Live Activity, the
/// feedback in the foreground, the buttons of the Live Activity (docs/SPEC.md, "Rest timer").
@MainActor
@Suite("Rest timer")
struct RestTimerControllerTests {
    @Test("A start asks for the permission once, schedules one notification and starts the activity")
    func start() async throws {
        let world = try RestTimerWorld()
        defer { world.remove() }
        let timer = world.controller!

        #expect(world.notifier.promptCount == 0, "Nothing is asked before the first rest")
        #expect(timer.notificationPermission == nil)

        timer.start(seconds: 90, exerciseName: "Squat", workoutID: Sample.id(1))
        await timer.settle()

        let state = try #require(timer.state)
        #expect(SharedSettings(defaults: world.scratch.defaults).restTimerState == state, "Every change is saved at once")
        #expect(world.notifier.promptCount == 1)
        #expect(timer.notificationPermission == .allowed)
        #expect(world.notifier.scheduled == [
            RestTimerNotificationRequest(fireIn: 90, exerciseName: "Squat", playsSound: true),
        ])
        #expect(world.activity.events == [
            .show(RestTimerAttributes.ContentState(state), staleDate: state.endDate, mayStart: true),
        ])
        #expect(world.activity.onScreen?.endDate == Sample.base.addingTimeInterval(90))
        #expect(world.activity.onScreen?.exerciseName == "Squat")
        #expect(world.feedback.calls.isEmpty)

        // The next rest replaces the notification and does not ask again.
        await world.pass(10)
        timer.start(seconds: 60, exerciseName: "Row")
        await timer.settle()
        #expect(world.notifier.promptCount == 1)
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 60, exerciseName: "Row", playsSound: true))
        #expect(world.activity.onScreen?.exerciseName == "Row")
    }

    @Test("Without the permission the timer runs, nothing is scheduled and the user is not asked twice")
    func permissionDenied() async throws {
        let world = try RestTimerWorld()
        defer { world.remove() }
        world.notifier.answer = .denied
        let timer = world.controller!

        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        #expect(world.notifier.promptCount == 1)
        #expect(timer.notificationPermission == .denied)
        #expect(world.notifier.scheduled.isEmpty)
        #expect(world.notifier.pending == nil)
        #expect(timer.isRunning(at: world.time.date))
        #expect(world.activity.onScreen != nil, "The Live Activity does not need the notification permission")

        timer.extend()
        timer.start(seconds: 30, exerciseName: "Row")
        await timer.settle()
        #expect(world.notifier.promptCount == 1)
        #expect(world.notifier.scheduled.isEmpty)

        // The end in the foreground still has its feedback.
        await world.pass(30)
        #expect(world.feedback.calls.count == 1)
        #expect(timer.isOver(at: world.time.date))
    }

    @Test("A permission that is already there is not asked for; a start in the background asks nothing")
    func permissionKnown() async throws {
        let allowed = try RestTimerWorld(permission: .allowed)
        defer { allowed.remove() }
        allowed.controller.start(seconds: 45, exerciseName: "Curl")
        await allowed.controller.settle()
        #expect(allowed.notifier.promptCount == 0)
        #expect(allowed.notifier.pending?.fireIn == 45)

        let background = try RestTimerWorld()
        defer { background.remove() }
        background.isInForeground = false
        background.controller.start(seconds: 45, exerciseName: "Curl")
        await background.controller.settle()
        #expect(background.notifier.promptCount == 0, "No prompt while the app is not on screen")
        #expect(background.notifier.pending == nil)
        #expect(background.controller.notificationPermission == .notDetermined)
        #expect(background.activity.onScreen == nil, "Only an app in the foreground may start an activity")
        #expect(background.activity.events.count == 1)
    }

    @Test("+30 moves the notification and the activity; a shorter rest too")
    func extend() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(seconds: 90, exerciseName: "Squat")
        await world.pass(20)

        timer.extend()
        await timer.settle()
        #expect(timer.secondsRemaining(at: world.time.date) == 100)
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 100, exerciseName: "Squat", playsSound: true))
        #expect(world.activity.onScreen?.endDate == Sample.base.addingTimeInterval(120))
        #expect(world.activity.onScreen?.startDate == Sample.base)

        timer.extend(by: -30)
        await timer.settle()
        #expect(world.notifier.pending?.fireIn == 70)
        #expect(world.activity.onScreen?.endDate == Sample.base.addingTimeInterval(90))
        #expect(world.feedback.calls.isEmpty)
    }

    @Test("Skip removes the notification and the activity and plays nothing")
    func skip() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(seconds: 90, exerciseName: "Squat")
        await world.pass(20)
        #expect(world.notifier.pending != nil)

        timer.skip()
        await timer.settle()
        #expect(timer.state?.wasSkipped == true)
        #expect(world.notifier.pending == nil)
        #expect(world.activity.onScreen == nil)
        #expect(world.activity.events.last == .end)

        // Time passing after a skip announces nothing.
        await world.pass(200)
        #expect(world.feedback.calls.isEmpty)
        #expect(timer.state?.wasSkipped == true)

        timer.clear()
        await timer.settle()
        #expect(timer.state == nil)
        #expect(SharedSettings(defaults: world.scratch.defaults).restTimerState == nil)
    }

    @Test("The buttons are reported, so that the exercise keeps its rest; a start and a clear are not")
    func reportsButtons() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        var reported: [RestTimerState] = []
        timer.didChange = { reported.append($0) }
        timer.start(seconds: 90, exerciseName: "Squat")
        #expect(reported.isEmpty)
        timer.extend(by: 30)
        #expect(reported.map(\.endDate) == [Sample.base.addingTimeInterval(120)])
        await world.pass(20)
        timer.skip()
        #expect(reported.count == 2 && reported.last == timer.state && reported.last?.wasSkipped == true)
        timer.clear()
        timer.skip()
        #expect(reported.count == 2)
    }

    @Test("The end in the foreground: feedback once, no notification, then the message goes away")
    func endInForeground() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(seconds: 90, exerciseName: "Squat")
        await world.pass(89)
        #expect(world.feedback.calls.isEmpty)
        #expect(timer.isRunning(at: world.time.date))

        await world.pass(1)
        #expect(timer.isOver(at: world.time.date))
        #expect(world.feedback.calls == [.init(exerciseName: "Squat", sound: true, haptic: true)])
        #expect(world.notifier.pending == nil, "In the foreground the app's own feedback is the alert")
        #expect(world.activity.onScreen == nil)

        // Looking again plays nothing again.
        await world.pass(1)
        timer.appDidBecomeActive()
        await timer.settle()
        #expect(world.feedback.calls.count == 1)
        #expect(timer.state != nil, "\"Rest over\" stays for a few seconds")

        await world.pass(RestTimerController.overMessageDuration)
        #expect(timer.state == nil)
        #expect(SharedSettings(defaults: world.scratch.defaults).restTimerState == nil)
    }

    @Test("Timer sound and haptics off: a silent notification and silent feedback")
    func settingsOff() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let settings = SharedSettings(defaults: world.scratch.defaults)
        let timer = RestTimerController(settings: settings, clock: world.time.clock, environment: world.environment)

        settings.timerSoundOn = false
        timer.start(seconds: 60, exerciseName: "Squat")
        await timer.settle()
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 60, exerciseName: "Squat", playsSound: false))

        // Switching the sound on while the rest runs writes the notification again.
        settings.timerSoundOn = true
        timer.alertSettingsDidChange()
        await timer.settle()
        #expect(world.notifier.pending?.playsSound == true)
        #expect(world.notifier.scheduled.count == 2)

        settings.timerSoundOn = false
        settings.hapticsOn = false
        world.time.advance(by: 60)
        timer.checkForEnd()
        await timer.settle()
        #expect(world.feedback.calls == [.init(exerciseName: "Squat", sound: false, haptic: false)])

        // Without a running rest a changed setting schedules nothing.
        timer.alertSettingsDidChange()
        await timer.settle()
        #expect(world.notifier.scheduled.count == 2)
    }

    @Test("The end in the background: the notification is left to the system, the activity says rest over")
    func endInBackground() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        let state = try #require(timer.state)

        world.isInForeground = false
        await world.pass(90)
        #expect(world.feedback.calls.isEmpty, "The system plays the notification; the app adds nothing")
        #expect(world.notifier.pending != nil, "The notification is not taken back")
        #expect(world.activity.events.last == .finish(
            RestTimerAttributes.ContentState(state, isOver: true),
            removeAfter: state.endDate.addingTimeInterval(RestTimerController.lockScreenOverDuration)
        ))
        #expect(world.activity.onScreen?.isOver == true)

        // However long the user stays away, the message waits for them.
        await world.pass(300)
        #expect(timer.isOver(at: world.time.date))

        world.isInForeground = true
        timer.appDidBecomeActive()
        await timer.settle()
        #expect(timer.isOver(at: world.time.date), "Back in the app: \"Rest over\" is shown")
        #expect(world.feedback.calls.isEmpty, "The moment has passed: no sound minutes later")
        #expect(world.notifier.pending == nil)
        #expect(world.activity.onScreen == nil)

        await world.pass(RestTimerController.overMessageDuration - 1)
        #expect(timer.state != nil)
        await world.pass(1)
        #expect(timer.state == nil)
    }

    @Test("After a relaunch a running rest gets its notification and activity again, without a prompt")
    func restore() async throws {
        let world = try RestTimerWorld()
        defer { world.remove() }
        world.notifier.answer = .allowed
        world.controller.start(seconds: 120, exerciseName: "Squat")
        await world.controller.settle()
        let saved = try #require(world.controller.state)
        #expect(world.notifier.promptCount == 1)

        world.time.advance(by: 20)
        let relaunched = world.makeController()
        #expect(relaunched.state == nil)
        relaunched.restoreAfterLaunch()
        await relaunched.settle()
        #expect(relaunched.state == saved)
        #expect(world.notifier.promptCount == 1)
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 100, exerciseName: "Squat", playsSound: true))
        #expect(world.activity.onScreen == RestTimerAttributes.ContentState(saved))

        // The rest ends 100 seconds later, in the relaunched app.
        world.time.advance(by: 100)
        relaunched.checkForEnd()
        await relaunched.settle()
        #expect(world.feedback.calls.count == 1)

        // A launch after the end: no old message, no notification left, no activity left.
        world.time.advance(by: 500)
        let later = world.makeController()
        later.restoreAfterLaunch()
        await later.settle()
        #expect(later.state == nil)
        #expect(world.notifier.pending == nil)
        #expect(world.activity.onScreen == nil)
        #expect(world.feedback.calls.count == 1)
    }

    @Test("A launch never asks for the permission, also with a rest that is still running")
    func restoreNeverPrompts() async throws {
        let world = try RestTimerWorld()
        defer { world.remove() }
        // A rest written by an earlier launch that had no permission yet.
        SharedSettings(defaults: world.scratch.defaults).restTimerState = RestTimerState.start(
            duration: 120,
            now: world.time.date,
            exerciseName: "Squat"
        )
        let timer = world.makeController()
        timer.restoreAfterLaunch()
        await timer.settle()
        #expect(timer.isRunning(at: world.time.date))
        #expect(world.notifier.promptCount == 0)
        #expect(world.notifier.pending == nil)
        // The status for the Settings screen is looked up without a prompt.
        await timer.refreshAlertStatus()
        #expect(timer.notificationPermission == .notDetermined)
        #expect(timer.liveActivitiesEnabled)
        world.activity.isEnabled = false
        world.notifier.status = .denied
        await timer.refreshAlertStatus()
        #expect(timer.notificationPermission == .denied)
        #expect(!timer.liveActivitiesEnabled)
    }

    @Test("A rest that was over long before it was shown gets no sound")
    func lateEnd() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(RestTimerState.start(duration: 30, now: world.time.date.addingTimeInterval(-90), exerciseName: "Squat"))
        await timer.settle()
        #expect(timer.isOver(at: world.time.date))
        #expect(world.feedback.calls.isEmpty)
        #expect(world.notifier.scheduled.isEmpty)
        #expect(world.activity.onScreen == nil)

        // +30 on a rest that is over starts a new rest with everything around it.
        timer.extend(by: 30)
        await timer.settle()
        #expect(timer.secondsRemaining(at: world.time.date) == 30)
        #expect(world.notifier.pending?.fireIn == 30)
        #expect(world.activity.onScreen?.isOver == false)
        await world.pass(30)
        #expect(world.feedback.calls.count == 1)
    }

    @Test("The timer goes when its workout is finished or discarded")
    func workoutGone() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        let workoutID = Sample.id(7)

        timer.start(seconds: 90, exerciseName: "Squat", workoutID: workoutID)
        timer.reconcile(openWorkoutID: workoutID)
        #expect(timer.state != nil, "The workout is still open")
        timer.reconcile(openWorkoutID: nil)
        #expect(timer.state == nil)
        await timer.settle()
        #expect(world.notifier.pending == nil)
        #expect(world.activity.onScreen == nil)

        timer.start(seconds: 90, exerciseName: "Squat", workoutID: workoutID)
        timer.reconcile(openWorkoutID: Sample.id(8))
        #expect(timer.state == nil, "Another workout is open now")

        // A timer that belongs to no workout (a free timer) is not touched.
        timer.start(seconds: 90, exerciseName: "Squat")
        timer.reconcile(openWorkoutID: nil)
        #expect(timer.state != nil)

        timer.start(seconds: 90, exerciseName: "Squat", workoutID: workoutID)
        timer.clear(ifWorkout: workoutID)
        await timer.settle()
        #expect(timer.state == nil)
        #expect(world.notifier.pending == nil)
        #expect(world.activity.onScreen == nil)
    }

    // MARK: Loud alert (alarm)

    @Test("A Live Activity that takes its time never holds the notification back")
    func slowLiveActivity() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        world.activity.isStuck = true

        // `settle()` would wait for the activity: look at the notification alone.
        func waitForNotification(pending: Bool) async {
            for _ in 0..<1_000 where (world.notifier.pending != nil) != pending {
                try? await Task.sleep(for: .milliseconds(2))
            }
        }

        timer.start(seconds: 60, exerciseName: "Squat")
        await waitForNotification(pending: true)
        #expect(world.notifier.pending?.fireIn == 60)
        #expect(world.activity.events.isEmpty, "The activity is still on its way")

        timer.skip()
        await waitForNotification(pending: false)
        #expect(world.notifier.pending == nil)

        timer.start(seconds: 90, exerciseName: "Row")
        await waitForNotification(pending: true)
        #expect(world.notifier.pending?.exerciseName == "Row")
        #expect(world.activity.events.isEmpty)

        // The calls to the activity were kept and arrive in their order.
        world.activity.isStuck = false
        await timer.settle()
        #expect(world.activity.events.count == 3)
        #expect(world.activity.events.dropFirst().first == .end)
        #expect(world.activity.onScreen?.exerciseName == "Row")
    }

    @Test("Loud alert off: the alarm service is never touched")
    func loudAlertOffTouchesNothing() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        #expect(!timer.isLoudAlertOn, "Off by default")

        timer.restoreAfterLaunch()
        await timer.refreshAlertStatus()
        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        timer.extend()
        await world.pass(10)
        timer.skip()
        await timer.settle()
        timer.start(seconds: 30, exerciseName: "Squat")
        await world.pass(30)
        timer.appDidBecomeActive()
        await world.pass(RestTimerController.overMessageDuration)
        timer.clear()
        await timer.settle()

        #expect(world.alarm.callCount == 0)
        #expect(timer.alarmPermission == nil)
        #expect(world.feedback.calls == [.init(exerciseName: "Squat", sound: true, haptic: true)])
    }

    @Test("Switching the loud alert on asks once; a rest then gets an alarm instead of the notification")
    func loudAlertOn() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!

        await timer.setLoudAlert(true)
        #expect(timer.isLoudAlertOn)
        #expect(SharedSettings(defaults: world.scratch.defaults).loudRestAlarmOn, "Saved at once")
        #expect(world.alarm.promptCount == 1, "Switching it on is the moment the app asks")
        #expect(timer.alarmPermission == .allowed)
        #expect(world.alarm.scheduled.isEmpty, "No rest, no alarm")

        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        #expect(world.alarm.pending == .init(endDate: Sample.base.addingTimeInterval(90), exerciseName: "Squat"))
        #expect(world.notifier.pending == nil, "The alarm rings: no notification on top")
        #expect(world.activity.onScreen != nil, "The Live Activity is shown as always")
        #expect(world.alarm.promptCount == 1)

        // Looking again schedules nothing again.
        timer.appDidBecomeActive()
        await timer.settle()
        #expect(world.alarm.scheduled.count == 1)

        // +30 moves the alarm.
        await world.pass(20)
        timer.extend()
        await timer.settle()
        #expect(world.alarm.scheduled.count == 2)
        #expect(world.alarm.pending?.endDate == Sample.base.addingTimeInterval(120))
        #expect(world.notifier.pending == nil)

        // Skip removes it.
        timer.skip()
        await timer.settle()
        #expect(world.alarm.pending == nil)
        #expect(world.notifier.pending == nil)

        // A second switch-on does not ask again.
        await timer.setLoudAlert(true)
        #expect(world.alarm.promptCount == 1)
    }

    @Test("Switching the loud alert while a rest runs swaps the alarm and the notification")
    func loudAlertSwitchedDuringARest() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        #expect(world.notifier.pending != nil)

        await timer.setLoudAlert(true)
        #expect(world.alarm.pending?.endDate == Sample.base.addingTimeInterval(90))
        #expect(world.notifier.pending == nil)

        await timer.setLoudAlert(false)
        #expect(!SharedSettings(defaults: world.scratch.defaults).loudRestAlarmOn)
        #expect(world.alarm.pending == nil)
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 90, exerciseName: "Squat", playsSound: true))
    }

    @Test("Alarms refused or failing: the notification is the fallback and Settings can say so")
    func loudAlertRefused() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        world.alarm.answer = .denied

        await timer.setLoudAlert(true)
        #expect(timer.isLoudAlertOn, "The wish stays; the hint in Settings says what is missing")
        #expect(timer.alarmPermission == .denied)

        timer.start(seconds: 90, exerciseName: "Squat")
        await timer.settle()
        #expect(world.alarm.scheduled.isEmpty)
        #expect(world.notifier.pending == RestTimerNotificationRequest(fireIn: 90, exerciseName: "Squat", playsSound: true))
        #expect(world.alarm.promptCount == 1, "A rest never asks for the alarm permission")

        // Allowed later in the system settings: the next look at the rest schedules the alarm.
        world.alarm.status = .allowed
        timer.appDidBecomeActive()
        await timer.settle()
        #expect(timer.alarmPermission == .allowed)
        #expect(world.alarm.pending != nil)
        #expect(world.notifier.pending == nil)

        // The system refuses to schedule: the notification again.
        world.alarm.schedules = false
        timer.extend()
        await timer.settle()
        #expect(world.alarm.pending == nil)
        #expect(world.notifier.pending?.fireIn == 120)
    }

    @Test("With an alarm the app plays no sound of its own; the alarm stops with the message")
    func loudAlertEndInForeground() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        await timer.setLoudAlert(true)
        timer.start(seconds: 60, exerciseName: "Squat")
        await timer.settle()
        await world.pass(60)

        #expect(timer.isOver(at: world.time.date))
        #expect(world.feedback.calls == [.init(exerciseName: "Squat", sound: false, haptic: false)], "Never both")
        #expect(world.alarm.pending != nil, "The alarm rings while \"Rest over\" is shown")

        await world.pass(RestTimerController.overMessageDuration)
        #expect(timer.state == nil)
        #expect(world.alarm.pending == nil, "The alarm goes with the message")
    }

    @Test("An alarm that rang in the background is stopped by coming back; a relaunch re-arms a running rest")
    func loudAlertBackgroundAndRelaunch() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        await timer.setLoudAlert(true)
        timer.start(seconds: 60, exerciseName: "Squat")
        await timer.settle()

        world.isInForeground = false
        await world.pass(60)
        #expect(world.alarm.pending != nil, "The system rings; the app leaves the alarm alone")
        #expect(world.feedback.calls.isEmpty)

        world.isInForeground = true
        timer.appDidBecomeActive()
        await timer.settle()
        #expect(world.alarm.pending == nil, "Coming back answers the alarm")
        #expect(timer.isOver(at: world.time.date))

        // A relaunch in the middle of a rest: the alarm is written again for the same end.
        timer.start(seconds: 90, exerciseName: "Row")
        await timer.settle()
        let end = try #require(timer.state?.endDate)
        world.time.advance(by: 30)
        let relaunched = world.makeController()
        relaunched.restoreAfterLaunch()
        await relaunched.settle()
        #expect(world.alarm.pending == .init(endDate: end, exerciseName: "Row"))
        #expect(world.alarm.promptCount == 1, "A launch asks nothing")

        // A launch after the end removes what is left.
        world.time.advance(by: 120)
        let later = world.makeController()
        later.restoreAfterLaunch()
        await later.settle()
        #expect(later.state == nil)
        #expect(world.alarm.pending == nil)
    }

    @Test("The buttons of the Live Activity move and remove the alarm")
    func loudAlertIntents() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        await timer.setLoudAlert(true)
        timer.start(seconds: 60, exerciseName: "Squat")
        await timer.settle()

        world.isInForeground = false
        await timer.perform(.extend(seconds: 30))
        #expect(world.alarm.pending?.endDate == Sample.base.addingTimeInterval(90))
        #expect(world.notifier.pending == nil)

        await timer.perform(.skip)
        #expect(world.alarm.pending == nil)
        #expect(world.activity.onScreen == nil)
    }

    @Test("Stopping the alarm closes the message of its own rest and leaves a newer rest alone")
    func loudAlertStopped() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        await timer.setLoudAlert(true)
        timer.start(seconds: 60, exerciseName: "Squat")
        await timer.settle()
        let firstEnd = try #require(timer.state?.endDate)

        // The intent carries the end of its rest as text.
        let text = StopRestAlarmIntent.text(for: firstEnd)
        #expect(StopRestAlarmIntent.date(from: text) == firstEnd)
        #expect(StopRestAlarmIntent.date(from: "") == nil)
        #expect(StopRestAlarmIntent.date(from: "soon") == nil)

        // While the rest still runs a stop changes nothing (it cannot happen, the alarm has not rung).
        await timer.perform(.alarmStopped(restEnd: firstEnd))
        #expect(timer.isRunning(at: world.time.date))

        world.isInForeground = false
        await world.pass(61)
        await timer.perform(.alarmStopped(restEnd: firstEnd))
        #expect(timer.state == nil, "Stopping the alarm answers \"Rest over\"")
        #expect(world.activity.onScreen == nil)
        #expect(world.alarm.pending == nil)

        // The alarm of the old rest, stopped late: the new rest goes on.
        world.isInForeground = true
        timer.start(seconds: 90, exerciseName: "Row")
        await timer.settle()
        await timer.perform(.alarmStopped(restEnd: firstEnd))
        #expect(timer.state?.exerciseName == "Row")
        #expect(world.alarm.pending?.exerciseName == "Row")
        await world.pass(90)
        await timer.perform(.alarmStopped(restEnd: firstEnd))
        #expect(timer.isOver(at: world.time.date), "Still the wrong rest")

        // Without the app's services the same rules hold for the stored timer.
        let settings = SharedSettings(defaults: world.scratch.defaults)
        let stored = try #require(settings.restTimerState)
        #expect(RestTimerHeadless.apply(.alarmStopped(restEnd: firstEnd), to: settings, now: world.time.date) == nil)
        #expect(settings.restTimerState == stored, "Another rest: nothing changes")
        RestTimerHeadless.apply(.alarmStopped(restEnd: stored.endDate), to: settings, now: world.time.date)
        #expect(settings.restTimerState == nil)
    }

    @Test("The buttons of the Live Activity change the timer, the notification and the activity")
    func intents() async throws {
        let world = try RestTimerWorld(permission: .allowed)
        defer { world.remove() }
        let timer = world.controller!
        timer.start(seconds: 90, exerciseName: "Squat")
        await world.pass(30)

        // The app is suspended behind the Lock Screen.
        world.isInForeground = false
        await timer.perform(.extend(seconds: RestTimerIntentAction.extensionSeconds))
        #expect(timer.secondsRemaining(at: world.time.date) == 90)
        #expect(world.notifier.pending?.fireIn == 90)
        #expect(world.activity.onScreen?.endDate == Sample.base.addingTimeInterval(120))

        await timer.perform(.skip)
        #expect(timer.state?.wasSkipped == true)
        #expect(world.notifier.pending == nil)
        #expect(world.activity.onScreen == nil)

        // "Done" on a rest that ended behind the Lock Screen.
        world.isInForeground = true
        timer.start(seconds: 60, exerciseName: "Row")
        await timer.settle()
        world.isInForeground = false
        await world.pass(60)
        #expect(world.activity.onScreen?.isOver == true)
        await timer.perform(.dismiss)
        #expect(timer.state == nil)
        #expect(world.activity.onScreen == nil)
        #expect(world.notifier.pending == nil)

        // "Skip" pressed on an activity that had not switched to "rest over" yet.
        world.isInForeground = true
        timer.start(seconds: 60, exerciseName: "Row")
        await timer.settle()
        world.isInForeground = false
        world.time.advance(by: 61)
        await timer.perform(.skip)
        #expect(timer.state == nil)
        #expect(world.activity.onScreen == nil)
        #expect(world.feedback.calls.isEmpty)
    }

    @Test("Without the app's services a button still changes the stored timer")
    func headless() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        let settings = SharedSettings(defaults: scratch.defaults)
        let now = Sample.base

        #expect(RestTimerHeadless.apply(.extend(seconds: 30), to: settings, now: now) == nil, "No timer: nothing to do")
        #expect(settings.restTimerState == nil)

        settings.restTimerState = RestTimerState.start(duration: 90, now: now, exerciseName: "Squat")
        let extended = try #require(RestTimerHeadless.apply(.extend(seconds: 30), to: settings, now: now.addingTimeInterval(10)))
        #expect(extended.endDate == now.addingTimeInterval(120))
        #expect(settings.restTimerState == extended)

        #expect(RestTimerHeadless.apply(.skip, to: settings, now: now.addingTimeInterval(20)) == nil)
        #expect(settings.restTimerState?.wasSkipped == true)

        settings.restTimerState = RestTimerState.start(duration: 90, now: now, exerciseName: "Squat")
        #expect(RestTimerHeadless.apply(.skip, to: settings, now: now.addingTimeInterval(200)) == nil)
        #expect(settings.restTimerState == nil, "Skip after the end closes the message")

        settings.restTimerState = RestTimerState.start(duration: 90, now: now, exerciseName: "Squat")
        #expect(RestTimerHeadless.apply(.dismiss, to: settings, now: now.addingTimeInterval(200)) == nil)
        #expect(settings.restTimerState == nil)
    }

    @Test("What the Live Activity shows: the countdown range and when it says rest over")
    func activityContent() {
        let timer = RestTimerState.start(duration: 90, now: Sample.base, exerciseName: "Squat")
        let content = RestTimerAttributes.ContentState(timer)
        #expect(content.startDate == Sample.base)
        #expect(content.endDate == Sample.base.addingTimeInterval(90))
        #expect(content.exerciseName == "Squat")
        #expect(content.countdownRange == Sample.base...Sample.base.addingTimeInterval(90))
        #expect(!content.isFinished(isStale: false, at: Sample.base.addingTimeInterval(89)))
        #expect(content.isFinished(isStale: false, at: Sample.base.addingTimeInterval(90)))
        #expect(content.isFinished(isStale: true, at: Sample.base), "The system marked the content as stale")
        #expect(RestTimerAttributes.ContentState(timer, isOver: true).isFinished(isStale: false, at: Sample.base))

        // A start after the end never gives an invalid range.
        let odd = RestTimerAttributes.ContentState(
            startDate: Sample.base.addingTimeInterval(10),
            endDate: Sample.base,
            exerciseName: ""
        )
        #expect(odd.countdownRange == Sample.base...Sample.base)
    }

    @Test("A test launch gets no notifications and no Live Activity unless it asks for them")
    func environmentOfALaunch() async {
        #expect(RestTimerEnvironment.forLaunch(LaunchOptions()).connectsToSystem, "The product uses the real services")

        let uiTest = LaunchOptions(arguments: ["-uiTesting"], environment: [:])
        let inert = RestTimerEnvironment.forLaunch(uiTest)
        #expect(!inert.connectsToSystem)
        #expect(await inert.notifier.requestPermission() == .notDetermined)
        #expect(inert.notifier is InertRestTimerNotifier)
        #expect(inert.activity is InertRestTimerActivity)
        #expect(inert.feedback is InertRestTimerFeedback)
        #expect(inert.alarm is InertRestTimerAlarm)
        #expect(await inert.alarm.requestPermission() == .allowed)

        let denied = RestTimerEnvironment.forLaunch(
            LaunchOptions(arguments: ["-uiTesting", "-uiTestingTimerAlerts", "denied"], environment: [:])
        )
        #expect(await denied.notifier.permission() == .denied)
        #expect(denied.alarm.permission() == .denied)
        #expect(!denied.connectsToSystem)

        let system = RestTimerEnvironment.forLaunch(
            LaunchOptions(arguments: ["-uiTesting", "-uiTestingTimerAlerts", "system"], environment: [:])
        )
        #expect(system.connectsToSystem)
        #expect(system.notifier is RestTimerSystemNotifier)
        #expect(system.alarm is RestTimerSystemAlarm)

        // The process that hosts these tests is a test launch itself.
        #expect(!RestTimerEnvironment.forLaunch().connectsToSystem)
    }

    @Test("The system's notification status maps to allowed, denied or not asked")
    func permissionMapping() {
        #expect(RestTimerSystemNotifier.permission(for: .notDetermined) == .notDetermined)
        #expect(RestTimerSystemNotifier.permission(for: .denied) == .denied)
        #expect(RestTimerSystemNotifier.permission(for: .authorized) == .allowed)
        #expect(RestTimerSystemNotifier.permission(for: .provisional) == .allowed)
        #expect(RestTimerSystemNotifier.permission(for: .ephemeral) == .allowed)
    }

    @Test("The end sound is in the app bundle")
    func endSound() {
        #expect(Bundle.main.url(forResource: RestTimerSystemFeedback.soundName, withExtension: "wav") != nil)
    }
}
