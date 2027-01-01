import XCTest

/// The dial and the colour block on the debug-only gallery (`-uiTestingDesign print`): what a finger does to them, and
/// pictures in every colour. Everything on these screens is invented sample data; 10 is the planned number.
final class PrintBlockUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = true }

    // MARK: Helpers

    @MainActor
    private func open(_ page: String = "print", _ launch: UITestLaunch = UITestLaunch(), _ arguments: [String] = []) -> XCUIApplication? {
        var launch = launch
        launch.extraArguments += ["-uiTestingDesign", page] + arguments
        let app = launchApp(launch)
        guard require(app.element("design.page"), in: app, "gallery page \(page)", timeout: Self.launchTimeout) else { return nil }
        return app
    }

    /// What the page knows: "phase", "value" (the middle of the dial), "sets" and "calls".
    @MainActor
    private func state(_ app: XCUIApplication, _ key: String) -> String {
        for pair in app.element("design.print").label.split(separator: " ") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if parts.count == 2, parts[0] == key { return String(parts[1]) }
        }
        return ""
    }

    @MainActor
    private func wait(_ app: XCUIApplication, _ key: String, _ value: String, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while state(app, key) != value {
            if Date() > deadline { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    @MainActor private func dial(_ app: XCUIApplication) -> XCUIElement { app.element("workout.main") }
    @MainActor private func number(_ app: XCUIApplication) -> XCUIElement { app.element("workout.number") }

    /// A point of the dial, `x` from its left edge or, when negative, from its right one, `y` from its middle.
    @MainActor
    private func point(_ element: XCUIElement, x: CGFloat, y: CGFloat = 0) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: CGVector(dx: x < 0 ? 1 : 0, dy: 0.5)).withOffset(CGVector(dx: x, dy: y))
    }

    /// Slides by `dx` points and holds still before lifting, so that nothing runs on.
    @MainActor
    private func slide(_ element: XCUIElement, by dx: CGFloat, dy: CGFloat = 0, velocity: XCUIGestureVelocity = 300, hold: TimeInterval = 0.3) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.02, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)), withVelocity: velocity, thenHoldForDuration: hold)
    }

    @MainActor
    private func startNow(_ app: XCUIApplication) {
        let start = app.element("print.start")
        guard require(start, in: app, "Start now") else { return }
        start.tap()
        XCTAssertTrue(wait(app, "phase", "lift"))
    }

    // MARK: Tap

    @MainActor
    func testOneTapSavesAsPlannedAndANeighbourSavesItself() {
        guard let app = open() else { return }
        XCTAssertEqual(dial(app).value as? String, "10 reps")
        XCTAssertEqual(dial(app).frame.maxY, app.frame.maxY, accuracy: 1, "the block ends with the screen")
        dial(app).tap()
        XCTAssertTrue(wait(app, "sets", "10"), state(app, "sets"))
        XCTAssertEqual(state(app, "phase"), "rest", "the rest runs at once")
        XCTAssertTrue(app.element("workout.rest").waitForExistence(timeout: 3))
        XCTAssertEqual(number(app).value as? String, "10 reps")

        // The numbers stand 112 pt below the edge of the block, the dial is the whole block.
        startNow(app)
        let fromMiddle = 112 - dial(app).frame.height / 2
        point(dial(app), x: 46, y: fromMiddle).tap()
        XCTAssertTrue(wait(app, "sets", "10,9"), state(app, "sets"))
        startNow(app)
        XCTAssertEqual(dial(app).value as? String, "10 reps", "every set starts with the plan")
        point(dial(app), x: -46, y: fromMiddle).tap()
        XCTAssertTrue(wait(app, "sets", "10,9,11"), state(app, "sets"))
        startNow(app)
        // Low down at the side, where a thumb lands: as planned.
        point(dial(app), x: 50, y: dial(app).frame.height / 2 - 60).tap()
        XCTAssertTrue(wait(app, "sets", "10,9,11,10"), state(app, "sets"))
    }

    @MainActor
    func testATapThatSlipsStillCounts() {
        guard let app = open() else { return }
        let slips: [(dx: CGFloat, dy: CGFloat, speed: XCUIGestureVelocity)] = [(5, 34, 400), (12, -3, 400), (15, 2, 60)]
        for (index, slip) in slips.enumerated() {
            slide(dial(app), by: slip.dx, dy: slip.dy, velocity: slip.speed, hold: 0)
            let all = Array(repeating: "10", count: index + 1).joined(separator: ",")
            XCTAssertTrue(wait(app, "sets", all), "\(slip): \(state(app, "sets"))")
            startNow(app)
        }
        // Further to the side is a slide, however slow: it saves nothing.
        slide(dial(app), by: 26, velocity: 60, hold: 0)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
        XCTAssertEqual(state(app, "sets"), "10,10,10")
        // Far up or down it was not meant.
        slide(dial(app), by: 0, dy: -90)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
        XCTAssertEqual(state(app, "sets"), "10,10,10")
        XCTAssertEqual(state(app, "value"), "10")
    }

    // MARK: Slide

    @MainActor
    func testASlideBringsAnotherNumberAndSavesNothing() {
        guard let app = open() else { return }
        slide(dial(app), by: -127)
        XCTAssertTrue(wait(app, "value", "12"), state(app, "value"))
        XCTAssertEqual(dial(app).value as? String, "12 reps")
        XCTAssertEqual(state(app, "sets"), "")
        attachReducedScreenshot(named: "print-slid-12")
        slide(dial(app), by: 187)
        XCTAssertTrue(wait(app, "value", "9"), state(app, "value"))
        XCTAssertEqual(state(app, "sets"), "", "a slide never saves")
        dial(app).tap()
        XCTAssertTrue(wait(app, "sets", "9"), state(app, "sets"))
        startNow(app)
        XCTAssertEqual(state(app, "value"), "10", "a number brought by hand is for one set")
    }

    @MainActor
    func testAFlickRunsOnAndLandsOnANumber() {
        guard let app = open() else { return }
        slide(dial(app), by: -120, velocity: 1_500, hold: 0)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.5))
        let landed = Int(state(app, "value")) ?? 0
        XCTAssertGreaterThan(landed, 12, "further than the finger went")
        XCTAssertLessThan(landed, 30)
        XCTAssertEqual(state(app, "sets"), "")
        attachReducedScreenshot(named: "print-flicked")
        dial(app).tap()
        XCTAssertTrue(wait(app, "sets", "\(landed)"), state(app, "sets"))
    }

    @MainActor
    func testTheEndsOfTheRange() {
        guard let app = open("print", UITestLaunch(), ["-uiTestingPlanned", "1"]) else { return }
        slide(dial(app), by: 190)
        XCTAssertTrue(wait(app, "value", "0"), state(app, "value"))
        attachReducedScreenshot(named: "print-zero")
        guard let high = open("print", UITestLaunch(), ["-uiTestingPlanned", "99"]) else { return }
        attachReducedScreenshot(named: "print-99")
        slide(dial(high), by: -190)
        XCTAssertTrue(wait(high, "value", "100"), state(high, "value"))
        attachReducedScreenshot(named: "print-100")
        dial(high).tap()
        XCTAssertTrue(wait(high, "sets", "100"), state(high, "sets"))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.8))
        attachReducedScreenshot(named: "print-100-rest")
    }

    // MARK: Rest

    @MainActor
    func testThePrintedNumberIsCorrectedInTheRest() {
        guard let app = open() else { return }
        dial(app).tap()
        XCTAssertTrue(wait(app, "sets", "10"))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.5))
        point(number(app), x: 46).tap()
        XCTAssertTrue(wait(app, "sets", "9"), state(app, "sets"))
        slide(number(app), by: -127)
        XCTAssertTrue(wait(app, "sets", "11"), state(app, "sets"))
        XCTAssertEqual(number(app).value as? String, "11 reps")
        XCTAssertEqual(state(app, "phase"), "rest", "the rest goes on")
        XCTAssertEqual(state(app, "calls"), "–")
        number(app).tap()
        XCTAssertTrue(wait(app, "calls", "number"), "the number itself opens the set")
        app.element("workout.rest").tap()
        XCTAssertTrue(wait(app, "calls", "clock"))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
        attachReducedScreenshot(named: "print-corrected-small-clock")
    }

    @MainActor
    func testUndoAndTheSamePlaceTappedAgain() {
        guard let app = open() else { return }
        // Four quick taps on the same place are one set, and the clock that is there now stays asleep.
        let frame = dial(app).frame
        let place = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY))
        for _ in 0..<4 { place.tap() }
        XCTAssertTrue(wait(app, "sets", "10"), state(app, "sets"))
        app.element("print.undo").tap()
        XCTAssertTrue(wait(app, "phase", "lift"))
        XCTAssertEqual(state(app, "sets"), "")
        XCTAssertTrue(dial(app).waitForExistence(timeout: 3))
        attachReducedScreenshot(named: "print-undone")
    }

    /// The rest ends by its dates, also while the app is not in front.
    @MainActor
    func testTheRestRunsByTheClock() {
        guard let app = open() else { return }
        dial(app).tap()
        let clock = app.element("workout.rest")
        guard require(clock, in: app, "the clock") else { return }
        let before = seconds(clock), left = Date()
        XCUIDevice.shared.press(.home)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 8))
        app.activate()
        guard require(clock, in: app, "the clock again") else { return }
        let after = seconds(clock), passed = Date().timeIntervalSince(left)
        XCTAssertEqual(Double(before - after), passed, accuracy: 3, "\(before) then \(after), \(passed) s later")

        guard let short = open("print", UITestLaunch(), ["-uiTestingRest", "6"]) else { return }
        dial(short).tap()
        XCTAssertTrue(wait(short, "phase", "rest"))
        XCTAssertTrue(wait(short, "phase", "lift", timeout: 12), "when it is over the block is the button again")
        XCTAssertTrue(dial(short).waitForExistence(timeout: 3))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        attachReducedScreenshot(named: "print-rest-over")
    }

    /// "2 minutes, 24 seconds" in seconds.
    @MainActor
    private func seconds(_ clock: XCUIElement) -> Int {
        let numbers = (clock.value as? String ?? "").split { !$0.isNumber }.compactMap { Int($0) }
        return numbers.count == 2 ? numbers[0] * 60 + numbers[1] : numbers.first ?? -1
    }

    // MARK: VoiceOver

    @MainActor
    func testVoiceOver() throws {
        guard let app = open() else { return }
        XCTAssertEqual(dial(app).label, "Done")
        XCTAssertEqual(dial(app).value as? String, "10 reps")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "workout.main").count, 1, "one element for the whole dial")
        XCTAssertFalse(number(app).exists, "nothing is printed yet")
        XCTAssertFalse(app.element("workout.rest").exists)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait]) { issue in
            // The two lines only a test reads.
            issue.element?.identifier.hasPrefix("design.") ?? false
        }
        dial(app).tap()
        guard require(number(app), in: app, "the printed number") else { return }
        XCTAssertEqual(number(app).label, "Repetitions")
        XCTAssertEqual(app.element("workout.rest").label, "Rest")
        XCTAssertTrue((app.element("workout.rest").value as? String ?? "").contains("2 minutes"), "\(app.element("workout.rest").value ?? "")")
        XCTAssertTrue(dial(app).waitForNonExistence(timeout: 3), "the dial is gone")
    }

    // MARK: Small phone, pictures

    @MainActor
    func testSmallPhone() {
        for language in [UITestLanguage.english, .hebrew] {
            guard let app = open("print", UITestLaunch(language: language), ["-uiTestingPhone", "375x667"]) else { return }
            XCTAssertEqual(dial(app).frame.width, 375, accuracy: 1)
            attachReducedScreenshot(named: "print-375-\(language.code)-lift")
            slide(dial(app), by: -67)
            XCTAssertTrue(wait(app, "value", "11"), "left brings larger numbers in \(language.code): \(state(app, "value"))")
            point(dial(app), x: 46, y: 86 - dial(app).frame.height / 2).tap()
            XCTAssertTrue(wait(app, "sets", "10"), "the smaller one is on the left in \(language.code): \(state(app, "sets"))")
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.8))
            attachReducedScreenshot(named: "print-375-\(language.code)-rest")
            app.element("print.undo").tap()
            XCTAssertTrue(wait(app, "phase", "lift"))
        }
    }

    @MainActor
    private func shoot(_ launch: UITestLaunch, _ color: String, _ more: [String] = []) {
        guard let app = open("print", launch, ["-uiTestingColor", color] + more) else { return }
        let name = "print-\(launch.tag)-\(color)"
        attachReducedScreenshot(named: "\(name)-lift")
        dial(app).tap()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.6))
        attachReducedScreenshot(named: "\(name)-rest")
    }

    @MainActor
    func testPicturesOfEveryColour() {
        shoot(UITestLaunch(language: .english, appearance: .light), "red")
        shoot(UITestLaunch(language: .hebrew, appearance: .dark), "blue")
        shoot(UITestLaunch(language: .hebrew, appearance: .light), "yellow", ["-uiTestingRest", "4"])
        shoot(UITestLaunch(language: .english, appearance: .dark), "green", ["-uiTestingRest", "4"])
        shoot(UITestLaunch(language: .english, appearance: .dark), "yellow")
        shoot(UITestLaunch(language: .hebrew, appearance: .light, textSize: .accessibilityXXXL), "green", ["-uiTestingPhone", "375x667"])
    }

    @MainActor
    func testStripsAndDigits() {
        for (page, color, launch) in [
            ("moments", "red", UITestLaunch(appearance: .light)), ("moments", "yellow", UITestLaunch(language: .hebrew, appearance: .dark)),
            ("dials", "red", UITestLaunch(language: .hebrew, appearance: .light)),
        ] {
            guard open(page, launch, ["-uiTestingColor", color]) != nil else { continue }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
            attachReducedScreenshot(named: "print-\(page)-\(launch.tag)", scale: 3)
        }
    }
}
