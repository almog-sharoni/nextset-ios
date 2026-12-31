import XCTest

/// The screens that are not a tab: each opens from its place with the right title and a way back, in English and Hebrew.
final class ScreensUITests: XCTestCase {
    private static let titles: [UITestScreen: (english: String, hebrew: String)] = [
        .history: ("No workouts yet", "אין עדיין אימונים"),
        .body: ("Weight", "משקל גוף"),
        .library: ("All exercises", "כל התרגילים"),
        .settings: ("Settings", "הגדרות"),
        .backup: ("Backup", "גיבוי"),
        .about: ("About", "על האפליקציה"),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEveryScreenOpensInEnglish() throws {
        try checkScreens(in: .english)
    }

    @MainActor
    func testEveryScreenOpensInHebrew() throws {
        try checkScreens(in: .hebrew)
    }

    @MainActor
    private func checkScreens(in language: UITestLanguage) throws {
        let app = launchApp(language: language)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }

        for screen in UITestScreen.allCases {
            guard let titles = Self.titles[screen] else { continue }
            let title = language.isRightToLeft ? titles.hebrew : titles.english
            guard app.openScreen(screen) else {
                attachScreenshot(named: "missing-\(screen)-\(language.code)")
                attachHierarchy(of: app, named: "hierarchy-missing-\(screen)-\(language.code)")
                return XCTFail("\(screen) did not open")
            }
            if screen == .settings {
                XCTAssertFalse(app.element("open.seams").exists, "The seam gallery is not part of the product")
            }
            // In the bar, or as the large headline of the screen.
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch.waitForExistence(timeout: 5), "Title of \(screen) in \(language.code)")
            let bar = app.navigationBars.firstMatch

            // The back button is the first button of the bar; in Hebrew it sits on the right.
            let back = bar.buttons.element(boundBy: 0)
            XCTAssertTrue(back.exists, "Back button on \(screen)")
            if language.isRightToLeft {
                XCTAssertGreaterThan(back.frame.midX, app.frame.midX, "Back is on the right in Hebrew")
            } else {
                XCTAssertLessThan(back.frame.midX, app.frame.midX, "Back is on the left in English")
            }
            back.tap()
            let parent = screen.isBehindSettings ? UITestScreen.settings.screenIdentifier : screen.tab.screenIdentifier
            guard require(app.element(parent), in: app, "\(parent) after Back from \(screen)") else { return }
        }
    }

    /// The About screen shows the version and build number of the app.
    @MainActor
    func testAboutShowsTheVersion() throws {
        let app = launchApp(language: .english)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard app.openScreen(.about) else { return XCTFail("About did not open") }
        let version = app.element("about.version")
        guard require(version, in: app, "version row") else { return }
        let text = [version.label, version.value as? String ?? ""].joined(separator: " ")
        XCTAssertNotNil(
            text.range(of: #"\d+(\.\d+)* \(\d+\)"#, options: .regularExpression),
            "The version row reads like 1.0 (1), got: \(text)"
        )
        XCTAssertTrue(app.element("screen.about").exists && app.staticTexts["No account, no ads, no tracking."].firstMatch.exists, "The privacy statement is shown")
    }

    /// Switching tabs keeps the place inside a tab.
    @MainActor
    func testATabKeepsItsPlace() throws {
        let app = launchApp(language: .english)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard app.openScreen(.history) else { return XCTFail("The past workouts did not open") }
        XCTAssertTrue(app.openTab(.today))
        app.tabButton(.progress).tap()
        XCTAssertTrue(app.element("screen.history").waitForExistence(timeout: 10), "The past workouts are still open in Progress")
    }
}
