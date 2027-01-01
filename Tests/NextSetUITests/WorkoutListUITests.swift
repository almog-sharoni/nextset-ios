import XCTest

/// The one sheet of the workout: the list of exercises and its pages, and "How it works".
final class WorkoutListUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Fault 1: a swap after the list was closed did nothing

    // Ten swaps in one run, each right after the list closed; the run five times, each in a fresh app.
    @MainActor func testSwapTenTimesRun1() throws { try swapTenTimes() }
    @MainActor func testSwapTenTimesRun2() throws { try swapTenTimes() }
    @MainActor func testSwapTenTimesRun3() throws { try swapTenTimes() }
    @MainActor func testSwapTenTimesRun4() throws { try swapTenTimes() }
    @MainActor func testSwapTenTimesRun5() throws { try swapTenTimes() }

    @MainActor
    private func swapTenTimes() throws {
        guard let (app, page) = openWorkout() else { return }
        for number in 1...10 {
            let before = page.exerciseName.label
            XCTAssertTrue(page.openList(), "list, swap \(number)")
            page.rowMore(1).tap()
            let swap = page.rowAction(.swap)
            guard require(swap, in: app, "Swap in the menu, swap \(number)") else { return }
            swap.tap()
            let other = page.swap(1)
            guard require(other, in: app, "another exercise, swap \(number)") else { return }
            other.tap()
            XCTAssertTrue(page.waitForListToClose(), "the sheet closes after swap \(number)")
            let changed = NSPredicate(format: "label != %@", before)
            let result = XCTWaiter.wait(for: [expectation(for: changed, evaluatedWith: page.exerciseName)], timeout: 5)
            XCTAssertEqual(result, .completed, "swap \(number) did nothing: still \(before)")
        }
    }

    // MARK: Fault 2: Undo in the list went away by itself

    @MainActor
    func testUndoStaysWhileTheListIsOpen() throws {
        guard let (app, page) = openWorkout() else { return }
        XCTAssertTrue(page.openList())
        let second = page.row(2).label
        page.rowMore(2).tap()
        let leaveOut = page.rowAction(.leaveOut)
        guard require(leaveOut, in: app, "Leave out in the menu") else { return }
        leaveOut.tap()
        guard require(page.undoToastButton, in: app, "Undo") else { return }
        XCTAssertNotEqual(page.row(2).label, second)
        // Longer than an Undo message stays anywhere else.
        Thread.sleep(forTimeInterval: 8)
        attachReducedScreenshot(named: "list-undo-after-8-seconds")
        let undo = try XCTUnwrap(page.hittableUndo, "Undo is still there")
        undo.tap()
        let back = NSPredicate(format: "label == %@", second)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: back, evaluatedWith: page.row(2))], timeout: 5), .completed)
    }

    // MARK: The list and its pages

    @MainActor
    func testPagesInEnglish() throws {
        try pages(UITestLaunch(language: .english, data: .openWorkout))
    }

    @MainActor
    func testPagesInHebrewDark() throws {
        try pages(UITestLaunch(language: .hebrew, appearance: .dark, data: .openWorkout))
    }

    @MainActor
    private func pages(_ launch: UITestLaunch) throws {
        guard let (app, page) = openWorkout(launch) else { return }
        let prefix = "list-\(launch.tag)"
        XCTAssertTrue(page.openList())
        shot("\(prefix)-1-list")

        page.rowMore(1).tap()
        guard require(page.rowAction(.swap), in: app, "menu of a row") else { return }
        shot("\(prefix)-2-menu")
        page.rowAction(.swap).tap()
        guard require(page.swap(1), in: app, "swap page") else { return }
        shot("\(prefix)-3-swap")
        page.swapAll.tap()
        guard require(app.element("exercisePicker.create"), in: app, "all exercises") else { return }
        shot("\(prefix)-4-all-exercises")
        page.back.tap()
        guard require(page.swap(1), in: app, "swap page again") else { return }
        page.back.tap()

        guard require(page.rowMore(1), in: app, "the list again") else { return }
        page.rowMore(1).tap()
        page.rowAction(.note).tap()
        guard require(page.seat, in: app, "note page") else { return }
        page.seat.tap()
        page.seat.typeText("4")
        shot("\(prefix)-5-note")
        page.notesDone.tap()

        guard require(page.rowMore(1), in: app, "the list again") else { return }
        // "Shown every time you do this exercise."
        let seat = launch.language.isRightToLeft ? "מושב 4" : "Seat 4"
        let named = NSPredicate(format: "label CONTAINS %@", seat)
        XCTAssertEqual(
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: named, object: page.row(1))], timeout: 10), .completed,
            "the seat in the row"
        )
        page.rowMore(1).tap()
        page.rowAction(.howTo).tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "how to do it") else { return }
        shot("\(prefix)-6-how-to")
        page.back.tap()

        guard require(page.rowMore(1), in: app, "the list again") else { return }
        XCTAssertTrue(app.scrollUp(to: page.discard), "the end of the list")
        shot("\(prefix)-7-end-of-list")
        page.addCardio.tap()
        guard require(page.cardio(.save), in: app, "walk or run") else { return }
        shot("\(prefix)-8-walk")
        page.back.tap()

        XCTAssertTrue(app.scrollUp(to: page.end))
        page.end.tap()
        guard require(page.endMessage, in: app, "end page") else { return }
        shot("\(prefix)-9-end")
        page.endKeepGoing.tap()
        XCTAssertTrue(page.waitForListToClose(), "Keep going closes the sheet")

        // Hidden from the list: no sheet stays behind, and the workout comes back.
        XCTAssertTrue(page.openList())
        page.hide.tap()
        let resume = app.buttons["today.resume"].firstMatch
        guard require(resume, in: app, "Today with the open workout") else { return }
        shot("\(prefix)-10-hidden")
        XCTAssertFalse(page.list.exists)
        resume.tap()
        guard require(page.screen, in: app, "the workout again") else { return }
        XCTAssertFalse(page.list.exists)
    }

    /// A finished exercise opens "Change a set"; back keeps the change.
    @MainActor
    func testChangeASetFromTheList() throws {
        // With a history every set has its weight.
        let launch = UITestLaunch(language: .english, data: .history, extraArguments: ["-uiTestingOpenWorkout"])
        guard let (app, page) = openWorkout(launch) else { return }
        let first = page.exerciseName.label
        var sets = 0
        while page.exerciseName.label == first, sets < 6 {
            tapDial(page)
            sets += 1
            answer(page, 2)
            goOn(page)
        }
        XCTAssertNotEqual(page.exerciseName.label, first, "the first exercise is done")
        XCTAssertTrue(page.openList())
        let row = page.row(1).label
        shot("change-set-1-list-with-a-done-exercise")
        page.row(1).tap()
        guard require(page.changeSet(.save), in: app, "Change a set") else { return }
        shot("change-set-2-page")
        let weight = page.changeSetWeight.value as? String
        page.changeSetMoreWeight.tap()
        XCTAssertNotEqual(page.changeSetWeight.value as? String, weight)
        page.changeSetChip(1).tap()
        guard require(page.changeSet(.save), in: app, "the first set") else { return }
        let reps = page.changeSetReps.value as? String
        page.changeSetLessReps.tap()
        XCTAssertNotEqual(page.changeSetReps.value as? String, reps)
        shot("change-set-3-first-set-changed")
        page.back.tap()
        guard require(page.row(1), in: app, "the list again") else { return }
        XCTAssertNotEqual(page.row(1).label, row, "Back keeps the change")
        shot("change-set-4-list-after")

        // "Done" goes back to the list too.
        page.row(1).tap()
        guard require(page.changeSet(.save), in: app, "Change a set again") else { return }
        page.changeSet(.save).tap()
        XCTAssertTrue(page.changeSet(.save).waitForNonExistence(timeout: 5))
        XCTAssertTrue(page.row(1).exists)
    }

    @MainActor
    func testDiscardFromTheListLeavesNothingBehind() throws {
        guard let (app, page) = openWorkout() else { return }
        XCTAssertTrue(page.openList())
        XCTAssertTrue(app.scrollUp(to: page.discard), "Discard can be reached")
        page.discard.tap()
        let confirm = app.alerts.buttons["Discard workout"].firstMatch
        guard require(confirm, in: app, "the question") else { return }
        confirm.tap()
        guard require(app.element("screen.today"), in: app, "Today") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        shot("list-discarded")
        // The app takes taps.
        XCTAssertTrue(app.openTab(.plan))
    }

    // MARK: How it works

    @MainActor
    func testHowItWorksInEnglish() throws {
        howItWorks(UITestLaunch(language: .english))
    }

    @MainActor
    func testHowItWorksInHebrewDark() throws {
        howItWorks(UITestLaunch(language: .hebrew, appearance: .dark))
    }

    @MainActor
    private func howItWorks(_ launch: UITestLaunch) {
        let app = launchApp(launch)
        guard require(app.element("screen.today"), in: app, "Today", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openScreen(.settings))
        let row = app.element("open.howItWorks")
        XCTAssertTrue(app.scrollUp(to: row), "How it works can be reached")
        shot("how-\(launch.tag)-1-settings")
        row.tap()
        let page = WorkoutPage(app)
        guard require(page.showHintsAgain, in: app, "How it works") else { return }
        shot("how-\(launch.tag)-2-page")
        XCTAssertTrue(app.scrollUp(to: page.showHintsAgain))
        page.showHintsAgain.tap()
        XCTAssertTrue(app.element("howItWorks.shownAgain").waitForExistence(timeout: 5))
        shot("how-\(launch.tag)-3-shown-again")
    }

    // MARK: Helpers

    @MainActor
    private func openWorkout(_ launch: UITestLaunch = UITestLaunch(language: .english, data: .openWorkout)) -> (XCUIApplication, WorkoutPage)? {
        let app = launchApp(launch)
        let page = WorkoutPage(app)
        guard require(page.screen, in: app, "open workout", timeout: Self.launchTimeout) else { return nil }
        Thread.sleep(forTimeInterval: 1)
        return (app, page)
    }

    @MainActor
    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        attachReducedScreenshot(named: name)
    }
}
