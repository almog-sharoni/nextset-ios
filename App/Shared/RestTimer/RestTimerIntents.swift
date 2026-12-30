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

    /// The seconds the "+0:30" button adds.
    static let extensionSeconds = 30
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
        guard let timer = apply(action, to: settings, now: now) else {
            RestTimerNotificationCenter.removePending()
            RestTimerNotificationCenter.removeDelivered()
            await RestTimerActivityCenter.endAll()
            return
        }
        RestTimerNotificationCenter.removeDelivered()
        await RestTimerNotificationCenter.movePending(toFireIn: timer.remaining(at: now))
        await RestTimerActivityCenter.update(RestTimerAttributes.ContentState(timer), staleDate: timer.endDate)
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
