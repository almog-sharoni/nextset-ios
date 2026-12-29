import XCTest

/// The five root tabs, in the order of the tab bar (the order of `AppTab.allCases` in the app).
enum UITestTab: Int, CaseIterable, Sendable {
    case today
    case history
    case progress
    case body
    case more

    /// Accessibility identifier of an element on the tab's root screen (`AppTab.screenAccessibilityIdentifier`).
    var screenIdentifier: String {
        switch self {
        case .today: "screen.today"
        case .history: "screen.history"
        case .progress: "screen.progress"
        case .body: "screen.body"
        case .more: "screen.more"
        }
    }
}

extension XCUIApplication {
    /// The tab bar item of a root tab.
    ///
    /// Tabs are found by position, which is the same in every language (in a right-to-left layout the
    /// first tab is the right-most one, and still the first button of the tab bar). Do not look tabs up
    /// by accessibility identifier: an identifier set on a SwiftUI `Tab` reached the tab bar in some CI
    /// runs and not in others.
    @MainActor
    func tabButton(_ tab: UITestTab) -> XCUIElement {
        tabBars.firstMatch.buttons.element(boundBy: tab.rawValue)
    }

    /// Taps a root tab and waits for its screen.
    /// - Returns: `false` when the screen's identifier (`screen.<tab>`) did not appear within `timeout` seconds.
    @MainActor
    @discardableResult
    func openTab(_ tab: UITestTab, timeout: TimeInterval = 15) -> Bool {
        tabButton(tab).tap()
        return descendants(matching: .any)[tab.screenIdentifier].firstMatch.waitForExistence(timeout: timeout)
    }
}
