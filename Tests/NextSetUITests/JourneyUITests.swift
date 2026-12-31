import XCTest

/// Walks through several features in one launch: what no feature's own test covers, because it needs
/// the screens of more than one of them.
///
/// The clock is frozen on Sunday 15 March 2026: with the seeded history Upper A is due.
final class JourneyUITests: XCTestCase {
    /// Sunday 15 March 2026, 09:30 UTC: Upper A is due.
    private static let dueDay = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// The link of the "start workout" shortcut starts the due workout; one set is logged; the rest
    /// goes with the finished workout; Today, History and Progress show the result; the link
    /// starts no second workout on the same day.
    @MainActor
    func testStartLinkToFinishedWorkoutInEnglish() throws {
        try journey(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.dueDay))
    }

    /// The same way through the app in Hebrew and dark mode.
    @MainActor
    func testStartLinkToFinishedWorkoutInHebrew() throws {
        try journey(UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.dueDay))
    }

    @MainActor
    private func journey(_ launch: UITestLaunch) throws {
        let prefix = "journey-\(launch.tag)"
        let app = launchApp(launch)
        guard require(app.element("screen.today"), in: app, "Today screen", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "probe: \(app.probe())")
        let link = try XCTUnwrap(URL(string: "nextset://today/start"))

        // The link starts the workout that is due.
        app.open(link)
        guard require(app.element("screen.workout"), in: app, "workout after the link") else { return }
        let logButton = app.buttons["workout.main"].firstMatch
        guard require(logButton, in: app, "round button") else { return }
        Thread.sleep(forTimeInterval: 1)
        logButton.tap()
        guard require(app.element("workout.rest"), in: app, "rest after the first set") else { return }
        let answer = app.buttons["answer.2"].firstMatch
        guard require(answer, in: app, "question after the first set") else { return }
        Thread.sleep(forTimeInterval: 0.4)
        answer.tap()
        attachReducedScreenshot(named: "\(prefix)-1-set-done")

        // End it with one set.
        app.buttons["workout.menu"].firstMatch.tap()
        let end = app.buttons["workout.menu.end"].firstMatch
        guard require(end, in: app, "menu of the workout") else { return }
        end.tap()
        guard require(app.buttons["end.save"].firstMatch, in: app, "end with open sets") else { return }
        attachReducedScreenshot(named: "\(prefix)-2-end")
        app.buttons["end.save"].firstMatch.tap()
        guard require(app.element("screen.finished"), in: app, "the end of the workout") else { return }
        app.buttons["finished.done"].firstMatch.tap()

        // Today: done, nothing to start or resume, no timer left.
        guard require(app.element("screen.today"), in: app, "Today after the workout") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["workouts"], "25", "One more workout is stored: \(app.probe())")
        XCTAssertTrue(app.buttons["today.startWorkout"].firstMatch.waitForNonExistence(timeout: 5), "Today's workout is done")
        XCTAssertFalse(app.buttons["today.resume"].firstMatch.exists)
        XCTAssertFalse(app.buttons["workout.miniBar"].firstMatch.exists)
        attachReducedScreenshot(named: "\(prefix)-3-today-done")

        // The link again: nothing is due any more, no second workout. Opening a URL launches the app
        // again, so this launch has to keep the data of the one before.
        var again = launch
        again.keepsData = true
        app.launchArguments = again.arguments
        app.open(link)
        XCTAssertTrue(app.element("screen.today").waitForExistence(timeout: 10))
        XCTAssertFalse(app.element("screen.workout").waitForExistence(timeout: 3), "Nothing is due: nothing starts")
        XCTAssertEqual(app.probe()["workouts"], "25", "probe: \(app.probe())")

        // History: the workout is on top and opens with its set; its exercise opens the progress screen.
        XCTAssertTrue(app.openScreen(.history))
        let newest = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history.workout.'")).firstMatch
        guard require(newest, in: app, "newest workout in the history") else { return }
        attachReducedScreenshot(named: "\(prefix)-4-history")
        newest.tap()
        guard require(app.element("screen.workoutDetail"), in: app, "detail of the new workout") else { return }
        attachReducedScreenshot(named: "\(prefix)-5-workout-detail")
        let exercise = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'workoutDetail.exercise.'")).firstMatch
        guard require(exercise, in: app, "exercise of the new workout") else { return }
        exercise.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "progress of the exercise") else { return }
        attachReducedScreenshot(named: "\(prefix)-6-exercise-detail")

        // Progress: the list knows the exercise too.
        XCTAssertTrue(app.openTab(.progress))
        let progressRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
        if !progressRow.waitForExistence(timeout: 5) {
            app.swipeUp()
        }
        guard require(progressRow, in: app, "an exercise in Progress") else { return }
        attachReducedScreenshot(named: "\(prefix)-7-progress")
    }
}
