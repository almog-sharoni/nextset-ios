import XCTest

/// The screen of the workout, used the way it is used in the gym: one tap per set, the question while the rest runs, Undo, the
/// next exercise, the end. The list and its pages have `WorkoutListUITests`, the rest and its window `RestTimerUITests`.
///
/// Every test starts from a fresh store with the example plan and an open "Upper A" (17 sets). With the seeded history the
/// weights are known. The clock is frozen, so a rest never runs out by itself; a launch with a later time shows the rest that
/// is over.
final class WorkoutUITests: XCTestCase {
    private static let now = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws { continueAfterFailure = false }

    // MARK: One set

    /// From the tap to the next set, with a picture of every state.
    @MainActor
    func testFromTheTapToTheNextSet() throws {
        guard let page = open() else { return }
        shoot("set-01-lifting")
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 1"), page.dial.label)
        let planned = value(page.dial)

        // Two quick taps are one set.
        page.dial.doubleTap()
        guard require(page.question, in: page.app, "question") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("set-02-question")
        XCTAssertTrue(page.clock.exists)
        XCTAssertEqual(value(page.number), planned)
        XCTAssertEqual(page.marks.label, "1 of 3 sets done")

        page.answer(2).tap()
        guard require(page.chosenAnswer, in: page.app, "answer") else { return }
        XCTAssertEqual(text(page.chosenAnswer), "Could do 2 more")
        XCTAssertFalse(page.question.isHittable)
        Thread.sleep(forTimeInterval: 0.5)
        shoot("set-03-answered")

        page.startNow.tap()
        XCTAssertTrue(page.dial.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        shoot("set-04-next-set")
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 2"), page.dial.label)
        XCTAssertEqual(value(page.dial), planned, "Every set starts at its plan")
        XCTAssertFalse(page.startNow.exists || page.chosenAnswer.exists || page.question.exists)
    }

    // MARK: The number

    /// A slide never saves, a neighbour is a number too, and every set starts at its plan (contract 16, 2 to 5).
    @MainActor
    func testSlideThenTapAndTapOnANeighbour() throws {
        guard let page = open() else { return }
        let planned = reps(page.dial)
        let pitch = page.app.frame.width / 2 - 46
        // The neighbour is taken and pulled to the middle.
        slide(page.dial, from: pitch, by: -pitch)
        XCTAssertTrue(waitUntil { self.reps(page.dial) == planned + 1 }, value(page.dial))
        XCTAssertEqual(value(page.dial), "\(planned + 1) reps, planned \(planned)")
        XCTAssertFalse(page.clock.exists, "A slide saves nothing")
        shoot("dial-01-moved")
        // Too short for a number, but no tap either.
        slide(page.dial, from: 0, by: 30)
        XCTAssertFalse(page.clock.waitForExistence(timeout: 1))
        XCTAssertEqual(reps(page.dial), planned + 1)

        tapDial(page)
        XCTAssertTrue(waitUntil { self.reps(page.number) == planned + 1 }, value(page.number))
        goOn(page)
        XCTAssertEqual(reps(page.dial), planned, "The number was for that set only")

        tapDial(page, x: pitch)
        XCTAssertTrue(waitUntil { self.reps(page.number) == planned + 1 }, value(page.number))
        XCTAssertEqual(page.marks.label, "2 of 3 sets done")
        XCTAssertEqual(page.marks.value as? String, "\(planned + 1), \(planned + 1)")
    }

    // MARK: Undo

    /// Answer, changed answer, corrected number, set: each step goes back alone, down to an untouched workout (4.4).
    @MainActor
    func testUndoGoesBackStepByStep() throws {
        guard let page = open() else { return }
        let planned = reps(page.dial)
        XCTAssertFalse(page.undo.exists, "Nothing to take back")
        tapDial(page)
        answer(page, 2)
        XCTAssertEqual(text(page.chosenAnswer), "Could do 2 more")

        // The line brings the keys back; another one changes the answer.
        page.chosenAnswer.tap()
        guard require(page.question, in: page.app, "the keys again") else { return }
        XCTAssertTrue(page.answer(2).isSelected)
        answer(page, 0)
        XCTAssertEqual(text(page.chosenAnswer), "Could do no more")

        // The printed number is corrected.
        slide(page.number, from: 0, by: page.app.frame.width / 2 - 40)
        XCTAssertTrue(waitUntil { self.reps(page.number) == planned - 1 }, value(page.number))

        page.undo.tap()
        XCTAssertTrue(waitUntil { self.reps(page.number) == planned }, value(page.number))
        XCTAssertEqual(text(page.chosenAnswer), "Could do no more")
        page.undo.tap()
        XCTAssertTrue(waitUntil { self.text(page.chosenAnswer) == "Could do 2 more" }, text(page.chosenAnswer))
        page.undo.tap()
        XCTAssertTrue(waitUntil { page.question.exists && page.answer(1).isHittable }, "The question stands again")
        page.undo.tap()
        XCTAssertTrue(page.dial.waitForExistence(timeout: 5))
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 1"), page.dial.label)
        XCTAssertEqual(reps(page.dial), planned)
        XCTAssertTrue(page.undo.waitForNonExistence(timeout: 3), "An untouched workout")
        Thread.sleep(forTimeInterval: 0.6)
        shoot("undo-untouched")
    }

    // MARK: The question

    /// Two taps on a key, and one that lands in the room below it, are an answer and never the next set (16, 12).
    @MainActor
    func testATapNearTheAnswersNeverEndsTheRest() throws {
        guard let page = open() else { return }
        for number in 0...2 {
            if number > 0 { goOn(page) }
            tapDial(page)
            guard waitForKeys(page) else { return }
            let key = page.answer(number + 1)
            switch number {
            case 0: key.doubleTap()
            case 1: key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 26 + 30)).tap()
            default: key.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3)).tap()
            }
            guard require(page.chosenAnswer, in: page.app, "answer \(number)") else { return }
            XCTAssertEqual(text(page.chosenAnswer), "Could do \(number + 1) more")
            XCTAssertTrue(page.clock.exists, "The rest goes on")
        }
        // The line can be tapped on its first letter and on its chevron.
        for x in [0.02, 0.98] {
            page.chosenAnswer.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
            XCTAssertTrue(waitForKeys(page), "the keys after a tap at \(x)")
            answer(page, 0)
        }
    }

    // MARK: The weight

    @MainActor
    func testChangeTheWeightAndTypeIt() throws {
        guard let page = open() else { return }
        let old = value(page.weight)
        page.weight.tap()
        guard require(page.moreWeight, in: page.app, "plus beside the weight") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        shoot("weight-01-changing")
        XCTAssertLessThan(page.lessWeight.frame.midX, page.moreWeight.frame.midX)
        page.moreWeight.tap()
        XCTAssertTrue(waitUntil { self.value(page.weight) != old }, old)
        page.lessWeight.tap()
        XCTAssertTrue(waitUntil { self.value(page.weight) == old }, value(page.weight))

        // A tap on the number between them: the keypad. The cross keeps the old weight.
        page.weight.tap()
        guard require(page.typedWeight, in: page.app, "the keypad") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("weight-02-keypad")
        page.typedWeight.typeText("60")
        page.typingClose.tap()
        XCTAssertTrue(page.keypad.waitForNonExistence(timeout: 5))
        XCTAssertEqual(value(page.weight), old)

        type("52.5", page)
        XCTAssertTrue(value(page.weight).hasPrefix("52.5"), value(page.weight))
        // It closes with a tap anywhere else, and the block goes on working.
        tapDial(page)
        XCTAssertTrue(page.clock.waitForExistence(timeout: 5))
        XCTAssertFalse(page.moreWeight.exists)
        XCTAssertTrue(value(page.weight).hasPrefix("52.5"), "The open sets follow: \(value(page.weight))")
    }

    /// Never done before: the set can be saved without a weight, and the weight is asked afterwards (4.11).
    @MainActor
    func testFirstTimeWithoutAWeight() throws {
        guard let page = open(launch(history: false)) else { return }
        shoot("first-01-unknown")
        tapDial(page)
        guard waitForKeys(page) else { return }
        answer(page, 3)
        let which = page.app.element("workout.whichWeight")
        guard require(which, in: page.app, "Which weight?") else { return }
        Thread.sleep(forTimeInterval: 0.4)
        shoot("first-02-which-weight")
        which.tap()
        guard require(page.typedWeight, in: page.app, "the keypad") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        page.typedWeight.typeText("40")
        page.typingDone.tap()
        XCTAssertTrue(page.keypad.waitForNonExistence(timeout: 5))
        XCTAssertTrue(which.waitForNonExistence(timeout: 3))
        XCTAssertTrue(waitUntil { self.value(page.weight).hasPrefix("40") }, "The open sets take it: \(value(page.weight))")
        XCTAssertTrue(page.clock.exists)
    }

    /// An exercise without a weight, one whose weight is help, and a long Hebrew name.
    @MainActor
    func testKindsOfWeights() throws {
        for kind in ["noWeight", "help"] {
            guard let page = open(launch(["-uiTestingFirstExercise", kind])) else { return }
            XCTAssertEqual(page.weight.exists, kind == "help")
            shoot("kind-\(kind)-1")
            tapDial(page)
            guard waitForKeys(page) else { return }
            shoot("kind-\(kind)-2-rest")
        }
        guard let page = open(launch(language: .hebrew, phone: "375x667", ["-uiTestingFirstExercise", "לחיצת רגליים אנכית במכשיר הישן שבחדר הקטן"])) else { return }
        XCTAssertTrue(text(page.exerciseName).contains("שבחדר הקטן"), text(page.exerciseName))
        type("102.5", page)
        shoot("kind-long-name-1")
        tapDial(page)
        guard waitForKeys(page) else { return }
        shoot("kind-long-name-2-rest")
        XCTAssertFalse(page.exerciseName.frame.intersects(page.undo.frame), "\(page.exerciseName.frame) \(page.undo.frame)")
    }

    // MARK: The next exercise, and the end

    /// After the last set of an exercise the next one stands above its weight, and only after the rest at the top (4.13).
    @MainActor
    func testTheNextExerciseComesAfterTheRest() throws {
        guard let page = open(launch(["-uiTestingSetsDone", "2"])) else { return }
        let first = text(page.exerciseName)
        tapDial(page)
        guard waitForKeys(page), require(page.next, in: page.app, "the next exercise") else { return }
        Thread.sleep(forTimeInterval: 0.3)
        shoot("next-01-question")
        XCTAssertEqual(text(page.exerciseName), first, "The name belongs to the printed set")
        XCTAssertTrue(text(page.next).contains("Wide Grip Lat Pulldown"), text(page.next))
        XCTAssertFalse(page.marks.exists)
        answer(page, 1)
        page.startNow.tap()
        XCTAssertTrue(waitUntil { self.text(page.exerciseName).contains("Wide Grip Lat Pulldown") }, text(page.exerciseName))
        XCTAssertFalse(page.next.exists)
        XCTAssertEqual(page.marks.label, "0 of 3 sets done")
        // Undo goes back over the exercise, rest and all.
        page.undo.tap()
        XCTAssertTrue(waitUntil { self.text(page.exerciseName) == first }, text(page.exerciseName))
    }

    /// Seventeen sets, one tap each, some answered; then the last question, and Finish.
    @MainActor
    func testOneTapPerSetUntilTheEnd() throws {
        guard let page = open() else { return }
        for number in 1...17 {
            tapDial(page)
            if number == 17 { break }
            guard require(page.startNow, in: page.app, "the rest after set \(number)") else { return }
            if !number.isMultiple(of: 3), waitForKeys(page) { answer(page, 3) }
            goOn(page)
        }
        guard require(page.summary, in: page.app, "the end"), require(page.question, in: page.app, "the last question") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("end-01-question")
        XCTAssertEqual(page.app.element("workout.summary.sets").label, "17 sets")
        XCTAssertFalse(page.clock.exists, "Nothing is left to rest for")
        page.answer(1).tap()
        XCTAssertTrue(page.question.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        shoot("end-02-answered")
        page.finish.tap()
        guard require(page.finishedScreen, in: page.app, "the finished workout") else { return }
        let summary = page.finished(.summary).label
        XCTAssertTrue(summary.hasPrefix("17 sets in"), summary)
        page.finished(.done).tap()
        guard require(page.app.tabBars.firstMatch, in: page.app, "tabs after the workout") else { return }
        XCTAssertTrue(page.app.waitForProbe("openWorkouts", "0"), "probe: \(page.app.probe())")
        XCTAssertFalse(page.miniBar.exists)
    }

    /// Undo on the end screen brings the last set back; a number there opens "Change a set".
    @MainActor
    func testUndoAndChangeAtTheEnd() throws {
        guard let page = open(launch(["-uiTestingSetsDone", "-1"])) else { return }
        tapDial(page)
        guard require(page.summary, in: page.app, "the end") else { return }
        page.app.buttons.matching(NSPredicate(format: "label == %@", "Reps you did, set 1")).firstMatch.tap()
        guard require(page.changeSet, in: page.app, "change a set") else { return }
        page.changeSet(.save).tap()
        XCTAssertTrue(page.changeSet.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        page.undo.tap()
        XCTAssertTrue(page.dial.waitForExistence(timeout: 5))
        XCTAssertTrue(page.summary.waitForNonExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.5)
        shoot("end-03-undone")
    }

    // MARK: Leaving and coming back

    /// Put aside, closed by the system, opened again: the same rest, the same question (4.14, 8).
    @MainActor
    func testNothingIsLostWhenTheAppIsClosed() throws {
        guard let page = open() else { return }
        tapDial(page)
        guard waitForKeys(page) else { return }
        let clock = value(page.clock), number = reps(page.number)
        page.hideWorkout()
        guard require(page.app.tabBars.firstMatch, in: page.app, "the tabs") else { return }
        page.app.openTab(.plan)
        guard require(page.miniBar, in: page.app, "the mini bar") else { return }
        shoot("mini-bar-rest")
        page.miniBar.tap()
        guard require(page.question, in: page.app, "the same question") else { return }
        XCTAssertEqual(value(page.clock), clock)

        var again = launch(now: "2026-03-15T09:31:00Z")
        again.data = .examplePlan
        again.keepsData = true
        again.extraArguments = []
        let after = WorkoutPage(launchApp(again))
        guard require(after.clock, in: after.app, "the rest after a restart", timeout: Self.launchTimeout) else { return }
        XCTAssertNotEqual(value(after.clock), clock, "The rest went on")
        XCTAssertEqual(reps(after.number), number)
        XCTAssertTrue(waitForKeys(after), "An unanswered question is there again")

        // Ten minutes later the set waits.
        again.now = "2026-03-15T09:40:00Z"
        let late = WorkoutPage(launchApp(again))
        guard require(late.dial, in: late.app, "the next set", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(late.dial.label.hasPrefix("Done, set 2"), late.dial.label)
        guard require(late.status, in: late.app, "the waiting set") else { return }
        XCTAssertTrue(text(late.status).hasPrefix("Waiting 7:"), text(late.status))
        Thread.sleep(forTimeInterval: 0.5)
        shoot("waiting")
        late.hideWorkout()
        late.app.openTab(.plan)
        guard require(late.miniBar, in: late.app, "the mini bar") else { return }
        shoot("mini-bar-waiting")
    }

    // MARK: Pictures of every state on every phone

    @MainActor func testPicturesSmallPhone() throws { try pictures("en-light-375", launch(phone: "375x667")) }
    @MainActor func testPicturesSmallPhoneHebrewDark() throws { try pictures("he-dark-375", launch(language: .hebrew, appearance: .dark, phone: "375x667", ["-uiTestingDay", "3"])) }
    @MainActor func testPicturesBlue() throws { try pictures("en-light-402-blue", launch(["-uiTestingDay", "2"])) }
    @MainActor func testPicturesYellowHebrew() throws { try pictures("he-light-402-yellow", launch(language: .hebrew, ["-uiTestingDay", "3"])) }
    @MainActor func testPicturesGreenDark() throws { try pictures("en-dark-402-green", launch(appearance: .dark, ["-uiTestingDay", "4"])) }
    @MainActor func testPicturesLargePhone() throws { try pictures("en-light-440", launch(phone: "440x956")) }
    @MainActor func testPicturesLargePhoneHebrewDark() throws { try pictures("he-dark-440", launch(language: .hebrew, appearance: .dark, phone: "440x956", ["-uiTestingDay", "2"])) }
    @MainActor func testPicturesLargestText() throws { try pictures("en-light-375-text", launch(textSize: .accessibilityXXXL, phone: "375x667")) }
    @MainActor func testPicturesLargestTextHebrew() throws { try pictures("he-dark-402-text", launch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL)) }

    /// Lifting, question, answer, the window of the rest; the rest before another exercise; the end.
    @MainActor
    private func pictures(_ name: String, _ launch: UITestLaunch) throws {
        guard let page = open(launch) else { return }
        shoot("\(name)-1-lifting")
        page.weight.tap()
        XCTAssertTrue(page.moreWeight.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.5)
        shoot("\(name)-2-weight")
        tapDial(page)
        guard waitForKeys(page) else { return }
        shoot("\(name)-3-question")
        for element in [page.answer(0), page.answer(4), page.startNow, page.undo, page.exerciseName, page.weight, page.marks, page.clock] {
            XCTAssertTrue(element.isHittable, "\(element) on \(name)")
        }
        XCTAssertGreaterThanOrEqual(page.startNow.frame.minY - page.answer(2).frame.maxY, -1, "The keys end where Start now begins")
        answer(page, 2)
        Thread.sleep(forTimeInterval: 0.4)
        shoot("\(name)-4-answered")
        Thread.sleep(forTimeInterval: 0.5)
        page.clock.tap()
        guard require(page.restTime(120), in: page.app, "the window of the rest") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        shoot("\(name)-5-window")

        var next = launch
        next.extraArguments += ["-uiTestingSetsDone", launch.extraArguments.contains("4") ? "1" : "2"]
        guard let before = open(next) else { return }
        shoot("\(name)-6-third-set")
        tapDial(before)
        guard waitForKeys(before) else { return }
        shoot("\(name)-7-next-exercise")

        var end = launch
        end.extraArguments += ["-uiTestingSetsDone", "-1"]
        guard let last = open(end) else { return }
        tapDial(last)
        guard require(last.summary, in: last.app, "the end") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        shoot("\(name)-8-end")
        XCTAssertTrue(last.finish.isHittable)
    }

    // MARK: Helpers

    @MainActor
    private func launch(
        language: UITestLanguage = .english, appearance: UITestAppearance = .light, textSize: UITestLaunch.TextSize? = nil,
        phone: String? = nil, history: Bool = true, now: String? = WorkoutUITests.now, _ arguments: [String] = []
    ) -> UITestLaunch {
        var launch = UITestLaunch(language: language, appearance: appearance, textSize: textSize, data: .openWorkout, now: now)
        if history { launch.extraArguments.append("-uiTestingSeedHistory") }
        if let phone { launch.extraArguments += ["-uiTestingPhone", phone] }
        launch.extraArguments += arguments
        return launch
    }

    @MainActor
    private func open(_ launch: UITestLaunch? = nil, file: StaticString = #filePath, line: UInt = #line) -> WorkoutPage? {
        let page = WorkoutPage(launchApp(launch ?? self.launch()))
        guard require(page.dial, in: page.app, "the dial", timeout: Self.launchTimeout, file: file, line: line) else { return nil }
        // The screen has come in, and the person stands still.
        Thread.sleep(forTimeInterval: 1)
        return page
    }

    /// A tap on the dial at a distance from its middle number, after whatever sleeps there has woken.
    @MainActor
    private func tapDial(_ page: WorkoutPage, x: CGFloat = 0) {
        // The digits stand in the upper half of the block.
        page.dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)).withOffset(CGVector(dx: x, dy: 0)).tap()
    }

    /// Slides with a finger that lies at `from` from the middle and holds still before it leaves, so that nothing runs on.
    @MainActor
    private func slide(_ dial: XCUIElement, from: CGFloat, by dx: CGFloat) {
        let start = dial.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).withOffset(CGVector(dx: from, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: 300, thenHoldForDuration: 0.3)
    }

    /// Waits until the question stands and its keys take a finger.
    @MainActor
    private func waitForKeys(_ page: WorkoutPage, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        guard require(page.question, in: page.app, "the question", file: file, line: line) else { return false }
        Thread.sleep(forTimeInterval: 0.8)
        return true
    }

    @MainActor
    private func answer(_ page: WorkoutPage, _ number: Int, file: StaticString = #filePath, line: UInt = #line) {
        guard waitForKeys(page, file: file, line: line) else { return }
        page.answer(number).tap()
        XCTAssertTrue(page.chosenAnswer.waitForExistence(timeout: 5), "the answer stands there", file: file, line: line)
    }

    /// "Start now", and the next set stands there.
    @MainActor
    private func goOn(_ page: WorkoutPage, file: StaticString = #filePath, line: UInt = #line) {
        page.startNow.tap()
        XCTAssertTrue(page.startNow.waitForNonExistence(timeout: 5), "the next set", file: file, line: line)
        Thread.sleep(forTimeInterval: 0.9)
    }

    /// Opens the keypad on the weight, types and keeps it.
    @MainActor
    private func type(_ text: String, _ page: WorkoutPage) {
        if !page.moreWeight.exists {
            page.weight.tap()
            XCTAssertTrue(page.moreWeight.waitForExistence(timeout: 3))
            Thread.sleep(forTimeInterval: 0.4)
        }
        page.weight.tap()
        guard require(page.typedWeight, in: page.app, "the keypad") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        page.typedWeight.typeText(text)
        page.typingDone.tap()
        XCTAssertTrue(page.keypad.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.4)
    }

    /// The number in "12 reps, planned 10".
    @MainActor
    private func reps(_ element: XCUIElement) -> Int { Int(value(element).prefix { $0.isNumber }) ?? -1 }

    @MainActor
    private func shoot(_ name: String) { attachReducedScreenshot(named: "workout-\(name)") }

    /// What an element says, without the invisible characters that keep the directions apart.
    @MainActor
    private func text(_ element: XCUIElement) -> String { Self.plain(element.label) }

    @MainActor
    private func value(_ element: XCUIElement) -> String { Self.plain(element.value as? String ?? "") }

    private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{00A0}", with: " ").filter { !"\u{2066}\u{2067}\u{2068}\u{2069}\u{200B}".contains($0) }
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.15)
        }
        return condition()
    }
}
