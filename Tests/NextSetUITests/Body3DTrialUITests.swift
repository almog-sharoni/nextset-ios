import XCTest

/// "Try the 3D body" in Settings (debug builds), and the workout with its switch on.
final class Body3DTrialUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = true }

    @MainActor
    private func wait(_ seconds: TimeInterval = 1) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }

    /// Settings, then the page.
    @MainActor
    private func openTrial(_ app: XCUIApplication) -> Bool {
        guard app.openScreen(.settings) else { XCTFail("Settings did not open"); return false }
        let row = app.element("open.body3DTrial")
        guard app.scrollUp(to: row, maxSwipes: 12) else { XCTFail("no row in Settings"); return false }
        attachReducedScreenshot(named: "trial-settings-row-\(name.contains("Hebrew") ? "he" : "en")")
        row.tap()
        return require(app.element("body3DTrial.play"), in: app, "the page of the trial")
    }

    @MainActor
    private func page(_ launch: UITestLaunch) {
        let app = launchApp(launch), tag = launch.tag
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout), openTrial(app) else { return }
        let first = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'body3D.' AND identifier != 'body3D.loading'")).firstMatch
        guard require(first, in: app, "3D body", timeout: 60) else { return }
        wait()
        attachReducedScreenshot(named: "trial-\(tag)-man-still", scale: 2)

        let before = first.identifier
        app.element("body3DTrial.next").tap()
        app.element("body3DTrial.next").tap()
        app.element("body3DTrial.woman").tap()
        app.element("body3DTrial.blue").tap()
        app.element("body3DTrial.play").tap()
        wait(7)
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        XCTAssertNotEqual(first.identifier, before, "the next exercise")
        XCTAssertFalse(app.element("body3DTrial.line.pictures").label.contains("–"), app.element("body3DTrial.line.pictures").label)
        attachReducedScreenshot(named: "trial-\(tag)-woman-moving", scale: 2)
        app.element("body3DTrial.play").tap()
        wait(0.5)

        let angle = first.value as? String
        let middle = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -180, dy: 20)), withVelocity: .slow, thenHoldForDuration: 0.3)
        wait()
        XCTAssertNotEqual(first.value as? String, angle, "a finger turns it")
        attachReducedScreenshot(named: "trial-\(tag)-turned", scale: 2)
        middle.doubleTap()
        wait()
        XCTAssertEqual(first.value as? String, angle, "a double tap brings it back")
    }

    @MainActor func testPageInEnglishLight() { page(UITestLaunch(language: .english, appearance: .light)) }
    @MainActor func testPageInHebrewDark() { page(UITestLaunch(language: .hebrew, appearance: .dark)) }

    /// The switch is off at first, is kept over a restart, and the workout then shows the 3D body: a slide sideways turns the
    /// person and no longer goes to the next exercise.
    @MainActor
    private func workout(_ launch: UITestLaunch, woman: Bool) {
        let app = launchApp(launch), tag = launch.tag
        let exercise = app.element("workout.exerciseName")
        guard require(exercise, in: app, "the workout", timeout: Self.launchTimeout) else { return }
        wait(2)
        attachReducedScreenshot(named: "trial-workout-\(tag)-off", scale: 2)
        app.buttons["workout.minimise"].firstMatch.tap()
        guard require(app.tabBars.firstMatch, in: app, "tab bar"), openTrial(app) else { return }
        if woman { app.element("body3DTrial.woman").tap() }
        let toggle = app.switches["body3DTrial.inWorkouts"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0", "off at first")
        XCTAssertEqual(app.flipSwitch("body3DTrial.inWorkouts"), "1")
        attachReducedScreenshot(named: "trial-\(tag)-switch-on", scale: 2)

        var again = launch
        again.data = .examplePlan
        again.keepsData = true
        let relaunched = launchApp(again)
        let name = relaunched.element("workout.exerciseName")
        guard require(name, in: relaunched, "the workout after a restart", timeout: Self.launchTimeout) else { return }
        wait(4)
        attachReducedScreenshot(named: "trial-workout-\(tag)-on", scale: 2)
        let before = name.label
        let side: CGFloat = launch.language.code == "he" ? 0.3 : 0.7
        let person: XCUICoordinate = relaunched.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: side, dy: 0.3))
        let end: XCUICoordinate = person.withOffset(CGVector(dx: -120, dy: 0))
        person.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        wait()
        XCTAssertEqual(name.label, before, "sideways on the person only turns it")
        attachReducedScreenshot(named: "trial-workout-\(tag)-turned", scale: 2)
    }

    @MainActor func testWorkoutInEnglishDark() { workout(UITestLaunch(language: .english, appearance: .dark, data: .openWorkout), woman: true) }
    @MainActor func testWorkoutInHebrewLight() { workout(UITestLaunch(language: .hebrew, appearance: .light, data: .openWorkout), woman: false) }

    /// Without Metal: the page says so, and both show the figure of today.
    @MainActor
    func testWithoutMetal() {
        var launch = UITestLaunch(language: .english)
        launch.extraArguments = ["-body3d", "broken"]
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout), openTrial(app) else { return }
        XCTAssertTrue(app.element("body3DTrial.failed").waitForExistence(timeout: 20))
        attachReducedScreenshot(named: "trial-fallback", scale: 2)
        launch.data = .openWorkout
        let workout = launchApp(launch)
        guard require(workout.element("workout.exerciseName"), in: workout, "the workout", timeout: Self.launchTimeout) else { return }
        wait(2)
        attachReducedScreenshot(named: "trial-workout-fallback", scale: 2)
    }
}
