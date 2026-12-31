import ActivityKit
import Foundation

/// Updates and ends the Live Activity of the rest timer. Starting one is the app's job
/// (`RestTimerLiveActivityDriver`): only an app in the foreground may do that.
///
/// The functions look the running activities up every time instead of keeping a reference, so they
/// work after a relaunch and from the intents of the activity's buttons.
enum RestTimerActivityCenter {
    /// Whether the user allows Live Activities for the app (Settings › NextSet › Live Activities).
    static var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// Shows `state` in the activity that is on screen.
    /// - Parameters:
    ///   - state: The new content.
    ///   - staleDate: When the system should mark the content as out of date; the end of the rest for
    ///     a running timer, `nil` for a rest that is over.
    /// - Returns: `false` when there is no activity to update.
    @discardableResult
    static func update(_ state: RestTimerAttributes.ContentState, staleDate: Date?) async -> Bool {
        let live = Activity<RestTimerAttributes>.activities.filter { activity in
            activity.activityState == .active || activity.activityState == .stale
        }
        guard let first = live.first else { return false }
        var state = state
        if state.next == nil {
            // "+30 s" of the Lock Screen knows the timer only: the set that is next stays.
            state.next = first.content.state.next
        }
        await first.update(ActivityContent(state: state, staleDate: staleDate))
        // There is one timer, so there is one activity: anything else is a leftover.
        for extra in live.dropFirst() {
            await extra.end(nil, dismissalPolicy: .immediate)
        }
        return true
    }

    /// Ends the activity with `state` as its last content. The Dynamic Island lets go of it at once;
    /// the Lock Screen keeps showing it until `removeAfter`.
    static func finish(_ state: RestTimerAttributes.ContentState, removeAfter: Date) async {
        for activity in Activity<RestTimerAttributes>.activities {
            var state = state
            // The set that waits stays readable after the rest.
            if state.next == nil { state.next = activity.content.state.next }
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(removeAfter))
        }
    }

    /// Removes every rest timer activity from the Lock Screen and the Dynamic Island at once.
    static func endAll() async {
        for activity in Activity<RestTimerAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
