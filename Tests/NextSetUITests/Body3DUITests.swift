import XCTest

/// The 3D bodies (`-uiTestingDesign body3d`, `-body3d` in the workout): pictures to compare with the web page, and how the
/// fingers live together. Nothing in the normal app shows them.
final class Body3DUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = true }

    @MainActor
    private func open(_ settings: String, exercise: String? = "barbell-back-squat", dark: Bool = false) -> XCUIApplication? {
        var launch = UITestLaunch(language: .english, appearance: dark ? .dark : .light)
        launch.extraArguments += ["-uiTestingDesign", "body3d", "-body3d", (exercise.map { "exercise=\($0)," } ?? "") + settings]
        let app = launchApp(launch)
        guard require(app.element("design.page"), in: app, "gallery page body3d", timeout: Self.launchTimeout) else { return nil }
        if let exercise, !settings.contains("broken") {
            guard require(app.element("body3D.\(exercise)"), in: app, "3D body", timeout: 60) else { return nil }
        }
        return app
    }

    @MainActor
    private func wait(_ seconds: TimeInterval = 1) { RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds)) }

    @MainActor
    func testTrace() {
        for round in 1...4 {
            guard let app = open("person=man,moment=0.5,angle=0", exercise: "db-biceps-curl") else { continue }
            let body = app.element("body3D.db-biceps-curl"), middle = body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -180, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
            wait(1.5)
            print("TRACE gallery \(round) \(angle(body)): \(app.element("body3D.trace").label)")
        }
        for round in 1...4 {
            var launch = UITestLaunch(language: .english, appearance: .light, data: .openWorkout)
            launch.extraArguments += ["-body3d", "person=man"]
            let app = launchApp(launch), name = app.element("workout.exerciseName")
            guard require(name, in: app, "the workout", timeout: Self.launchTimeout) else { continue }
            wait(3)
            let person = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.3))
            person.press(forDuration: 0.05, thenDragTo: person.withOffset(CGVector(dx: -150, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.2)
            wait(1.5)
            print("TRACE workout \(round): \(app.element("body3D.trace").label)")
            person.press(forDuration: 0.05, thenDragTo: person.withOffset(CGVector(dx: 0, dy: 160)), withVelocity: .default, thenHoldForDuration: 0)
            wait(1.5)
            print("TRACE down \(round) still there \(name.exists): \(app.element("body3D.trace").exists ? app.element("body3D.trace").label : "gone")")
        }
    }

    /// Five exercises with both bodies, off screen, light and dark.
    @MainActor
    func off_testSheets() {
        for dark in [false, true] {
            guard let app = open("sheet,colour=red", exercise: nil, dark: dark) else { continue }
            let sheet = app.element("body3D.sheet")
            expectation(for: NSPredicate(format: "label != 'drawing'"), evaluatedWith: sheet)
            waitForExpectations(timeout: 120)
            XCTAssertEqual(sheet.label, "done")
            attachReducedScreenshot(named: "body3d-sheet-\(dark ? "dark" : "light")", scale: 3)
        }
    }

    /// The live view, large, and with the line of times.
    @MainActor
    func off_testLiveView() {
        for (i, settings) in ["person=man,moment=0.92", "person=woman,moment=0.92,colour=blue", "person=woman,moving,stats,colour=blue"].enumerated() {
            guard let app = open(settings, dark: i == 1) else { continue }
            wait(i == 2 ? 6 : 1.5)
            attachReducedScreenshot(named: "body3d-live-\(i)", scale: 2)
            if i == 2 {
                let body = app.element("body3D.barbell-back-squat")
                XCTAssertTrue((body.value as? String)?.contains("moving") == true, "\(String(describing: body.value))")
            }
        }
    }

    /// A finger turns it, a double tap brings it back, up and down does nothing.
    @MainActor
    func off_testTurning() {
        guard let app = open("person=man,moment=0.5,angle=0", exercise: "db-biceps-curl") else { return }
        let body = app.element("body3D.db-biceps-curl")
        XCTAssertTrue(angle(body).hasPrefix("Seen from the front,"), angle(body))
        let middle = body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        for round in 1...3 {
            middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -180, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
            wait()
            XCTAssertTrue(angle(body).hasPrefix("Seen from the left,"), "round \(round): \(angle(body))")
            if round == 1 { attachReducedScreenshot(named: "body3d-turned", scale: 1.5) }
            let turned = angle(body)
            middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 200)), withVelocity: .default, thenHoldForDuration: 0)
            wait(0.5)
            XCTAssertEqual(angle(body), turned, "round \(round): up and down is not ours")
            guard round < 3 else { break }
            middle.doubleTap()
            wait(0.5)
            XCTAssertTrue(angle(body).hasPrefix("Seen from the front,"), "round \(round): \(angle(body))")
        }
        body.pinch(withScale: 1.8, velocity: 1.5)
        wait(0.5)
        attachReducedScreenshot(named: "body3d-zoomed", scale: 1.5)
        middle.doubleTap()
        wait(0.5)
        XCTAssertTrue(angle(body).hasPrefix("Seen from the front,"), angle(body))
        attachReducedScreenshot(named: "body3d-back", scale: 1.5)
    }

    @MainActor
    private func angle(_ body: XCUIElement) -> String { body.value as? String ?? "" }

    /// Without Metal the figure of today is there.
    @MainActor
    func off_testFallback() {
        guard let app = open("broken") else { return }
        XCTAssertTrue(app.element("exerciseFigure.barbell-back-squat").waitForExistence(timeout: 20))
        attachReducedScreenshot(named: "body3d-fallback")
    }

    /// In the workout: sideways on the person turns it and changes nothing else, down puts the workout aside.
    @MainActor
    func off_testWorkout() {
        for dark in [false, true] {
            var launch = UITestLaunch(language: .english, appearance: dark ? .dark : .light, data: .openWorkout)
            launch.extraArguments += ["-body3d", dark ? "person=woman,stats" : "person=man"]
            let app = launchApp(launch)
            let name = app.element("workout.exerciseName")
            guard require(name, in: app, "the workout", timeout: Self.launchTimeout) else { return }
            wait(3)
            attachReducedScreenshot(named: "body3d-workout-\(dark ? "dark" : "light")", scale: 2)
            guard !dark else { continue }
            let before = name.label, window = app.windows.firstMatch
            let person = window.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.3))
            person.press(forDuration: 0.05, thenDragTo: person.withOffset(CGVector(dx: -150, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.2)
            wait()
            XCTAssertEqual(name.label, before, "sideways on the person only turns it")
            attachReducedScreenshot(named: "body3d-workout-turned", scale: 2)
            person.press(forDuration: 0.05, thenDragTo: person.withOffset(CGVector(dx: 0, dy: 160)), withVelocity: .default, thenHoldForDuration: 0)
            XCTAssertTrue(name.waitForNonExistence(timeout: 10), "a swipe down on the person puts the workout aside")
            attachReducedScreenshot(named: "body3d-workout-aside")
        }
    }
}
