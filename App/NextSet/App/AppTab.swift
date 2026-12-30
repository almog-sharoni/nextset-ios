import SwiftUI

/// The three root tabs of the app (docs/DESIGN.md section 3), in display order.
enum AppTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case today
    case plan
    case progress

    var id: String { rawValue }

    /// Localized tab title.
    var title: LocalizedStringResource {
        switch self {
        case .today: LocalizedStringResource("Today", comment: "Tab title: the workout due today")
        case .plan: LocalizedStringResource("Plan", comment: "Tab title: the workouts of the week")
        case .progress: LocalizedStringResource("Progress", comment: "Tab title: exercise progress and records")
        }
    }

    /// SF Symbol shown in the tab bar.
    var systemImage: String {
        switch self {
        case .today: "circle.circle"
        case .plan: "list.bullet.rectangle.portrait"
        case .progress: "chart.line.uptrend.xyaxis"
        }
    }

    /// Stable, language-independent accessibility identifier of the tab's root screen, for UI tests:
    /// `screen.today`, … The tab bar items themselves have no identifier: UI tests find them by position
    /// (`app.tabButton(.today)` in `Tests/NextSetUITests/Support`), because an identifier set on a `Tab`
    /// did not reach the tab bar in every CI run.
    var screenAccessibilityIdentifier: String { "screen.\(rawValue)" }
}
