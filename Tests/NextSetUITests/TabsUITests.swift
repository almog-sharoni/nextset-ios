import XCTest

/// Launches the app and checks the five root tabs, once in English and once in Hebrew.
/// Each run saves a screenshot (`tabs-en`, `tabs-he`) that CI publishes in the `screenshots` artifact.
final class TabsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFiveTabsInEnglish() throws {
        try checkTabs(in: .english)
    }

    @MainActor
    func testFiveTabsInHebrew() throws {
        try checkTabs(in: .hebrew)
    }

    /// Checks that all five tabs exist with the expected titles, that their order follows the layout
    /// direction of the language, and that each tab shows its own screen.
    @MainActor
    private func checkTabs(in language: UITestLanguage) throws {
        let app = launchApp(language: language)

        let firstTab = app.buttons[language.tabTitles[0].identifier].firstMatch
        if !firstTab.waitForExistence(timeout: 60) {
            attachScreenshot(named: "tabs-\(language.code)-missing")
            attachHierarchy(of: app, named: "hierarchy-\(language.code)")
            XCTFail("The tab bar did not appear (looked for \(language.tabTitles[0].identifier))")
            return
        }
        attachScreenshot(named: "tabs-\(language.code)")

        var buttons: [XCUIElement] = []
        for (identifier, title) in language.tabTitles {
            let button = app.buttons[identifier].firstMatch
            guard button.waitForExistence(timeout: 10) else {
                attachHierarchy(of: app, named: "hierarchy-\(language.code)")
                XCTFail("Tab \(identifier) is missing")
                return
            }
            XCTAssertEqual(button.label, title, "Title of \(identifier) in \(language.code)")
            buttons.append(button)
        }

        // Order on screen: the first tab is leading, so on the left in English and on the right in Hebrew.
        let positions = buttons.map { $0.frame.midX }
        let expected = language.isRightToLeft ? positions.sorted(by: >) : positions.sorted(by: <)
        XCTAssertEqual(positions, expected, "Tab order must follow the layout direction of \(language.code)")
        XCTAssertEqual(Set(positions).count, positions.count, "Every tab has its own place")

        // Every tab opens its own screen. Go backwards so that the run ends on the first tab.
        for (button, (identifier, _)) in zip(buttons, language.tabTitles).reversed() {
            button.tap()
            let screen = identifier.replacingOccurrences(of: "tab.", with: "screen.")
            if !app.staticTexts[screen].firstMatch.waitForExistence(timeout: 10) {
                attachHierarchy(of: app, named: "hierarchy-\(language.code)-\(screen)")
                XCTFail("Screen \(screen) did not appear after tapping \(identifier)")
                return
            }
        }
    }
}
