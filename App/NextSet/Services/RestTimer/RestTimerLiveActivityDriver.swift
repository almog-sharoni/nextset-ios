import ActivityKit
import Foundation

/// The Live Activity of the rest timer through ActivityKit: starts it when a rest starts in the
/// foreground, updates it on +30 s and ends it when the rest is skipped, cleared or over.
///
/// The widget extension draws it (`RestTimerLiveActivity`). Updating and ending are shared with the
/// buttons of the activity (`RestTimerActivityCenter`).
@MainActor
final class RestTimerLiveActivityDriver: RestTimerActivityDriving {
    /// Creates the driver.
    init() {}

    var isEnabled: Bool {
        RestTimerActivityCenter.areActivitiesEnabled
    }

    func show(_ content: RestTimerAttributes.ContentState, staleDate: Date?, mayStart: Bool) async {
        if await RestTimerActivityCenter.update(content, staleDate: staleDate) {
            return
        }
        guard mayStart, RestTimerActivityCenter.areActivitiesEnabled else { return }
        do {
            _ = try Activity<RestTimerAttributes>.request(
                attributes: RestTimerAttributes(),
                content: ActivityContent(state: content, staleDate: staleDate),
                pushType: nil
            )
        } catch {
            // Live Activities are off, or the system refused: the timer works without one.
        }
    }

    func finish(_ content: RestTimerAttributes.ContentState, removeAfter: Date) async {
        await RestTimerActivityCenter.finish(content, removeAfter: removeAfter)
    }

    func end() async {
        await RestTimerActivityCenter.endAll()
    }
}
