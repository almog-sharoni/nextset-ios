import XCTest

/// The workout as a whole: what somebody does in the gym that goes over more than one page, the hints of the first workout,
/// the room everything has in the largest text, what VoiceOver finds, and Reduce Motion. One set, Undo and the end of a
/// workout have `WorkoutUITests`.
final class WorkoutWholeUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    // MARK: Nothing typed is lost

    /// The keys are pressed as soon as the keypad is there, while it still comes up, and "Done" right after them.
    @MainActor
    func testQuickKeysInTheKeypad() throws {
        try typeQuickly(["47.5", "60", "102.5", "35", "8", "72.5", "100", "30"])
    }

    /// The same while the app stands still again and again.
    @MainActor
    func testQuickKeysWhileTheAppIsBusy() throws {
        try typeQuickly(["47.5", "102.5", "8", "72.5", "37.5"], ["-uiTestingStalls", "0.7"])
    }

    @MainActor
    private func typeQuickly(_ texts: [String], _ arguments: [String] = []) throws {
        guard let page = openWorkoutPage(workoutLaunch(arguments)) else { return }
        for text in texts {
            if !page.moreWeight.exists { page.weight.tap() }
            XCTAssertTrue(page.moreWeight.waitForExistence(timeout: 8))
            page.weight.tap()
            guard require(page.typedWeight, in: page.app, "the keypad") else { return }
            page.typedWeight.typeText(text)
            page.typingDone.tap()
            XCTAssertTrue(page.keypad.waitForNonExistence(timeout: 8))
            let isKept = comesTrue { self.spokenValue(page.weight).hasPrefix("\(text) ") }
            let trace = page.app.element("uitest.probe").label.components(separatedBy: "dial=").last ?? ""
            print("keypad \(text): \(trace)")
            XCTAssertTrue(isKept, "\(text) was typed: \(spokenValue(page.weight)); \(trace)")
        }
        XCTAssertFalse(page.clock.exists, "Typing saves no set")
    }

    // MARK: A busy phone

    /// The app stands still for two seconds again and again: every tap on the dial saves its set all the same, once.
    @MainActor
    func testEveryTapCountsWhileTheAppIsBusy() throws {
        guard let page = openWorkoutPage(workoutLaunch(phone: "375x667", ["-uiTestingStalls", "2"])) else { return }
        for round in 1...6 {
            tapDial(page)
            let isSaved = page.clock.waitForExistence(timeout: 12)
            XCTAssertTrue(isSaved, "tap \(round): \(page.app.element("uitest.probe").label)")
            // The mark comes when the number has landed.
            XCTAssertTrue(comesTrue(timeout: 12) { self.spokenLabel(page.marks).hasPrefix("1 of 3") }, "one tap, one set: \(spokenLabel(page.marks))")
            print("tap \(round): \(page.app.element("uitest.probe").label.components(separatedBy: "dial=").last ?? "")")
            guard isSaved else { continue }
            page.undo.tap()
            XCTAssertTrue(page.clock.waitForNonExistence(timeout: 12), "undo \(round)")
            Thread.sleep(forTimeInterval: 1.5)
        }
    }

    // MARK: The list during the rest

    /// The next exercise is swapped during the rest, then the one that was begun: rest, question and saved set stay.
    @MainActor
    func testSwapDuringTheRest() throws {
        guard let page = openWorkoutPage() else { return }
        let first = spokenLabel(page.exerciseName)
        tapDial(page)
        answer(page, 2)
        let clock = spokenValue(page.clock), number = spokenValue(page.number)
        XCTAssertTrue(page.openList())
        let second = spokenLabel(page.row(2))
        swap(2, page)
        XCTAssertEqual(spokenLabel(page.exerciseName), first)
        XCTAssertEqual(spokenValue(page.clock), clock)
        XCTAssertEqual(spokenValue(page.number), number)
        XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do 2 more")
        XCTAssertTrue(page.openList())
        XCTAssertNotEqual(spokenLabel(page.row(2)), second)

        swap(1, page)
        // The begun one is finished with its one set: its rest goes on, and the other exercise is next.
        guard require(page.next, in: page.app, "the new exercise, next") else { return }
        // It keeps its set and its place; the new one is one more in the list: "Chest Press Machine, exercise 1 of 8".
        let name = try XCTUnwrap(first.components(separatedBy: ", exercise").first)
        XCTAssertNotEqual(spokenLabel(page.next), "Next exercise: \(name)")
        XCTAssertTrue(spokenLabel(page.next).hasPrefix("Next exercise: "), spokenLabel(page.next))
        XCTAssertEqual(spokenLabel(page.exerciseName), "\(name), exercise 1 of 8")
        XCTAssertEqual(spokenValue(page.number), number)
        XCTAssertEqual(spokenValue(page.clock), clock)
        shoot("swap-the-begun-one")
        end(page, sets: 1)
    }

    /// From the open list: "…", Swap, the first one.
    @MainActor
    private func swap(_ row: Int, _ page: WorkoutPage) {
        page.rowMore(row).tap()
        guard require(page.rowAction(.swap), in: page.app, "Swap in the menu") else { return }
        page.rowAction(.swap).tap()
        guard require(page.swap(1), in: page.app, "another exercise") else { return }
        page.swap(1).tap()
        XCTAssertTrue(page.waitForListToClose())
    }

    /// "End workout" in the list, with open sets: the page tells how many, and only what was done is saved.
    @MainActor
    private func end(_ page: WorkoutPage, sets: Int) {
        XCTAssertTrue(page.openList())
        XCTAssertTrue(page.app.scrollUp(to: page.end))
        page.end.tap()
        guard require(page.endMessage, in: page.app, "what is still open") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("end-with-open-sets")
        page.endSave.tap()
        guard require(page.finishedScreen, in: page.app, "the finished workout") else { return }
        let summary = spokenLabel(page.finished(.summary))
        XCTAssertTrue(summary.hasPrefix(sets == 1 ? "1 set in" : "\(sets) sets in"), summary)
        page.finished(.done).tap()
        guard require(page.app.tabBars.firstMatch, in: page.app, "tabs after the workout") else { return }
        XCTAssertTrue(page.app.waitForProbe("openWorkouts", "0"), "probe: \(page.app.probe())")
    }

    @MainActor
    func testEndWithOpenSets() throws {
        guard let page = openWorkoutPage(workoutLaunch(["-uiTestingSetsDone", "4"])) else { return }
        tapDial(page)
        guard require(page.clock, in: page.app, "the rest") else { return }
        end(page, sets: 5)
    }

    // MARK: Hints

    /// The first workout of all: each hint once, in its place, and the cross ends them.
    @MainActor
    func testTheHintsOfTheFirstWorkout() throws {
        guard let page = openWorkoutPage(workoutLaunch(history: false, ["-uiTestingHints"])) else { return }
        guard require(page.hint(1), in: page.app, "the first hint") else { return }
        shoot("hint-1")
        tapDial(page)
        guard waitForKeys(page), require(page.line, in: page.app, "why it is asked") else { return }
        XCTAssertTrue(page.app.staticTexts["It decides when the weight goes up."].exists)
        XCTAssertFalse(page.hint(1).exists)
        shoot("hint-question")
        answer(page, 2)
        XCTAssertTrue(page.line.waitForNonExistence(timeout: 3), "It goes with the question")
        goOn(page)
        guard require(page.hint(2), in: page.app, "the second hint") else { return }
        shoot("hint-2")
        for _ in 0..<2 {
            tapDial(page)
            guard require(page.startNow, in: page.app, "the rest") else { return }
            XCTAssertFalse(page.hint(2).exists)
            goOn(page)
        }
        guard require(page.hint(3), in: page.app, "the third hint") else { return }
        shoot("hint-3")
        page.closeHint.tap()
        XCTAssertTrue(page.hint(3).waitForNonExistence(timeout: 3))
        XCTAssertFalse(page.clock.exists, "The cross saves no set")
    }

    // MARK: The answers on other phones

    /// Two taps on a key, and one in the room below it, are an answer and never the next set (16, 12), on the small phone,
    /// the large one, and with the largest text.
    @MainActor
    func testATapNearTheAnswersOnEveryPhone() throws {
        let launches = [
            workoutLaunch(language: .hebrew, phone: "375x667"), workoutLaunch(phone: "440x956"),
            workoutLaunch(textSize: .accessibilityXXXL, phone: "375x667"), workoutLaunch(language: .hebrew, textSize: .accessibilityXXXL),
        ]
        for launch in launches {
            guard let page = openWorkoutPage(launch) else { return }
            for number in 0...1 {
                if number > 0 { goOn(page) }
                tapDial(page)
                guard waitForKeys(page) else { return }
                let key = page.answer(number + 2)
                if number == 0 {
                    key.doubleTap()
                } else {
                    key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 26 + 28)).tap()
                }
                guard require(page.chosenAnswer, in: page.app, "answer \(number) on \(launch.tag)") else { return }
                XCTAssertTrue(spokenLabel(page.chosenAnswer).contains("\(number + 2)"), spokenLabel(page.chosenAnswer))
                XCTAssertTrue(page.clock.exists, "The rest goes on")
                XCTAssertTrue(page.question.waitForNonExistence(timeout: 2))
            }
        }
    }

    // MARK: Room for everything

    /// The largest text on the small phone, with long names: nothing is covered and every target takes a finger (16, 20).
    @MainActor
    func testRoomInTheLargestText() throws { try room(.english, .accessibilityXXXL) }
    @MainActor
    func testRoomInTheLargestTextHebrew() throws { try room(.hebrew, .accessibilityXXXL) }
    @MainActor
    func testRoomInTheUsualText() throws { try room(.english, nil) }

    @MainActor
    private func room(_ language: UITestLanguage, _ size: UITestLaunch.TextSize?) throws {
        continueAfterFailure = true
        let names = language.isRightToLeft
            ? ["חתירה בשיפוע עם תמיכת חזה ומשקולות", "פשיטת מרפק מעל הראש בכבל ביד אחת"]
            : ["Chest Supported Incline Dumbbell Row", "Single Arm Cable Overhead Triceps Extension"]
        func launch(_ more: [String] = []) -> UITestLaunch {
            workoutLaunch(
                language: language, textSize: size, phone: "375x667",
                ["-uiTestingFirstExercise", names[0], "-uiTestingSecondExercise", names[1]] + more
            )
        }
        let tag = "room-\(language.code)-\(size == nil ? "usual" : "largest")"
        guard let page = openWorkoutPage(launch()) else { return }
        shoot("\(tag)-1-lifting")
        checkRoom(page, "lifting")
        page.weight.tap()
        XCTAssertTrue(page.moreWeight.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.4)
        checkRoom(page, "the weight")
        tapDial(page)
        guard waitForKeys(page) else { return }
        shoot("\(tag)-2-question")
        checkRoom(page, "the question")
        answer(page, 0)
        Thread.sleep(forTimeInterval: 0.4)
        shoot("\(tag)-3-answered")
        checkRoom(page, "the answer")
        page.clock.tap()
        guard require(page.restTime(120), in: page.app, "the window of the rest") else { return }
        Thread.sleep(forTimeInterval: 0.4)
        shoot("\(tag)-4-window")
        checkRoom(page, "the window")

        guard let last = openWorkoutPage(launch(["-uiTestingSetsDone", "2"])) else { return }
        tapDial(last)
        guard waitForKeys(last), require(last.next, in: last.app, "the next exercise") else { return }
        shoot("\(tag)-5-next-exercise")
        checkRoom(last, "before another exercise")
        XCTAssertTrue(spokenLabel(last.next).contains(names[1]), spokenLabel(last.next))
        answer(last, 1)
        Thread.sleep(forTimeInterval: 0.4)
        shoot("\(tag)-6-next-exercise-answered")
        checkRoom(last, "before another exercise, answered")
    }

    /// What can be tapped is at least 44 high and wide, stands on the screen, and lies on nothing else. All places are from
    /// one moment: asking for them one by one takes so long on a busy machine that the window of the rest closes meanwhile.
    @MainActor
    private func checkRoom(_ page: WorkoutPage, _ state: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let tree = try? page.app.snapshot() else { return XCTFail("\(state): no picture of the screen", file: file, line: line) }
        var frames: [String: CGRect] = [:], left: [any XCUIElementSnapshot] = [tree]
        while let one = left.popLast() {
            if !one.identifier.isEmpty, frames[one.identifier] == nil { frames[one.identifier] = one.frame }
            left += one.children.reversed()
        }
        if state == "the window" { XCTAssertNotNil(frames["rest.time.120"], "the window is open", file: file, line: line) }
        let window = ["rest.less", "rest.more", "rest.onlyNow", "rest.always"] + [60, 90, 120, 150, 180, 240].map { "rest.time.\($0)" }
        let names = [
            "workout.exerciseName", "workout.undo", "workout.weight", "workout.weight.less", "workout.weight.more", "workout.marks",
            "workout.number", "workout.answer", "workout.startNow", "workout.next", "workout.main",
        ] + (0...4).map { "answer.\($0)" } + (frames["rest.time.120"] == nil ? ["workout.rest"] : window)
        let found = names.compactMap { name in frames[name].map { (name: name, frame: $0) } }
        XCTAssertGreaterThan(found.count, 3, "\(state): \(found.map(\.name))", file: file, line: line)
        let screen = page.app.frame.insetBy(dx: -1, dy: -1)
        for (index, one) in found.enumerated() {
            XCTAssertGreaterThanOrEqual(min(one.frame.width, one.frame.height), 43.5, "\(state): \(one.name) \(one.frame)", file: file, line: line)
            XCTAssertTrue(screen.contains(one.frame), "\(state): \(one.name) \(one.frame) is not on the screen", file: file, line: line)
            for other in found[(index + 1)...] {
                let common = one.frame.intersection(other.frame)
                let isCovered = !common.isNull && common.width > 2 && common.height > 2
                XCTAssertFalse(isCovered, "\(state): \(one.name) \(one.frame) and \(other.name) \(other.frame)", file: file, line: line)
            }
        }
    }

    // MARK: By ear

    /// What VoiceOver finds on every state of a set: a name and a kind for everything, and words that can do without the picture.
    @MainActor
    func testWhatVoiceOverFinds() throws {
        continueAfterFailure = true
        guard let page = openWorkoutPage(workoutLaunch(["-uiTestingSetsDone", "1"])) else { return }
        try audit(page, "lifting")
        XCTAssertTrue(spokenLabel(page.dial).hasPrefix("Done, set 2, "), spokenLabel(page.dial))
        XCTAssertTrue(spokenValue(page.dial).contains(" reps, planned ") || spokenValue(page.dial).hasSuffix(" reps"), spokenValue(page.dial))
        XCTAssertEqual(page.marks.label, "1 of 3 sets done")
        tapDial(page)
        guard waitForKeys(page) else { return }
        try audit(page, "question")
        for number in 0...4 {
            let words = "How many more could you do? " + (number == 4 ? "4 or more" : String(number))
            XCTAssertEqual(spokenLabel(page.answer(number)), words)
        }
        XCTAssertEqual(spokenLabel(page.clock), "Rest")
        answer(page, 2)
        try audit(page, "answered")
        page.clock.tap()
        guard require(page.restTime(120), in: page.app, "the window of the rest") else { return }
        Thread.sleep(forTimeInterval: 0.4)
        try audit(page, "window")
        XCTAssertTrue(page.openList())
        Thread.sleep(forTimeInterval: 0.6)
        try audit(page, "list")

        guard let last = openWorkoutPage(workoutLaunch(["-uiTestingSetsDone", "-1"])) else { return }
        tapDial(last)
        guard require(last.summary, in: last.app, "the end") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        try audit(last, "end")
    }

    @MainActor
    private func audit(_ page: WorkoutPage, _ state: String) throws {
        try page.app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait, .hitRegion]) { issue in
            let element = issue.element.map { "\($0.identifier) '\($0.label)' \($0.frame)" } ?? "no element"
            XCTFail("\(state): \(issue.compactDescription) \(element)")
            return true
        }
    }

    // MARK: Reduce Motion

    /// The same set without anything that flies or rises.
    @MainActor
    func testReduceMotion() throws {
        guard let page = openWorkoutPage(workoutLaunch(["-uiTestingReduceMotion"])) else { return }
        let planned = spokenValue(page.dial)
        tapDial(page)
        guard require(page.question, in: page.app, "the question") else { return }
        XCTAssertEqual(spokenValue(page.number), planned)
        shoot("reduce-motion-1-question")
        answer(page, 2)
        goOn(page)
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 2"), page.dial.label)
        shoot("reduce-motion-2-next")
        page.undo.tap()
        XCTAssertTrue(page.clock.waitForExistence(timeout: 5), "Undo of Start now: the rest again")
        guard let last = openWorkoutPage(workoutLaunch(["-uiTestingReduceMotion", "-uiTestingSetsDone", "-1"])) else { return }
        tapDial(last)
        guard require(last.summary, in: last.app, "the end") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        shoot("reduce-motion-3-end")
    }

    // MARK: The end on a dark colour

    /// The number of the dial is moved, the workout is hidden and opened again.
    @MainActor
    func testTheDialAfterHideWorkout() throws {
        guard let page = openWorkoutPage() else { return }
        let planned = reps(page.dial)
        slide(page.dial, from: 0, by: 130)
        Thread.sleep(forTimeInterval: 1)
        let moved = reps(page.dial)
        XCTAssertNotEqual(moved, planned, "the slide moved the number")
        shoot("hide-1-moved")
        page.hideWorkout()
        guard require(page.resume, in: page.app, "Today") else { return }
        page.resume.tap()
        guard require(page.dial, in: page.app, "the workout again") else { return }
        Thread.sleep(forTimeInterval: 1)
        shoot("hide-2-back")
        XCTAssertEqual(reps(page.dial), moved, "planned \(planned), moved to \(moved), then hidden and opened again")
    }

    /// Answered, "Not done", done again: the key of the old answer must answer.
    @MainActor
    func testTheKeyOfAnOldAnswer() throws {
        guard let page = openWorkoutPage() else { return }
        tapDial(page)
        answer(page, 2)
        goOn(page)
        page.marks.tap()
        guard require(page.changeSet(.notDone), in: page.app, "Not done") else { return }
        shoot("answer-1-change")
        page.changeSet(.notDone).tap()
        Thread.sleep(forTimeInterval: 1)
        shoot("answer-2-not-done")
        if page.closeSheet.exists { page.closeSheet.tap() }
        guard require(page.dial, in: page.app, "set 1 is open again") else { return }
        Thread.sleep(forTimeInterval: 1)
        tapDial(page)
        guard waitForKeys(page) else { return }
        shoot("answer-3-question-again")
        page.answer(2).tap()
        let went = page.question.waitForNonExistence(timeout: 3)
        shoot("answer-4-after-key-2")
        XCTAssertTrue(went, "the key 2 answers the question")
    }

    /// On cobalt the time of the phone is white while the colour covers the screen, and black again on the page after it.
    @MainActor
    func testTheStatusBarOnTheColour() throws {
        setPhone(.light)
        guard let page = openWorkoutPage(workoutLaunch(appearance: nil, ["-uiTestingDay", "2", "-uiTestingSetsDone", "-1"])) else { return }
        shoot("bar-1-page")
        tapDial(page)
        guard require(page.summary, in: page.app, "the end") else { return }
        Thread.sleep(forTimeInterval: 1)
        shoot("bar-2-end")
        XCTAssertGreaterThan(lightest(CGRect(x: 30, y: 15, width: 90, height: 40)), 0.9, "The time is white on blue")
        page.undo.tap()
        XCTAssertTrue(page.dial.waitForExistence(timeout: 5))
        shoot("bar-3-undone-at-once")
        XCTAssertGreaterThan(lightest(pagePoint), 0.9, "The page is light at once")
        Thread.sleep(forTimeInterval: 1)
        shoot("bar-4-undone")
        XCTAssertGreaterThan(lightest(pagePoint), 0.9, "The page stays light")
        tapDial(page)
        guard require(page.summary, in: page.app, "the end again") else { return }
        Thread.sleep(forTimeInterval: 1)
        page.app.buttons.matching(NSPredicate(format: "label == %@", "Reps you did, set 1")).firstMatch.tap()
        guard require(page.changeSet, in: page.app, "change a set") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("bar-5-sheet")
        let sheet = page.changeSet(.save).frame
        XCTAssertGreaterThan(lightest(CGRect(x: 14, y: sheet.minY - 20, width: 4, height: 4)), 0.9, "The sheet is light")
        page.changeSet(.save).tap()
        XCTAssertTrue(page.changeSet.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        page.finish.tap()
        guard require(page.finishedScreen, in: page.app, "the finished workout") else { return }
        shoot("bar-6-finished-at-once")
        Thread.sleep(forTimeInterval: 1)
        shoot("bar-7-finished")
        XCTAssertGreaterThan(lightest(pagePoint), 0.9, "The finished workout is light")
    }

    /// A phone that is dark itself: what stands on the colour of the end has the colour of the words below it.
    @MainActor
    func testTheStatusBarOnADarkPhone() throws {
        setPhone(.dark)
        for (day, name) in [("1", "red"), ("4", "green")] {
            guard let page = openWorkoutPage(workoutLaunch(appearance: nil, ["-uiTestingDay", day, "-uiTestingSetsDone", "-1"])) else { return }
            shoot("bar-dark-\(name)-1-page")
            print("BAR appearance:", XCUIDevice.shared.appearance.rawValue, "page:", lightest(pagePoint))
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 2)
            shoot("bar-dark-\(name)-home")
            page.app.activate()
            Thread.sleep(forTimeInterval: 2)
            shoot("bar-dark-\(name)-1b-page")
            XCUIDevice.shared.appearance = .dark
            Thread.sleep(forTimeInterval: 3)
            shoot("bar-dark-\(name)-1c-page")
            print("BAR appearance again:", XCUIDevice.shared.appearance.rawValue, "page:", lightest(pagePoint))
            tapDial(page)
            guard require(page.summary, in: page.app, "the end") else { return }
            Thread.sleep(forTimeInterval: 1)
            shoot("bar-dark-\(name)-2-end")
            XCTAssertGreaterThan(contrast(CGRect(x: 30, y: 15, width: 90, height: 40)), 3, "The time can be read on \(name)")
        }
    }

    /// The appearance of the simulator itself; light again after the test.
    @MainActor
    private func setPhone(_ appearance: XCUIDevice.Appearance) {
        XCUIDevice.shared.appearance = appearance
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = .light }
        Thread.sleep(forTimeInterval: 1)
    }

    private var pagePoint: CGRect { CGRect(x: 4, y: 130, width: 4, height: 4) }

    /// The lightest point of a part of the screen, as its darkest channel: 1 is white.
    @MainActor
    private func lightest(_ part: CGRect) -> Double {
        pixels(part).map { Double(min($0.x, $0.y, $0.z)) / 255 }.max() ?? 0
    }

    /// The contrast between the lightest and the darkest point of a part of the screen.
    @MainActor
    private func contrast(_ part: CGRect) -> Double {
        func light(_ value: UInt8) -> Double {
            let value = Double(value) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let all = pixels(part).map { 0.2126 * light($0.x) + 0.7152 * light($0.y) + 0.0722 * light($0.z) }
        guard let least = all.min(), let most = all.max() else { return 0 }
        return (most + 0.05) / (least + 0.05)
    }

    @MainActor
    private func pixels(_ part: CGRect) -> [SIMD3<UInt8>] {
        let image = XCUIScreen.main.screenshot().image, scale = image.scale
        guard let cut = image.cgImage?.cropping(to: part.applying(CGAffineTransform(scaleX: scale, y: scale))) else { return [] }
        guard let context = CGContext(
            data: nil, width: cut.width, height: cut.height, bitsPerComponent: 8, bytesPerRow: cut.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return [] }
        context.draw(cut, in: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
        guard let data = context.data else { return [] }
        let bytes = UnsafeRawBufferPointer(start: data, count: cut.width * cut.height * 4)
        return stride(from: 0, to: bytes.count, by: 4).map { SIMD3(bytes[$0], bytes[$0 + 1], bytes[$0 + 2]) }
    }

    @MainActor
    private func shoot(_ name: String) { attachReducedScreenshot(named: "workout-\(name)") }
}
