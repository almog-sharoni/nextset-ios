import XCTest

/// Launches the app and checks the three root tabs, once in English and once in Hebrew.
/// Each run saves a screenshot (`tabs-en`, `tabs-he`) that CI publishes.
final class TabsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testThreeTabsInEnglish() throws {
        try checkTabs(in: .english)
    }

    @MainActor
    func testThreeTabsInHebrew() throws {
        try checkTabs(in: .hebrew)
    }

    /// Checks that all three tabs exist with the expected titles, that their order follows the layout
    /// direction of the language, and that each tab shows its own screen.
    @MainActor
    private func checkTabs(in language: UITestLanguage) throws {
        let app = launchApp(language: language)

        let tabBar = app.tabBars.firstMatch
        if !tabBar.waitForExistence(timeout: 60) {
            attachScreenshot(named: "tabs-\(language.code)-missing")
            attachHierarchy(of: app, named: "hierarchy-\(language.code)")
            XCTFail("The tab bar did not appear")
            return
        }
        attachScreenshot(named: "tabs-\(language.code)")

        let buttons = UITestTab.allCases.map { app.tabButton($0) }
        let titles = buttons.map { $0.exists ? $0.label : "<missing>" }
        if titles != language.tabTitles || tabBar.buttons.count != UITestTab.allCases.count {
            attachHierarchy(of: app, named: "hierarchy-\(language.code)")
        }
        XCTAssertEqual(tabBar.buttons.count, UITestTab.allCases.count, "Number of tabs")
        XCTAssertEqual(titles, language.tabTitles, "Tab titles in \(language.code)")

        // Order on screen: the first tab is leading, so on the left in English and on the right in Hebrew.
        let positions = buttons.map { $0.frame.midX }
        let expected = language.isRightToLeft ? positions.sorted(by: >) : positions.sorted(by: <)
        XCTAssertEqual(positions, expected, "Tab order must follow the layout direction of \(language.code)")
        XCTAssertEqual(Set(positions).count, positions.count, "Every tab has its own place")

        // Every tab opens its own screen. Go backwards so that the run ends on the first tab.
        for tab in UITestTab.allCases.reversed() {
            if !app.openTab(tab) {
                attachHierarchy(of: app, named: "hierarchy-\(language.code)-\(tab.screenIdentifier)")
                XCTFail("\(tab.screenIdentifier) did not appear after tapping tab \(tab)")
                return
            }
        }
    }
}
