import XCTest

/// Reminders: off until turned on, the refused state, the Hebrew page, and a tap on a real notification.
final class RemindersUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private static let launchSeconds: TimeInterval = 60

    @MainActor
    private func openReminders(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchSeconds) else { return nil }
        guard openSettings(in: app) else { return nil }
        let row = app.element("open.reminders")
        // At the large text sizes the row is far down, and a list only builds what is near.
        guard app.scrollUp(to: row, maxSwipes: 20) else {
            XCTFail("The Reminders row cannot be reached")
            return nil
        }
        attachScreenshot(named: "reminders-settings-\(launch.tag)")
        row.tap()
        guard require(app.element("reminders.training"), in: app, "Reminders page") else { return nil }
        return app
    }

    @MainActor
    private func openSettings(in app: XCUIApplication) -> Bool {
        let gear = app.element("open.settings")
        guard require(gear, in: app, "gear") else { return false }
        gear.tap()
        return require(app.element("settings.firstWeekday"), in: app, "settings")
    }

    @MainActor
    func testOffUntilTurnedOnThenTimesAndDays() throws {
        guard let app = openReminders(UITestLaunch(language: .english, now: "2026-03-15T09:00:00Z")) else { return }
        XCTAssertEqual(app.switches["reminders.training"].firstMatch.value as? String, "0")
        XCTAssertEqual(app.switches["reminders.weighIn"].firstMatch.value as? String, "0")
        XCTAssertFalse(app.element("reminders.training.time").exists)
        attachScreenshot(named: "reminders-off-en")

        XCTAssertEqual(app.flipSwitch("reminders.training"), "1")
        XCTAssertTrue(app.element("reminders.training.next").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("reminders.training.next").label.contains("Upper A"), app.element("reminders.training.next").label)
        XCTAssertEqual(app.flipSwitch("reminders.weighIn"), "1")
        let tuesday = app.buttons["reminders.day.3"].firstMatch
        XCTAssertTrue(app.scrollUp(to: tuesday), "The days are there")
        XCTAssertTrue(tuesday.isSelected)
        XCTAssertFalse(app.buttons["reminders.day.2"].isSelected)
        app.buttons["reminders.day.2"].tap()
        XCTAssertTrue(app.buttons["reminders.day.2"].isSelected)
        XCTAssertFalse(app.element("reminders.notificationsOff").exists)
        attachScreenshot(named: "reminders-on-en")

        // Back in the settings the row says so.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let row = app.element("open.reminders")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue("\(row.label) \(row.value as? String ?? "")".contains("On"), row.label)
    }

    @MainActor
    func testRefusedKeepsTheSwitchOnAndShowsTheWay() throws {
        let launch = UITestLaunch(
            language: .hebrew, appearance: .dark, now: "2026-03-15T09:00:00Z",
            extraArguments: ["-uiTestingReminders", "denied"]
        )
        guard let app = openReminders(launch) else { return }
        XCTAssertEqual(app.flipSwitch("reminders.training"), "1")
        XCTAssertTrue(app.element("reminders.notificationsOff").waitForExistence(timeout: 5))
        XCTAssertEqual(app.flipSwitch("reminders.weighIn"), "1")
        XCTAssertEqual(app.switches["reminders.training"].firstMatch.value as? String, "1")
        XCTAssertTrue(app.buttons["reminders.openSettings"].firstMatch.exists)
        XCTAssertFalse(app.element("reminders.training.next").exists, "No date is promised while refused")
        attachScreenshot(named: "reminders-refused-he-dark")
        app.swipeUp()
        attachScreenshot(named: "reminders-refused-he-dark-end")

        // The row in the settings does not promise a reminder either.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let row = app.element("open.reminders")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue("\(row.label) \(row.value as? String ?? "")".contains("ההתראות כבויות"), row.label)
        attachScreenshot(named: "reminders-refused-settings-he-dark")
    }

    @MainActor
    func testHebrewAtTheLargestText() throws {
        let launch = UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, now: "2026-03-15T09:00:00Z")
        guard let app = openReminders(launch) else { return }
        XCTAssertEqual(app.flipSwitch("reminders.training"), "1")
        attachScreenshot(named: "reminders-he-ax-top")
        let weighIn = app.switches["reminders.weighIn"].firstMatch
        XCTAssertTrue(app.scrollUp(to: weighIn))
        XCTAssertEqual(app.flipSwitch("reminders.weighIn"), "1")
        let saturday = app.buttons["reminders.day.7"].firstMatch
        XCTAssertTrue(app.scrollUp(to: saturday), "All seven days can be reached")
        attachScreenshot(named: "reminders-he-ax-days")
    }

    @MainActor
    func testHebrewPageAndDarkEnglishPage() throws {
        for launch in [
            UITestLaunch(language: .hebrew, now: "2026-03-15T09:00:00Z"),
            UITestLaunch(language: .english, appearance: .dark, now: "2026-03-15T09:00:00Z"),
        ] {
            guard let app = openReminders(launch) else { return }
            XCTAssertEqual(app.flipSwitch("reminders.training"), "1")
            XCTAssertEqual(app.flipSwitch("reminders.weighIn"), "1")
            XCTAssertTrue(app.element("reminders.training.next").waitForExistence(timeout: 5))
            attachScreenshot(named: "reminders-on-\(launch.tag)")
            app.terminate()
        }
    }

    /// A tap while the workout screen is in front: it is minimised first, then the weigh-in opens.
    @MainActor
    func testTapWhileTheWorkoutIsInFront() throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let app = launchApp(UITestLaunch(
            language: .english, data: .openWorkout, extraArguments: ["-uiTestingReminders", "later"]
        ))
        let minimise = app.buttons["workout.minimise"].firstMatch
        guard require(minimise, in: app, "workout screen", timeout: Self.launchSeconds) else { return }
        minimise.tap()
        guard openSettings(in: app) else { return }
        let row = app.element("open.reminders")
        XCTAssertTrue(app.scrollUp(to: row))
        row.tap()
        XCTAssertEqual(app.flipSwitch("reminders.weighIn"), "1")
        let alert = springboard.alerts.firstMatch
        if alert.waitForExistence(timeout: 5) {
            alert.buttons["Allow"].firstMatch.tap()
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let resume = app.buttons["today.resume"].firstMatch
        guard require(resume, in: app, "Today with the open workout") else { return }
        resume.tap()
        guard require(minimise, in: app, "workout screen again") else { return }
        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Weigh-in"))
            .firstMatch
        guard require(banner, in: springboard, "the reminder", timeout: 90) else { return }
        Thread.sleep(forTimeInterval: 1)
        banner.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(app.element("logWeight.save").waitForExistence(timeout: 15), "The weigh-in sheet is open")
        XCTAssertFalse(minimise.exists, "The workout screen is out of the way")
        attachScreenshot(named: "reminders-tapped-over-workout")
    }

    /// The real notification centre: the system asks at the switch, the reminder arrives outside the app, and a
    /// tap opens the weigh-in.
    @MainActor
    func testTapOnTheWeighInReminderOpensTheWeighIn() throws {
        try tapReminder(
            switchID: "reminders.weighIn", words: "Weigh-in", screenshot: "reminders-notification-weighin"
        ) { app in
            XCTAssertTrue(app.element("logWeight.save").waitForExistence(timeout: 15), "The weigh-in sheet is open")
            self.attachScreenshot(named: "reminders-tapped-weighin")
        }
    }

    @MainActor
    func testTapOnTheTrainingReminderOpensToday() throws {
        try tapReminder(
            switchID: "reminders.training", words: "today", screenshot: "reminders-notification-training"
        ) { app in
            // The clock is the real one: today may be a rest day, so only the screen itself is asked for.
            XCTAssertTrue(app.element("screen.today").waitForExistence(timeout: 15), "Today is shown")
            self.attachScreenshot(named: "reminders-tapped-training")
        }
    }

    @MainActor
    private func tapReminder(
        switchID: String, words: String, screenshot: String, then check: (XCUIApplication) -> Void
    ) throws {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let launch = UITestLaunch(language: .english, extraArguments: ["-uiTestingReminders", "soon"])
        guard let app = openReminders(launch) else { return }
        XCTAssertEqual(app.flipSwitch(switchID), "1")
        let alert = springboard.alerts.firstMatch
        // Short: when notifications are already allowed the app has to be left before the reminder is due.
        if alert.waitForExistence(timeout: 5) {
            attachScreenshot(named: "reminders-permission-prompt")
            alert.buttons["Allow"].firstMatch.tap()
        }
        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", words))
            .firstMatch
        if !banner.waitForExistence(timeout: 60) {
            attachHierarchy(of: springboard, named: "\(screenshot)-tree")
            attachScreenshot(named: screenshot)
            return XCTFail("The reminder did not arrive")
        }
        // The banner slides in.
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot(named: screenshot)
        banner.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        check(app)
    }
}
