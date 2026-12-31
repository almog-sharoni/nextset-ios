import XCTest

/// The language chosen inside the app: everything changes at once, an open workout and its rest stay, and the
/// choice is still there after the app is closed.
final class LanguageUITests: XCTestCase {
    private static let now = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEnglishToHebrewAndBack() throws {
        let app = launchApp(UITestLaunch(
            language: .english, data: .history, now: Self.now, extraArguments: ["-uiTestingOpenWorkout"]
        ))
        // The open workout is in front: log a set, so that a rest runs.
        guard require(app.element("screen.workout"), in: app, "open workout", timeout: Self.launchTimeout) else { return }
        app.buttons["workout.main"].firstMatch.tap()
        guard require(app.element("workout.rest"), in: app, "rest") else { return }
        app.buttons["workout.minimise"].firstMatch.tap()

        guard openSettings(in: app) else { return }
        attachReducedScreenshot(named: "language-1-settings-en")
        assertDirection(of: app, isRightToLeft: false)

        // English to Hebrew: at once, on the same screen.
        choose("עברית", in: app)
        guard require(app.navigationBars["הגדרות"], in: app, "Settings in Hebrew") else { return }
        XCTAssertTrue(app.staticTexts["משקלים ב"].exists)
        assertDirection(of: app, isRightToLeft: true)
        XCTAssertEqual(app.probe()["openWorkouts"], "1", "The workout is still open")
        attachReducedScreenshot(named: "language-2-settings-he")
        attachHierarchy(of: app, named: "language-2-settings-he-tree")
        checkScreens(of: app, tag: "he", today: "היום", plan: "תוכנית", isRightToLeft: true)

        // Close and open again, without a language argument: the choice is still there.
        let relaunched = relaunch(app)
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tab bar after a relaunch", timeout: Self.launchTimeout)
        else { return }
        relaunched.minimiseWorkoutIfShown()
        guard openSettings(in: relaunched) else { return }
        XCTAssertTrue(relaunched.navigationBars["הגדרות"].exists, "Still Hebrew")
        assertDirection(of: relaunched, isRightToLeft: true)
        attachReducedScreenshot(named: "language-6-settings-he-relaunched")

        // And back, in a process that started in Hebrew.
        choose("English", in: relaunched)
        guard require(relaunched.navigationBars["Settings"], in: relaunched, "Settings in English") else { return }
        XCTAssertTrue(relaunched.staticTexts["Weights in"].exists)
        assertDirection(of: relaunched, isRightToLeft: false)
        attachReducedScreenshot(named: "language-7-settings-en-again")
        checkScreens(of: relaunched, tag: "en-again", today: "Today", plan: "Plan", isRightToLeft: false)

        // Automatic: as the iPhone (English here), also after a restart.
        guard openSettings(in: relaunched) else { return }
        choose("Automatic (as the iPhone)", in: relaunched)
        XCTAssertTrue(relaunched.navigationBars["Settings"].waitForExistence(timeout: 10))
        let last = relaunch(relaunched)
        guard require(last.tabBars.firstMatch, in: last, "tab bar", timeout: Self.launchTimeout) else { return }
        last.minimiseWorkoutIfShown()
        XCTAssertEqual(last.tabButton(.today).label, "Today")
    }

    /// Today, Plan and the open workout in the language just chosen.
    @MainActor
    private func checkScreens(
        of app: XCUIApplication, tag: String, today: String, plan: String, isRightToLeft: Bool
    ) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        guard require(app.element("screen.today"), in: app, "Today \(tag)") else { return }
        XCTAssertEqual(app.tabButton(.today).label, today)
        XCTAssertEqual(app.tabButton(.plan).label, plan)
        XCTAssertEqual(app.tabButton(.today).frame.midX > app.tabButton(.plan).frame.midX, isRightToLeft, "Tab order")
        attachReducedScreenshot(named: "language-3-today-\(tag)")

        XCTAssertTrue(app.openTab(.plan))
        attachReducedScreenshot(named: "language-4-plan-\(tag)")

        let miniBar = app.buttons["workout.miniBar"].firstMatch
        guard require(miniBar, in: app, "mini bar \(tag)") else { return }
        miniBar.tap()
        guard require(app.element("screen.workout"), in: app, "open workout \(tag)") else { return }
        XCTAssertTrue(app.element("workout.rest").waitForExistence(timeout: 5), "The rest is still running")
        attachReducedScreenshot(named: "language-5-workout-\(tag)")
        app.buttons["workout.minimise"].firstMatch.tap()
        XCTAssertTrue(app.openTab(.today))
    }

    @MainActor
    private func openSettings(in app: XCUIApplication) -> Bool {
        XCTAssertTrue(app.openScreen(.settings), "Settings opens")
        return require(app.element("screen.settings"), in: app, "settings screen")
    }

    @MainActor
    private func choose(_ name: String, in app: XCUIApplication) {
        let row = app.element("settings.language")
        XCTAssertTrue(app.scrollUp(to: row), "The language row can be reached")
        row.tap()
        let item = app.buttons[name].firstMatch
        guard require(item, in: app, "\(name) in the language menu") else { return }
        item.tap()
    }

    /// The back button stands on the side the language starts on.
    @MainActor
    private func assertDirection(of app: XCUIApplication, isRightToLeft: Bool) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        XCTAssertEqual(back.frame.midX > app.frame.midX, isRightToLeft, "Back button at \(back.frame)")
    }

    /// The same data, no language argument.
    @MainActor
    private func relaunch(_ app: XCUIApplication) -> XCUIApplication {
        app.terminate()
        app.launchArguments = ["-uiTesting", "-uiTestingKeepData", "-uiTestingNow", Self.now]
        app.launch()
        return app
    }
}

private extension XCUIApplication {
    /// An open workout comes to the front at a launch.
    @MainActor
    func minimiseWorkoutIfShown() {
        let minimise = buttons["workout.minimise"].firstMatch
        if minimise.waitForExistence(timeout: 5) { minimise.tap() }
    }
}
