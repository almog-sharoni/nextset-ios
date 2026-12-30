import XCTest

/// The root tabs, in tab bar order (the same order as `AppTab.allCases` in the app).
enum UITestTab: Int, CaseIterable, Sendable {
    case today
    case plan
    case progress

    /// Accessibility identifier of an element on the tab's root screen (`AppTab.screenAccessibilityIdentifier`).
    var screenIdentifier: String { "screen.\(self)" }
}

/// The screens that are not a tab (`AppDestination` in the app), and the gallery of the seams between features.
enum UITestScreen: String, CaseIterable, Sendable {
    case history, body, library, settings, backup, about
    /// Only with `UITestLaunch.showsGallery`.
    case seams

    /// The tab the screen belongs to.
    var tab: UITestTab {
        switch self {
        case .history, .body: .progress
        case .library: .plan
        case .settings, .backup, .about, .seams: .today
        }
    }

    /// Whether the entry is on the Settings screen.
    var isBehindSettings: Bool {
        switch self {
        case .backup, .about, .seams: true
        case .history, .body, .library, .settings: false
        }
    }

    /// Identifier of an element on the screen.
    var screenIdentifier: String { "screen.\(rawValue)" }
    /// Identifier of the row or button that opens the screen (`AppDestination.entryAccessibilityIdentifier`).
    var entryIdentifier: String { "open.\(rawValue)" }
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

    /// Taps a root tab and waits for its root screen. When the tab shows a pushed screen, a second tap goes back to its root.
    /// - Returns: `false` when the screen's identifier (`screen.<tab>`) did not appear within `timeout` seconds.
    @MainActor
    @discardableResult
    func openTab(_ tab: UITestTab, timeout: TimeInterval = 15) -> Bool {
        let screen = element(tab.screenIdentifier)
        tabButton(tab).tap()
        if screen.waitForExistence(timeout: 4) { return true }
        tabButton(tab).tap()
        return screen.waitForExistence(timeout: timeout)
    }

    /// Opens a screen that is not a tab from its place: the gear on Today, a row on Progress or Plan, a row of the settings.
    /// Works from every screen that shows the tab bar.
    /// - Returns: `false` when the screen's identifier (`screen.<name>`) did not appear.
    @MainActor
    func openScreen(_ screen: UITestScreen) -> Bool {
        let target = element(screen.screenIdentifier)
        guard openTab(screen.tab) else { return false }
        if screen.isBehindSettings {
            guard tapEntry(UITestScreen.settings.entryIdentifier, until: element(UITestScreen.settings.screenIdentifier)) else {
                return false
            }
        }
        return tapEntry(screen.entryIdentifier, until: target)
    }

    /// Scrolls to an entry, taps it and waits for its screen. A tap is lost now and then on a busy simulator: it tries twice.
    @MainActor
    private func tapEntry(_ identifier: String, until target: XCUIElement) -> Bool {
        let entry = element(identifier)
        if !entry.waitForExistence(timeout: 5) || !entry.isHittable {
            guard scrollUp(to: entry, maxSwipes: 12) else { return false }
        }
        entry.tap()
        if target.waitForExistence(timeout: 8) { return true }
        if entry.exists, entry.isHittable { entry.tap() }
        return target.waitForExistence(timeout: 8)
    }
}
