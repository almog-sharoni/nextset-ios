import XCTest

/// What a thumb does on the screen of the workout, and how its texts are read: for every test that trains.
@MainActor
extension XCTestCase {
    /// An open workout of the example plan.
    /// - Parameters:
    ///   - history: With the seeded history the weights are known.
    ///   - now: The clock stands there; with `-uiTestingClockRuns` it starts there.
    func workoutLaunch(
        language: UITestLanguage = .english, appearance: UITestAppearance? = .light, textSize: UITestLaunch.TextSize? = nil,
        phone: String? = nil, history: Bool = true, now: String? = "2026-03-15T09:30:00Z", _ arguments: [String] = []
    ) -> UITestLaunch {
        var launch = UITestLaunch(language: language, appearance: appearance, textSize: textSize, data: .openWorkout, now: now)
        if history { launch.extraArguments.append("-uiTestingSeedHistory") }
        if let phone { launch.extraArguments += ["-uiTestingPhone", phone] }
        launch.extraArguments += arguments
        return launch
    }

    /// Launches and waits until the dial stands there.
    func openWorkoutPage(_ launch: UITestLaunch? = nil, file: StaticString = #filePath, line: UInt = #line) -> WorkoutPage? {
        let page = WorkoutPage(launchApp(launch ?? workoutLaunch()))
        guard require(page.dial, in: page.app, "the dial", timeout: Self.launchTimeout, file: file, line: line) else { return nil }
        // The screen has come in, and the person stands still.
        Thread.sleep(forTimeInterval: 1)
        return page
    }

    func comesTrue(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.15)
        }
        return condition()
    }

    /// A tap on the dial at a distance from its middle number, after whatever sleeps there has woken.
    func tapDial(_ page: WorkoutPage, x: CGFloat = 0) {
        // The digits stand in the upper half of the block.
        page.dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)).withOffset(CGVector(dx: x, dy: 0)).tap()
    }

    /// Slides with a finger that lies at `from` from the middle and holds still before it leaves, so that nothing runs on.
    func slide(_ dial: XCUIElement, from: CGFloat, by dx: CGFloat) {
        let start = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).withOffset(CGVector(dx: from, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: 300, thenHoldForDuration: 0.3)
    }

    /// Waits until the question stands and its keys take a finger.
    func waitForKeys(_ page: WorkoutPage, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        guard require(page.question, in: page.app, "the question", file: file, line: line) else { return false }
        Thread.sleep(forTimeInterval: 0.8)
        return true
    }

    func answer(_ page: WorkoutPage, _ number: Int, file: StaticString = #filePath, line: UInt = #line) {
        guard waitForKeys(page, file: file, line: line) else { return }
        page.answer(number).tap()
        XCTAssertTrue(page.chosenAnswer.waitForExistence(timeout: 5), "the answer stands there", file: file, line: line)
    }

    /// "Start now", and the next set stands there.
    func goOn(_ page: WorkoutPage, file: StaticString = #filePath, line: UInt = #line) {
        page.startNow.tap()
        XCTAssertTrue(page.startNow.waitForNonExistence(timeout: 5), "the next set", file: file, line: line)
        Thread.sleep(forTimeInterval: 0.9)
    }

    /// Opens the keypad on the weight, types and keeps it.
    func typeWeight(_ text: String, _ page: WorkoutPage) {
        if !page.moreWeight.exists {
            page.weight.tap()
            // A weight that is not known yet opens the keypad at once.
            XCTAssertTrue(comesTrue { page.moreWeight.exists || page.typedWeight.exists }, "after a tap on the weight")
            Thread.sleep(forTimeInterval: 0.4)
        }
        if !page.typedWeight.exists { page.weight.tap() }
        guard require(page.typedWeight, in: page.app, "the keypad") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        page.typedWeight.typeText(text)
        page.typingDone.tap()
        XCTAssertTrue(page.keypad.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.4)
    }

    /// The number in "12 reps, planned 10".
    func reps(_ element: XCUIElement) -> Int { Int(spokenValue(element).prefix { $0.isNumber }) ?? -1 }

    /// What an element says, without the invisible characters that keep the directions apart.
    func spokenLabel(_ element: XCUIElement) -> String { Self.unmarked(element.label) }

    func spokenValue(_ element: XCUIElement) -> String { Self.unmarked(element.value as? String ?? "") }

    private static func unmarked(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ").filter { !"\u{2066}\u{2067}\u{2068}\u{2069}\u{200B}".contains($0) }
    }
}
