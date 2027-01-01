import XCTest

/// The first start: one page, the example plan, an own plan or a backup, shown only once.
final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// English, example plan, kilograms (not the unit suggested for en_US): the plan and the library are
    /// there afterwards, and a second launch goes straight to the tabs.
    @MainActor
    func testExamplePlanInEnglish() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "first start", timeout: Self.launchTimeout) else { return }
        XCTAssertFalse(app.tabBars.firstMatch.exists, "No tabs on the first start")
        XCTAssertEqual(app.element("onboarding.welcome").label, "Always know your next set")
        XCTAssertEqual(app.probe()["plans"], "0", "Nothing is created before a choice")
        XCTAssertEqual(app.probe()["exercises"], "0")
        XCTAssertTrue(app.buttons["onboarding.unit.lb"].isSelected, "Pounds are suggested in the United States")
        attachScreenshot(named: "first-start-en-light")
        app.buttons["onboarding.unit.kg"].tap()
        XCTAssertTrue(app.buttons["onboarding.unit.kg"].isSelected)
        XCTAssertFalse(app.buttons["onboarding.unit.lb"].isSelected)

        app.buttons["onboarding.start"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the first start") else { return }
        XCTAssertTrue(app.waitForProbe("plans", "1"), "probe: \(app.probe())")
        let probe = app.probe()
        XCTAssertEqual(probe["activePlans"], "1")
        XCTAssertEqual(probe["planDays"], "4")
        XCTAssertEqual(probe["unit"], "kg")
        XCTAssertEqual(probe["workouts"], "0")
        XCTAssertGreaterThan(Int(probe["exercises"] ?? "") ?? 0, 20, "The exercise library is seeded")

        let relaunched = launchApp(UITestLaunch(language: .english, data: .onboarding, keepsData: true))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tabs after a relaunch", timeout: Self.launchTimeout) else { return }
        XCTAssertFalse(relaunched.element("onboarding.welcome").exists, "The first start is shown only once")
        XCTAssertEqual(relaunched.probe()["planDays"], "4")
        XCTAssertEqual(relaunched.probe()["unit"], "kg")
    }

    /// Hebrew, dark, pounds, an own plan: one empty active plan and the library are there afterwards.
    @MainActor
    func testBuildMyOwnPlanInHebrew() throws {
        let app = launchApp(UITestLaunch(language: .hebrew, appearance: .dark, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "first start", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(app.element("onboarding.welcome").label, "תמיד יודעים מה הסט הבא")
        XCTAssertTrue(app.buttons["onboarding.unit.kg"].isSelected, "Kilograms are suggested in Israel")
        attachScreenshot(named: "first-start-he-dark")
        app.buttons["onboarding.unit.lb"].tap()
        XCTAssertTrue(app.buttons["onboarding.unit.lb"].isSelected)

        app.buttons["onboarding.own"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the first start") else { return }
        XCTAssertTrue(app.waitForProbe("plans", "1"), "probe: \(app.probe())")
        let probe = app.probe()
        XCTAssertEqual(probe["activePlans"], "1")
        XCTAssertEqual(probe["planDays"], "0", "Build my own starts with an empty plan")
        XCTAssertEqual(probe["unit"], "lb")
        XCTAssertGreaterThan(Int(probe["exercises"] ?? "") ?? 0, 20)
    }

    /// The largest text size: every way in can be reached.
    @MainActor
    func testLargestTextSize() throws {
        let app = launchApp(UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "first start", timeout: Self.launchTimeout) else { return }
        attachReducedScreenshot(named: "first-start-en-ax")
        XCTAssertTrue(app.scrollUp(to: app.buttons["onboarding.backup"], maxSwipes: 12))
        XCTAssertTrue(app.buttons["onboarding.start"].exists)
        attachReducedScreenshot(named: "first-start-en-ax-end")
        app.terminate()

        let hebrew = launchApp(UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .onboarding))
        guard require(hebrew.element("onboarding.welcome"), in: hebrew, "first start", timeout: Self.launchTimeout) else { return }
        attachReducedScreenshot(named: "first-start-he-ax")
        XCTAssertTrue(hebrew.scrollUp(to: hebrew.buttons["onboarding.own"], maxSwipes: 12))
        XCTAssertTrue(hebrew.buttons["onboarding.start"].exists)
        attachReducedScreenshot(named: "first-start-he-ax-end")
    }

    /// "I have a backup": nothing is saved before the summary is confirmed; then the app opens.
    @MainActor
    func testRestoreFromTheFirstStart() throws {
        let app = launchApp(UITestLaunch(
            language: .english, data: .onboarding, extraArguments: ["-uiTestingBackupFile", "sample"]
        ))
        guard require(app.element("onboarding.welcome"), in: app, "first start", timeout: Self.launchTimeout) else { return }
        app.buttons["onboarding.backup"].tap()
        guard require(app.buttons["restore.confirm"], in: app, "what would be restored") else { return }
        XCTAssertEqual(app.probe()["workouts"], "0", "Nothing is saved yet")
        app.buttons["restore.confirm"].tap()
        guard require(app.element("restore.result"), in: app, "result") else { return }
        app.buttons["restore.done"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the restore") else { return }
        XCTAssertTrue(app.waitForProbe("workouts", "1"), "probe: \(app.probe())")
    }
}
