import XCTest

/// Attempts to break the workout screen with a finger. A test that fails here shows a fault. Branch for diagnosis only.
final class WorkoutBreakerUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    /// The number of the dial is moved, the workout is hidden and opened again.
    @MainActor
    func testTheDialAfterHideWorkout() throws {
        guard let page = openWorkoutPage() else { return }
        let planned = reps(page.dial)
        slide(page.dial, from: 0, by: 130)
        Thread.sleep(forTimeInterval: 1)
        let moved = reps(page.dial)
        XCTAssertNotEqual(moved, planned, "the slide moved the number")
        attachScreenshot(named: "breaker-hide-1-moved")
        page.hideWorkout()
        guard require(page.resume, in: page.app, "Today") else { return }
        page.resume.tap()
        guard require(page.dial, in: page.app, "the workout again") else { return }
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot(named: "breaker-hide-2-back")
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
        attachScreenshot(named: "breaker-answer-1-change")
        page.changeSet(.notDone).tap()
        Thread.sleep(forTimeInterval: 1)
        attachScreenshot(named: "breaker-answer-2-not-done")
        if page.closeSheet.exists { page.closeSheet.tap() }
        guard require(page.dial, in: page.app, "set 1 is open again") else { return }
        Thread.sleep(forTimeInterval: 1)
        tapDial(page)
        guard waitForKeys(page) else { return }
        attachScreenshot(named: "breaker-answer-3-question-again")
        print("BREAKER key 2 selected:", page.answer(2).isSelected, "key 1 selected:", page.answer(1).isSelected)
        page.answer(2).tap()
        let went = page.question.waitForNonExistence(timeout: 3)
        attachScreenshot(named: "breaker-answer-4-after-key-2")
        XCTAssertTrue(went, "the key 2 answers the question")
    }
}
