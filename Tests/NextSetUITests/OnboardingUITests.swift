import XCTest

/// The first-launch flow, with both plan choices, and that it is shown only once.
final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// English, example plan, kilograms (not the unit suggested for en_US): the plan and the library are
    /// there afterwards, and a second launch goes straight to the tabs.
    @MainActor
    func testExamplePlanInEnglish() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "onboarding welcome", timeout: Self.launchTimeout) else { return }
        XCTAssertFalse(app.tabBars.firstMatch.exists, "No tabs during the onboarding")
        XCTAssertEqual(app.element("onboarding.welcome").label, "Welcome to NextSet")
        XCTAssertEqual(app.element("onboarding.progress").label, "Step 1 of 3")
        XCTAssertFalse(app.element("onboarding.back").exists, "The first step has no Back button")
        XCTAssertEqual(app.probe()["plans"], "0", "Nothing is created before the last step")
        XCTAssertEqual(app.probe()["exercises"], "0")

        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.plan"), in: app, "onboarding plan step") else { return }
        XCTAssertEqual(app.element("onboarding.progress").label, "Step 2 of 3")
        XCTAssertTrue(app.buttons["onboarding.plan.example"].isSelected, "The example plan is the default")
        XCTAssertFalse(app.buttons["onboarding.plan.own"].isSelected)

        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.units"), in: app, "onboarding units step") else { return }
        XCTAssertEqual(app.element("onboarding.progress").label, "Step 3 of 3")
        XCTAssertTrue(app.buttons["onboarding.unit.lb"].isSelected, "Pounds are suggested in the United States")
        app.buttons["onboarding.unit.kg"].tap()
        XCTAssertTrue(app.buttons["onboarding.unit.kg"].isSelected)
        XCTAssertFalse(app.buttons["onboarding.unit.lb"].isSelected)

        app.buttons["onboarding.done"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the onboarding") else { return }
        XCTAssertFalse(app.element("onboarding.units").exists)
        XCTAssertTrue(app.waitForProbe("plans", "1"), "probe: \(app.probe())")
        let probe = app.probe()
        XCTAssertEqual(probe["activePlans"], "1")
        XCTAssertEqual(probe["planDays"], "4")
        XCTAssertEqual(probe["unit"], "kg")
        XCTAssertEqual(probe["workouts"], "0")
        XCTAssertGreaterThan(Int(probe["exercises"] ?? "") ?? 0, 20, "The exercise library is seeded")

        // Shown once: the next launch with the same data starts on the tabs.
        let relaunched = launchApp(UITestLaunch(language: .english, data: .onboarding, keepsData: true))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tabs after a relaunch", timeout: Self.launchTimeout) else { return }
        XCTAssertFalse(relaunched.element("onboarding.welcome").exists, "The onboarding is shown only once")
        XCTAssertEqual(relaunched.probe()["plans"], "1")
        XCTAssertEqual(relaunched.probe()["planDays"], "4")
        XCTAssertEqual(relaunched.probe()["unit"], "kg")
    }

    /// Hebrew, back and forth, build my own plan, pounds (not the unit suggested for he_IL): one empty
    /// active plan and the library are there afterwards.
    @MainActor
    func testBuildMyOwnPlanInHebrew() throws {
        let app = launchApp(UITestLaunch(language: .hebrew, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "onboarding welcome", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(app.element("onboarding.welcome").label, "ברוכים הבאים אל הסט הבא")
        XCTAssertEqual(app.element("onboarding.progress").label, "שלב 1 מתוך 3")

        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.plan"), in: app, "onboarding plan step") else { return }

        // Right-to-left: Back is at the leading edge, which is the right one.
        let back = app.buttons["onboarding.back"]
        XCTAssertTrue(back.exists)
        XCTAssertGreaterThan(back.frame.midX, app.frame.midX, "Back is on the right in Hebrew")
        XCTAssertLessThan(app.element("onboarding.progress").frame.midX, app.frame.midX, "The step count is on the left in Hebrew")
        XCTAssertGreaterThanOrEqual(back.frame.width, 44)
        XCTAssertGreaterThanOrEqual(back.frame.height, 44)

        back.tap()
        guard require(app.element("onboarding.welcome"), in: app, "welcome after Back") else { return }
        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.plan"), in: app, "plan step again") else { return }

        app.buttons["onboarding.plan.own"].tap()
        XCTAssertTrue(app.buttons["onboarding.plan.own"].isSelected)
        XCTAssertFalse(app.buttons["onboarding.plan.example"].isSelected)

        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.units"), in: app, "onboarding units step") else { return }
        XCTAssertTrue(app.buttons["onboarding.unit.kg"].isSelected, "Kilograms are suggested in Israel")
        app.buttons["onboarding.unit.lb"].tap()
        XCTAssertTrue(app.buttons["onboarding.unit.lb"].isSelected)

        // Going back keeps the choices.
        app.buttons["onboarding.back"].tap()
        guard require(app.element("onboarding.plan"), in: app, "plan step after Back") else { return }
        XCTAssertTrue(app.buttons["onboarding.plan.own"].isSelected, "The choice survives going back")
        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.units"), in: app, "units step again") else { return }
        XCTAssertTrue(app.buttons["onboarding.unit.lb"].isSelected, "The unit survives going back")

        app.buttons["onboarding.done"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the onboarding") else { return }
        XCTAssertTrue(app.waitForProbe("plans", "1"), "probe: \(app.probe())")
        let probe = app.probe()
        XCTAssertEqual(probe["activePlans"], "1")
        XCTAssertEqual(probe["planDays"], "0", "Build my own starts with an empty plan")
        XCTAssertEqual(probe["unit"], "lb")
        XCTAssertGreaterThan(Int(probe["exercises"] ?? "") ?? 0, 20, "The exercise library is seeded either way")
        XCTAssertEqual(app.tabButton(.today).label, UITestLanguage.hebrew.title(of: .today))
    }
}
