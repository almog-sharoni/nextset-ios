import XCTest

/// The screen of the workout, used the way it is used in the gym: one tap per set, the question while the rest runs, Undo, the
/// next exercise, the end. The list and its pages have `WorkoutListUITests`, the rest and its window `RestTimerUITests`.
///
/// Every test starts from a fresh store with the example plan and an open "Upper A" (17 sets). With the seeded history the
/// weights are known. The clock is frozen, so a rest never runs out by itself; a launch with a later time shows the rest that
/// is over.
final class WorkoutUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    // MARK: One set

    /// From the tap to the next set, with a picture of every state.
    @MainActor
    func testFromTheTapToTheNextSet() throws {
        guard let page = openWorkoutPage() else { return }
        shoot("set-01-lifting")
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 1"), page.dial.label)
        let planned = spokenValue(page.dial)

        // Two quick taps are one set.
        page.dial.doubleTap()
        guard require(page.question, in: page.app, "question") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("set-02-question")
        XCTAssertTrue(page.clock.exists)
        XCTAssertEqual(spokenValue(page.number), planned)
        XCTAssertEqual(page.marks.label, "1 of 3 sets done")

        page.answer(2).tap()
        guard require(page.chosenAnswer, in: page.app, "answer") else { return }
        XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do 2 more")
        XCTAssertFalse(page.question.exists || page.answer(2).exists, "Only the answer can be found now")
        Thread.sleep(forTimeInterval: 0.5)
        shoot("set-03-answered")

        page.startNow.tap()
        XCTAssertTrue(page.dial.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        shoot("set-04-next-set")
        XCTAssertTrue(page.dial.label.hasPrefix("Done, set 2"), page.dial.label)
        XCTAssertEqual(spokenValue(page.dial), planned, "Every set starts at its plan")
        XCTAssertFalse(page.startNow.exists || page.chosenAnswer.exists || page.question.exists)
    }

    // MARK: The number

    /// A slide never saves, a neighbour is a number too, and every set starts at its plan (contract 16, 2 to 5).
    @MainActor
    func testSlideThenTapAndTapOnANeighbour() throws {
        guard let page = openWorkoutPage() else { return }
        let planned = reps(page.dial)
        let pitch = page.app.frame.width / 2 - 46
        // The neighbour is taken and pulled to the middle.
        slide(page.dial, from: pitch, by: -pitch)
        XCTAssertTrue(comesTrue { self.reps(page.dial) == planned + 1 }, spokenValue(page.dial))
        XCTAssertEqual(spokenValue(page.dial), "\(planned + 1) reps, planned \(planned)")
        XCTAssertFalse(page.clock.exists, "A slide saves nothing")
        shoot("dial-01-moved")
        // Too short for a number, but no tap either.
        slide(page.dial, from: 0, by: 30)
        XCTAssertFalse(page.clock.waitForExistence(timeout: 1))
        XCTAssertEqual(reps(page.dial), planned + 1)

        tapDial(page)
        XCTAssertTrue(comesTrue { self.reps(page.number) == planned + 1 }, spokenValue(page.number))
        goOn(page)
        XCTAssertEqual(reps(page.dial), planned, "The number was for that set only")

        tapDial(page, x: pitch)
        XCTAssertTrue(comesTrue { self.reps(page.number) == planned + 1 }, spokenValue(page.number))
        // The mark comes when the printed number has landed.
        XCTAssertTrue(comesTrue { page.marks.label == "2 of 3 sets done" }, page.marks.label)
        XCTAssertEqual(page.marks.value as? String, "\(planned + 1), \(planned + 1)")
    }

    // MARK: Undo

    /// Answer, changed answer, corrected number, set: each step goes back alone, down to an untouched workout (4.4).
    @MainActor
    func testUndoGoesBackStepByStep() throws {
        guard let page = openWorkoutPage() else { return }
        let planned = reps(page.dial)
        XCTAssertFalse(page.undo.exists, "Nothing to take back")
        tapDial(page)
        answer(page, 2)
        XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do 2 more")

        // The line brings the keys back; another one changes the answer.
        page.chosenAnswer.tap()
        guard require(page.question, in: page.app, "the keys again") else { return }
        XCTAssertTrue(page.answer(2).isSelected)
        answer(page, 0)
        XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do no more")

        // The printed number is corrected.
        slide(page.number, from: 0, by: page.app.frame.width / 2 - 40)
        XCTAssertTrue(comesTrue { self.reps(page.number) == planned - 1 }, spokenValue(page.number))

        page.undo.tap()
        XCTAssertTrue(comesTrue { self.reps(page.number) == planned }, spokenValue(page.number))
        XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do no more")
        page.undo.tap()
        XCTAssertTrue(comesTrue { self.spokenLabel(page.chosenAnswer) == "Could do 2 more" }, spokenLabel(page.chosenAnswer))
        page.undo.tap()
        XCTAssertTrue(comesTrue { page.question.exists && page.answer(1).isHittable }, "The question stands again")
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
        guard let page = openWorkoutPage() else { return }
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
            XCTAssertEqual(spokenLabel(page.chosenAnswer), "Could do \(number + 1) more")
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
        guard let page = openWorkoutPage() else { return }
        let old = spokenValue(page.weight)
        page.weight.tap()
        guard require(page.moreWeight, in: page.app, "plus beside the weight") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        shoot("weight-01-changing")
        XCTAssertLessThan(page.lessWeight.frame.midX, page.moreWeight.frame.midX)
        page.moreWeight.tap()
        XCTAssertTrue(comesTrue { self.spokenValue(page.weight) != old }, old)
        page.lessWeight.tap()
        XCTAssertTrue(comesTrue { self.spokenValue(page.weight) == old }, spokenValue(page.weight))

        // A tap on the number between them: the keypad. The cross keeps the old weight.
        page.weight.tap()
        guard require(page.typedWeight, in: page.app, "the keypad") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        shoot("weight-02-keypad")
        page.typedWeight.typeText("60")
        page.typingClose.tap()
        XCTAssertTrue(page.keypad.waitForNonExistence(timeout: 5))
        XCTAssertEqual(spokenValue(page.weight), old)

        typeWeight("52.5", page)
        XCTAssertTrue(spokenValue(page.weight).hasPrefix("52.5"), spokenValue(page.weight))
        // It closes with a tap anywhere else, and the block goes on working.
        tapDial(page)
        XCTAssertTrue(page.clock.waitForExistence(timeout: 5))
        XCTAssertFalse(page.moreWeight.exists)
        XCTAssertTrue(spokenValue(page.weight).hasPrefix("52.5"), "The open sets follow: \(spokenValue(page.weight))")
    }

    /// Never done before: the set can be saved without a weight, and the weight is asked afterwards (4.11).
    @MainActor
    func testFirstTimeWithoutAWeight() throws {
        guard let page = openWorkoutPage(workoutLaunch(history: false)) else { return }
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
        XCTAssertTrue(comesTrue { self.spokenValue(page.weight).hasPrefix("40") }, "The open sets take it: \(spokenValue(page.weight))")
        XCTAssertTrue(page.clock.exists)

        // Nothing typed after the set: the next one asks where its weight stands.
        guard let again = openWorkoutPage(workoutLaunch(history: false)) else { return }
        tapDial(again)
        answer(again, 3)
        goOn(again)
        Thread.sleep(forTimeInterval: 0.6)
        shoot("first-03-next-set-asks")
        XCTAssertEqual(spokenValue(again.weight), "Which weight?")
        XCTAssertGreaterThanOrEqual(again.weight.frame.height, 44)
        again.weight.tap()
        XCTAssertTrue(again.typedWeight.waitForExistence(timeout: 5), "One tap opens the keypad")
        again.typingClose.tap()
        XCTAssertTrue(again.keypad.waitForNonExistence(timeout: 5))
    }

    /// An exercise without a weight, one whose weight is help, and a long Hebrew name.
    @MainActor
    func testKindsOfWeights() throws {
        for kind in ["noWeight", "help"] {
            // With a history the exercise has a weight, whatever its kind.
            guard let page = openWorkoutPage(workoutLaunch(history: kind == "help", ["-uiTestingFirstExercise", kind])) else { return }
            XCTAssertEqual(page.weight.exists, kind == "help")
            shoot("kind-\(kind)-1")
            tapDial(page)
            guard waitForKeys(page) else { return }
            shoot("kind-\(kind)-2-rest")
        }
        guard let page = openWorkoutPage(workoutLaunch(language: .hebrew, phone: "375x667", ["-uiTestingFirstExercise", "לחיצת רגליים אנכית במכשיר הישן שבחדר הקטן"])) else { return }
        XCTAssertTrue(spokenLabel(page.exerciseName).contains("שבחדר הקטן"), spokenLabel(page.exerciseName))
        typeWeight("102.5", page)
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
        guard let page = openWorkoutPage(workoutLaunch(["-uiTestingSetsDone", "2"])) else { return }
        let first = spokenLabel(page.exerciseName)
        tapDial(page)
        guard waitForKeys(page), require(page.next, in: page.app, "the next exercise") else { return }
        Thread.sleep(forTimeInterval: 0.3)
        shoot("next-01-question")
        XCTAssertEqual(spokenLabel(page.exerciseName), first, "The name belongs to the printed set")
        XCTAssertTrue(spokenLabel(page.next).contains("Wide Grip Lat Pulldown"), spokenLabel(page.next))
        XCTAssertFalse(page.marks.exists)
        answer(page, 1)
        page.startNow.tap()
        XCTAssertTrue(comesTrue { self.spokenLabel(page.exerciseName).contains("Wide Grip Lat Pulldown") }, spokenLabel(page.exerciseName))
        XCTAssertFalse(page.next.exists)
        XCTAssertEqual(page.marks.label, "0 of 3 sets done")
        // Undo goes back over the exercise, rest and all.
        page.undo.tap()
        XCTAssertTrue(comesTrue { self.spokenLabel(page.exerciseName) == first }, spokenLabel(page.exerciseName))
    }

    /// Seventeen sets, one tap each, some answered; then the last question, and Finish.
    @MainActor
    func testOneTapPerSetUntilTheEnd() throws {
        guard let page = openWorkoutPage() else { return }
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
        guard let page = openWorkoutPage(workoutLaunch(["-uiTestingSetsDone", "-1"])) else { return }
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
        guard let page = openWorkoutPage() else { return }
        tapDial(page)
        guard waitForKeys(page) else { return }
        let clock = spokenValue(page.clock), number = reps(page.number)
        page.hideWorkout()
        guard require(page.app.tabBars.firstMatch, in: page.app, "the tabs") else { return }
        page.app.openTab(.plan)
        guard require(page.miniBar, in: page.app, "the mini bar") else { return }
        shoot("mini-bar-rest")
        page.miniBar.tap()
        guard require(page.question, in: page.app, "the same question") else { return }
        XCTAssertEqual(spokenValue(page.clock), clock)

        var again = workoutLaunch(now: "2026-03-15T09:31:00Z")
        again.data = .examplePlan
        again.keepsData = true
        again.extraArguments = []
        let after = WorkoutPage(launchApp(again))
        guard require(after.clock, in: after.app, "the rest after a restart", timeout: Self.launchTimeout) else { return }
        XCTAssertNotEqual(spokenValue(after.clock), clock, "The rest went on")
        XCTAssertEqual(reps(after.number), number)
        XCTAssertTrue(waitForKeys(after), "An unanswered question is there again")

        // Ten minutes later the set waits.
        again.now = "2026-03-15T09:40:00Z"
        let late = WorkoutPage(launchApp(again))
        guard require(late.dial, in: late.app, "the next set", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(late.dial.label.hasPrefix("Done, set 2"), late.dial.label)
        guard require(late.status, in: late.app, "the waiting set") else { return }
        XCTAssertTrue(spokenLabel(late.status).hasPrefix("Waiting 7:"), spokenLabel(late.status))
        Thread.sleep(forTimeInterval: 0.5)
        shoot("waiting")
        late.hideWorkout()
        late.app.openTab(.plan)
        guard require(late.miniBar, in: late.app, "the mini bar") else { return }
        shoot("mini-bar-waiting")
    }

    // MARK: Pictures of every state on every phone

    @MainActor func testPicturesSmallPhone() throws { try pictures("en-light-375", workoutLaunch(phone: "375x667")) }
    @MainActor func testPicturesSmallPhoneHebrewDark() throws { try pictures("he-dark-375", workoutLaunch(language: .hebrew, appearance: .dark, phone: "375x667", ["-uiTestingDay", "3"])) }
    @MainActor func testPicturesBlue() throws { try pictures("en-light-402-blue", workoutLaunch(["-uiTestingDay", "2"])) }
    @MainActor func testPicturesYellowHebrew() throws { try pictures("he-light-402-yellow", workoutLaunch(language: .hebrew, ["-uiTestingDay", "3"])) }
    @MainActor func testPicturesGreenDark() throws { try pictures("en-dark-402-green", workoutLaunch(appearance: .dark, ["-uiTestingDay", "4"])) }
    @MainActor func testPicturesLargePhone() throws { try pictures("en-light-440", workoutLaunch(phone: "440x956")) }
    @MainActor func testPicturesLargePhoneHebrewDark() throws { try pictures("he-dark-440", workoutLaunch(language: .hebrew, appearance: .dark, phone: "440x956", ["-uiTestingDay", "2"])) }
    @MainActor func testPicturesLargestText() throws { try pictures("en-light-375-text", workoutLaunch(textSize: .accessibilityXXXL, phone: "375x667")) }
    @MainActor func testPicturesLargestTextHebrew() throws { try pictures("he-dark-402-text", workoutLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL)) }

    @MainActor func testPicturesOfARestThatRuns() throws { try rest("rest-light-375-red", workoutLaunch(phone: "375x667")) }
    @MainActor func testPicturesOfARestThatRunsYellow() throws { try rest("rest-light-402-yellow", workoutLaunch(["-uiTestingDay", "3"])) }

    /// The question, the answer, the window and the rest before another exercise when a third and when two thirds of the rest
    /// are over: the colour stands in the middle of the words then.
    @MainActor
    private func rest(_ name: String, _ launch: UITestLaunch) throws {
        for (done, what) in [(0, "same"), (2, "next")] {
            var first = launch
            if done > 0 { first.extraArguments += ["-uiTestingSetsDone", "\(done)"] }
            guard let page = openWorkoutPage(first) else { return }
            tapDial(page)
            guard waitForKeys(page) else { return }
            let phone = launch.extraArguments.firstIndex(of: "-uiTestingPhone").map { ["-uiTestingPhone", launch.extraArguments[$0 + 1]] }
            for (part, now) in [("35", "2026-03-15T09:30:52Z"), ("65", "2026-03-15T09:31:37Z")] {
                var later = launch
                later.now = now
                later.data = .examplePlan
                later.keepsData = true
                later.extraArguments = phone ?? []
                let after = WorkoutPage(launchApp(later))
                guard require(after.clock, in: after.app, "the rest", timeout: Self.launchTimeout), waitForKeys(after) else { return }
                Thread.sleep(forTimeInterval: 1)
                shoot("\(name)-\(what)-\(part)-1-question")
                after.clock.tap()
                guard require(after.restTime(120), in: after.app, "the window of the rest") else { return }
                Thread.sleep(forTimeInterval: 0.5)
                shoot("\(name)-\(what)-\(part)-2-window")
                guard part == "65" else { continue }
                after.clock.tap()
                XCTAssertTrue(after.restTime(120).waitForNonExistence(timeout: 3))
                Thread.sleep(forTimeInterval: 0.5)
                answer(after, 2)
                Thread.sleep(forTimeInterval: 0.5)
                shoot("\(name)-\(what)-\(part)-3-answered")
            }
        }
    }

    /// Lifting, question, answer, the window of the rest; the rest before another exercise; the end.
    @MainActor
    private func pictures(_ name: String, _ launch: UITestLaunch) throws {
        guard let page = openWorkoutPage(launch) else { return }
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
        guard let before = openWorkoutPage(next) else { return }
        shoot("\(name)-6-third-set")
        tapDial(before)
        guard waitForKeys(before) else { return }
        shoot("\(name)-7-next-exercise")

        var end = launch
        end.extraArguments += ["-uiTestingSetsDone", "-1"]
        guard let last = openWorkoutPage(end) else { return }
        tapDial(last)
        guard require(last.summary, in: last.app, "the end") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        shoot("\(name)-8-end")
        XCTAssertTrue(last.finish.isHittable)
    }

    @MainActor
    private func shoot(_ name: String) { attachReducedScreenshot(named: "workout-\(name)") }
}
