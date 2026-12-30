import SwiftUI

/// The five root tabs of the app (ARCHITECTURE section 5), in display order.
enum AppTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case today
    case history
    case progress
    case body
    case more

    var id: String { rawValue }

    /// Localized tab title.
    var title: LocalizedStringResource {
        switch self {
        case .today: LocalizedStringResource("Today", comment: "Tab title: the workout due today")
        case .history: LocalizedStringResource("History", comment: "Tab title: past workouts")
        case .progress: LocalizedStringResource("Progress", comment: "Tab title: exercise progress and records")
        case .body: LocalizedStringResource("Body", comment: "Tab title: body weight and waist measurements")
        case .more: LocalizedStringResource("More", comment: "Tab title: plan, exercise library, tools, settings, backup")
        }
    }

    /// SF Symbol shown in the tab bar (docs/DESIGN.md section 3).
    var systemImage: String {
        switch self {
        case .today: "figure.strengthtraining.traditional"
        case .history: "calendar"
        case .progress: "chart.line.uptrend.xyaxis"
        case .body: "scalemass"
        case .more: "ellipsis.circle"
        }
    }

    /// Stable, language-independent accessibility identifier of the tab's root screen, for UI tests:
    /// `screen.today`, … The tab bar items themselves have no identifier: UI tests find them by position
    /// (`app.tabButton(.today)` in `Tests/NextSetUITests/Support`), because an identifier set on a `Tab`
    /// did not reach the tab bar in every CI run.
    var screenAccessibilityIdentifier: String { "screen.\(rawValue)" }
}
