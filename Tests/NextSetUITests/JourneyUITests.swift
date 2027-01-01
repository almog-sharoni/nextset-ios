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

    /// A new user: the first start, the example plan, all seven exercises with 17 sets, the end, Today and Progress.
    @MainActor
    func testFirstStartToProgressInEnglish() throws {
        try firstWorkout(UITestLaunch(language: .english, appearance: .light, data: .onboarding, now: Self.dueDay))
    }

    @MainActor
    func testFirstStartToProgressInHebrew() throws {
        try firstWorkout(UITestLaunch(language: .hebrew, appearance: .dark, data: .onboarding, now: Self.dueDay))
    }

    @MainActor
    private func firstWorkout(_ launch: UITestLaunch) throws {
        let prefix = "journey-first-\(launch.tag)"
        let isEnglish = launch.language.code == "en"
        let app = launchApp(launch)
        guard require(app.element("onboarding.welcome"), in: app, "first start", timeout: Self.launchTimeout) else { return }
        app.buttons["onboarding.unit.kg"].firstMatch.tap()
        app.buttons["onboarding.start"].firstMatch.tap()

        // Today: the first workout, and no dot on the gear.
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start") else { return }
        XCTAssertEqual(app.element("open.settings").value as? String ?? "", "", "No reminder of a copy for a new user")
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "\(prefix)-1-today")
        start.tap()
        let main = app.buttons["workout.main"].firstMatch
        guard require(main, in: app, "round button") else { return }
        Thread.sleep(forTimeInterval: 1)
        attachReducedScreenshot(named: "\(prefix)-2-ready")

        // One tap per set. The first set of an exercise asks for the weight.
        let askForWeight = isEnglish ? "Weight?" : "משקל?"
        var weights = 0, sets = 0
        var names: Set<String> = []
        let page = WorkoutPage(app)
        while !app.element("workout.allDone").exists, !page.summary.exists, sets < 30 {
            names.insert(app.element("workout.exerciseName").label)
            if main.label == askForWeight {
                main.tap()
                let field = app.textFields["typing.weight"].firstMatch
                guard require(field, in: app, "keypad") else { return }
                weights += 1
                field.typeText("\(20 + 5 * weights)")
                // The field takes the keyboard when it appears; what came before that is typed again.
                if (field.value as? String)?.contains("\(20 + 5 * weights)") != true { field.typeText("\(20 + 5 * weights)") }
                app.buttons["typing.done"].firstMatch.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 0.4)
            }
            let before = main.label
            main.tap()
            sets += 1
            let answer = app.buttons["answer.2"].firstMatch
            guard require(answer, in: app, "question after set \(sets)", timeout: 8) else { return }
            Thread.sleep(forTimeInterval: 0.4)
            answer.tap()
            let deadline = Date().addingTimeInterval(5)
            while main.label == before, Date() < deadline { Thread.sleep(forTimeInterval: 0.15) }
            XCTAssertNotEqual(main.label, before, "after set \(sets)")
            // The next exercise slides in; the button is locked for a moment against a second tap.
            Thread.sleep(forTimeInterval: 1)
            if sets == 1 { attachReducedScreenshot(named: "\(prefix)-3-first-set") }
        }
        XCTAssertEqual(sets, 17)
        XCTAssertEqual(names.count, 7, "\(names)")
        attachReducedScreenshot(named: "\(prefix)-4-all-done")
        // The button at the end of all sets.
        (page.finish.exists ? page.finish : main).tap()
        guard require(app.element("screen.finished"), in: app, "the end") else { return }
        XCTAssertTrue(app.element("finished.summary").label.contains("17"), app.element("finished.summary").label)
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "\(prefix)-5-finished")
        app.buttons["finished.done"].firstMatch.tap()

        // Today: done.
        guard require(app.element("screen.today"), in: app, "Today after the workout") else { return }
        XCTAssertTrue(app.waitForProbe("workouts", "1"), "probe: \(app.probe())")
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        XCTAssertTrue(start.waitForNonExistence(timeout: 5), "Today's workout is done")
        XCTAssertFalse(app.buttons["today.resume"].firstMatch.exists)
        attachReducedScreenshot(named: "\(prefix)-6-today-done")

        // Progress: says that there is one workout, and lists its exercises.
        XCTAssertTrue(app.openTab(.progress))
        guard require(app.element("progress.headline"), in: app, "Progress") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "\(prefix)-7-progress")
        let all = app.element("progress.allExercises")
        XCTAssertTrue(app.scrollUp(to: all), "All exercises can be reached")
        all.tap()
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
        guard require(row, in: app, "the exercises that were done") else { return }
        attachReducedScreenshot(named: "\(prefix)-8-all-exercises")
        row.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "the exercise") else { return }
        attachReducedScreenshot(named: "\(prefix)-9-exercise")

        // Closed and opened again: the workout is still there.
        var again = launch
        again.keepsData = true
        let relaunched = launchApp(again)
        guard require(relaunched.element("screen.today"), in: relaunched, "Today after a relaunch", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(relaunched.probe()["workouts"], "1", "probe: \(relaunched.probe())")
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
        let page = WorkoutPage(app)
        XCTAssertTrue(page.openList(), "the list")
        XCTAssertTrue(app.scrollUp(to: page.end), "End workout can be reached")
        page.end.tap()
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
        let all = app.element("progress.allExercises")
        XCTAssertTrue(app.scrollUp(to: all), "All exercises can be reached")
        attachReducedScreenshot(named: "\(prefix)-7-progress")
        all.tap()
        let progressRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
        guard require(progressRow, in: app, "an exercise in Progress") else { return }
        attachReducedScreenshot(named: "\(prefix)-8-all-exercises")
    }
}
