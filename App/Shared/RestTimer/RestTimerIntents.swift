import AppIntents
import Foundation
import LiftCore
import LiftData

// The buttons of the rest timer's Live Activity (Lock Screen and Dynamic Island).
//
// Each button runs a `LiveActivityIntent`. The file is compiled into the app and into the widget
// extension: the extension needs the types to build the buttons, and the system runs `perform()` in
// the APP's process (it starts the app in the background when it is not running), where
// `RestTimerController` changes the timer, reschedules the notification and updates the activity.

/// What a button of the Live Activity asks for.
enum RestTimerIntentAction: Hashable, Sendable {
    /// Add time to the rest ("+0:30"). On a rest that is over this starts a new rest of that length.
    case extend(seconds: Int)
    /// End the rest now.
    case skip
    /// Close the "Rest over" message.
    case dismiss
    /// The alarm of the rest that ended at `restEnd` was stopped ("Loud alert"): close the "Rest
    /// over" message of that rest. A newer rest is left alone.
    case alarmStopped(restEnd: Date)

    /// The seconds the "+0:30" button adds.
    static let extensionSeconds = 30

    /// Whether the alarm that was set for `restEnd` is the alarm of `timer`, and that rest is over.
    static func alarm(endingAt restEnd: Date, belongsTo timer: RestTimerState, now: Date) -> Bool {
        abs(timer.endDate.timeIntervalSince(restEnd)) < 1 && timer.isFinished(at: now) && !timer.wasSkipped
    }
}

/// Connects the intents with the rest timer of the running app.
///
/// `RestTimerController.restoreAfterLaunch()` registers itself here once per launch. When nobody is
/// registered (the store could not be opened, so the app has no services), ``RestTimerHeadless``
/// changes the shared state directly, so a button never does nothing.
@MainActor
enum RestTimerIntentBridge {
    /// Performs an action and returns when the notification and the Live Activity are up to date.
    typealias Handler = @MainActor (RestTimerIntentAction) async -> Void

    /// The handler of the running app; `nil` when the app has no rest timer service.
    private(set) static var handler: Handler?

    /// Registers the handler of the running app, or removes it with `nil`.
    static func connect(_ handler: Handler?) {
        self.handler = handler
    }

    /// Performs `action` with the app's rest timer, or without it when there is none.
    static func perform(_ action: RestTimerIntentAction) async {
        if let handler {
            await handler(action)
        } else {
            await RestTimerHeadless.perform(action, settings: .shared, now: Date())
        }
    }
}

/// The rest timer without the app's services: changes the timer in the shared settings, moves or
/// removes the notification and updates or ends the Live Activity.
@MainActor
enum RestTimerHeadless {
    /// Performs `action` on the timer stored in `settings`.
    /// - Parameters:
    ///   - action: What the button asked for.
    ///   - settings: Where the timer is stored.
    ///   - now: The current time.
    static func perform(_ action: RestTimerIntentAction, settings: SharedSettings, now: Date) async {
        if case .alarmStopped(let restEnd) = action {
            guard let timer = settings.restTimerState,
                  RestTimerIntentAction.alarm(endingAt: restEnd, belongsTo: timer, now: now)
            else {
                // No rest, or the alarm of an older rest: nothing changes.
                return
            }
        }
        let usesAlarm = settings.loudRestAlarmOn
        guard let timer = apply(action, to: settings, now: now) else {
            RestTimerNotificationCenter.removePending()
            RestTimerNotificationCenter.removeDelivered()
            if usesAlarm {
                RestTimerAlarmCenter.removeAll()
            }
            await RestTimerActivityCenter.endAll()
            return
        }
        RestTimerNotificationCenter.removeDelivered()
        var alarmIsSet = false
        if usesAlarm {
            alarmIsSet = await RestTimerAlarmCenter.schedule(
                at: timer.endDate,
                title: RestTimerAlarmCenter.title(language: settings.languageCode),
                soundName: settings.restSound.alarmFileName
            )
        }
        if alarmIsSet {
            RestTimerNotificationCenter.removePending()
        } else {
            await RestTimerNotificationCenter.movePending(toFireIn: timer.remaining(at: now))
        }
        var content = RestTimerAttributes.ContentState(timer)
        content.language = settings.languageCode
        await RestTimerActivityCenter.update(content, staleDate: timer.endDate)
    }

    /// Changes the stored timer and nothing else.
    /// - Returns: The timer when it runs after the change; `nil` when nothing should be on the Lock
    ///   Screen any more (no timer, skipped, dismissed).
    @discardableResult
    static func apply(_ action: RestTimerIntentAction, to settings: SharedSettings, now: Date) -> RestTimerState? {
        guard var timer = settings.restTimerState else { return nil }
        switch action {
        case .extend(let seconds):
            timer.extend(by: TimeInterval(seconds), now: now)
            settings.restTimerState = timer
            return timer.isRunning(at: now) && !timer.wasSkipped ? timer : nil
        case .skip:
            timer.skip(now: now)
            settings.restTimerState = timer.wasSkipped ? timer : nil
            return nil
        case .dismiss:
            settings.restTimerState = nil
            return nil
        case .alarmStopped(let restEnd):
            guard RestTimerIntentAction.alarm(endingAt: restEnd, belongsTo: timer, now: now) else {
                // Another rest: nothing changes.
                return timer.isRunning(at: now) && !timer.wasSkipped ? timer : nil
            }
            settings.restTimerState = nil
            return nil
        }
    }
}

/// "+0:30": adds half a minute to the rest.
struct ExtendRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add rest time"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await RestTimerIntentBridge.perform(.extend(seconds: RestTimerIntentAction.extensionSeconds))
        return .result()
    }
}

/// "Skip": ends the rest now.
struct SkipRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await RestTimerIntentBridge.perform(.skip)
        return .result()
    }
}

/// "Done": closes the "Rest over" message of a rest that ran to its end.
struct DismissRestTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Close the rest timer"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await RestTimerIntentBridge.perform(.dismiss)
        return .result()
    }
}

/// Runs when the alarm at the end of a rest is stopped ("Loud alert (alarm)", `RestTimerAlarmCenter`):
/// closes the "Rest over" message of that rest in the app and on the Lock Screen.
struct StopRestAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop the rest alarm"
    static let isDiscoverable = false

    /// The end of the rest the alarm was set for, as text (seconds since the reference date). The
    /// system stores the intent with the alarm, so the value survives a relaunch of the app.
    @Parameter(title: "End of the rest")
    var restEnd: String

    init() {
        restEnd = ""
    }

    /// Creates the intent of the alarm of one rest.
    /// - Parameter restEnd: ``text(for:)`` of the end of that rest.
    init(restEnd: String) {
        self.restEnd = restEnd
    }

    /// The end of a rest as the text the intent carries.
    static func text(for date: Date) -> String {
        String(date.timeIntervalSinceReferenceDate)
    }

    /// The end of the rest a text stands for; `nil` when it cannot be read.
    static func date(from text: String) -> Date? {
        guard let seconds = Double(text), seconds.isFinite else { return nil }
        return Date(timeIntervalSinceReferenceDate: seconds)
    }

    func perform() async throws -> some IntentResult {
        if let date = Self.date(from: restEnd) {
            await RestTimerIntentBridge.perform(.alarmStopped(restEnd: date))
        }
        return .result()
    }
}
