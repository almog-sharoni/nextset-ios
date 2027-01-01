import XCTest

/// The Progress tab (docs/DESIGN.md 6.3): the headline with the body map and four rows, all exercises, one exercise
/// with its chart and its results.
final class ProgressUITests: XCTestCase {
    /// Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    @MainActor
    private func openProgress(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        if launch.now == nil {
            launch.now = Self.frozenNow
        }
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openTab(.progress))
        guard require(app.element("progress.headline"), in: app, "headline of Progress") else { return nil }
        return app
    }

    @MainActor
    private func exerciseRows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'"))
    }

    @MainActor
    private func bring(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        if element.waitForExistence(timeout: 3), element.isHittable { return true }
        app.scrollUp(to: element, maxSwipes: 12)
        return require(element, in: app, what)
    }

    @MainActor
    private func openAllExercises(_ app: XCUIApplication) -> Bool {
        let row = app.element("progress.allExercises")
        guard bring(row, in: app, "All exercises") else { return false }
        row.tap()
        return require(exerciseRows(in: app).firstMatch, in: app, "exercise rows")
    }

    /// All exercises, then the first one: the one done most recently.
    @MainActor
    private func openFirstExercise(_ app: XCUIApplication) -> Bool {
        guard openAllExercises(app) else { return false }
        exerciseRows(in: app).firstMatch.tap()
        return require(app.element("screen.exerciseDetail"), in: app, "one exercise")
    }

    @MainActor
    private func goBack(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    // MARK: Overview, all exercises, one exercise

    @MainActor
    func testOverviewListAndExerciseInEnglish() throws {
        guard let app = openProgress(UITestLaunch(language: .english, data: .history)) else { return }
        let headline = app.element("progress.headline").label
        XCTAssertTrue(["You’re getting stronger", "Some lifts are going up", "You’re holding steady"].contains(headline), headline)
        XCTAssertTrue(app.element("progress.sentence").label.contains("exercises went up in 8 weeks."))
        XCTAssertTrue(app.element("bodyNumbers").exists, "The body map")
        XCTAssertEqual(app.element("progress.map").label, "Your sets in the last 7 days")
        attachReducedScreenshot(named: "progress-en-light-overview")

        // The plus menu.
        app.element("progress.add").tap()
        XCTAssertTrue(app.buttons["Weigh in"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Add a walk or run"].firstMatch.exists)
        attachReducedScreenshot(named: "progress-en-light-add-menu")
        app.buttons["Weigh in"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet") else { return }
        app.buttons["sheet.close"].firstMatch.tap()

        // The rows lead to the past workouts and to the body weight.
        let history = app.element("open.history")
        guard bring(history, in: app, "workouts row") else { return }
        attachReducedScreenshot(named: "progress-en-light-overview-rows")
        history.tap()
        XCTAssertTrue(app.element("history.count").waitForExistence(timeout: 8))
        goBack(app)
        let body = app.element("open.body")
        guard bring(body, in: app, "weight row") else { return }
        body.tap()
        XCTAssertTrue(app.element("screen.body").waitForExistence(timeout: 8))
        goBack(app)

        // All exercises: the last done first, a filter and a search.
        guard openAllExercises(app) else { return }
        XCTAssertGreaterThanOrEqual(exerciseRows(in: app).firstMatch.frame.height, 44)
        XCTAssertTrue(exerciseRows(in: app).firstMatch.label.contains("kg"), exerciseRows(in: app).firstMatch.label)
        attachReducedScreenshot(named: "progress-en-light-all-exercises")
        let count = exerciseRows(in: app).count
        app.buttons["progress.filter.chest"].firstMatch.tap()
        XCTAssertLessThan(exerciseRows(in: app).count, count)
        app.buttons["progress.filter.all"].firstMatch.tap()
        let search = app.textFields["allExercises.search"].firstMatch
        search.tap()
        search.typeText("zzzz")
        XCTAssertTrue(app.element("progress.noResults").waitForExistence(timeout: 5))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "\n")

        // One exercise: what has changed, the chart, the last results.
        guard require(exerciseRows(in: app).firstMatch, in: app, "rows again") else { return }
        exerciseRows(in: app).firstMatch.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "one exercise") else { return }
        XCTAssertFalse(app.element("exerciseDetail.empty").exists)
        XCTAssertFalse(app.element("exerciseDetail.name").label.isEmpty)
        XCTAssertFalse(app.element("exerciseDetail.change").label.isEmpty)
        XCTAssertTrue(app.element("exerciseDetail.chart").exists)
        attachReducedScreenshot(named: "progress-en-light-exercise")

        let results = app.element("exerciseDetail.results")
        guard bring(results, in: app, "All results") else { return }
        results.tap()
        guard require(app.element("screen.exerciseResults"), in: app, "results") else { return }
        XCTAssertTrue(app.element("results.value").exists)
        XCTAssertTrue(app.element("results.chart").exists)
        XCTAssertTrue(app.element("results.unit").label.hasSuffix("your best"), app.element("results.unit").label)
        attachReducedScreenshot(named: "progress-en-light-results")
        shootTabs(app, tag: "en-light")
        let heaviest = app.element("results.best.heaviest")
        guard bring(heaviest, in: app, "heaviest set") else { return }
        XCTAssertFalse(app.element("results.best.single").exists, "An estimate is not among what was lifted")
        let session = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'results.session.'")).firstMatch
        guard bring(session, in: app, "a workout of the results") else { return }
        attachReducedScreenshot(named: "progress-en-light-results-end")
        session.tap()
        XCTAssertTrue(app.element("screen.workoutDetail").waitForExistence(timeout: 8))
    }

    /// The results of a machine that helps: the words say "of help", and less is better (drawing 33b).
    @MainActor
    func testResultsOfHelp() throws {
        var launch = UITestLaunch(language: .english, data: .history)
        launch.extraArguments = ["-uiTestingFirstExercise", "help"]
        guard let app = openProgress(launch), openAllExercises(app) else { return }
        let row = exerciseRows(in: app).matching(NSPredicate(format: "label BEGINSWITH 'Chest Press Machine'")).firstMatch
        guard bring(row, in: app, "the exercise with help") else { return }
        row.tap()
        guard bring(app.element("exerciseDetail.results"), in: app, "All results") else { return }
        app.element("exerciseDetail.results").tap()
        guard require(app.element("screen.exerciseResults"), in: app, "results") else { return }
        attachReducedScreenshot(named: "progress-en-light-results-help")
        guard bring(app.element("results.best.heaviest"), in: app, "least help") else { return }
        let best = app.element("results.best.heaviest").label.components(separatedBy: .whitespaces).joined(separator: " ")
        XCTAssertTrue(best.contains("Least help") && best.contains("of help"), best)
    }

    // MARK: Chart selection

    /// Holding and dragging over the chart names the workout under the finger.
    @MainActor
    func testHoldAndDragSelectsASession() throws {
        guard let app = openProgress(UITestLaunch(language: .english, data: .history)) else { return }
        guard openFirstExercise(app) else { return }
        let chart = app.element("exerciseDetail.chart")
        guard bring(chart, in: app, "chart") else { return }
        let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5))
        start.press(forDuration: 0.6, thenDragTo: end)
        let callout = app.element("exerciseDetail.chart.callout")
        guard require(callout, in: app, "callout of the chart") else { return }
        XCTAssertTrue(callout.label.contains("kg"), callout.label)
        attachReducedScreenshot(named: "progress-en-light-selection")
    }

    // MARK: Empty and thin data

    @MainActor
    func testEmptyStateWithoutHistory() throws {
        guard let app = openProgress(UITestLaunch(language: .english)) else { return }
        XCTAssertEqual(app.element("progress.headline").label, "It starts with one workout")
        XCTAssertFalse(app.element("bodyNumbers").exists)
        attachReducedScreenshot(named: "progress-en-light-empty")
        app.element("progress.today").tap()
        XCTAssertTrue(app.tabButton(.today).isSelected)

        guard let hebrew = openProgress(UITestLaunch(language: .hebrew, appearance: .dark)) else { return }
        XCTAssertTrue(hasHebrewLetters(hebrew.element("progress.headline").label))
        attachReducedScreenshot(named: "progress-he-dark-empty")
    }

    // MARK: Hebrew, dark

    @MainActor
    func testScreensInHebrewDark() throws {
        guard let app = openProgress(UITestLaunch(language: .hebrew, appearance: .dark, data: .history)) else { return }
        XCTAssertTrue(hasHebrewLetters(app.element("progress.headline").label))
        XCTAssertTrue(hasHebrewLetters(app.element("progress.sentence").label))
        attachReducedScreenshot(named: "progress-he-dark-overview")
        guard openFirstExercise(app) else { return }
        attachReducedScreenshot(named: "progress-he-dark-exercise")
        let results = app.element("exerciseDetail.results")
        guard bring(results, in: app, "All results") else { return }
        results.tap()
        guard require(app.element("screen.exerciseResults"), in: app, "results") else { return }
        attachReducedScreenshot(named: "progress-he-dark-results")
        shootTabs(app, tag: "he-dark")
        goBack(app)
        goBack(app)
        attachReducedScreenshot(named: "progress-he-dark-all-exercises")
    }

    // MARK: Largest text

    @MainActor
    func testScreensAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .history)
        guard let app = openProgress(launch) else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-overview")
        let history = app.element("open.history")
        guard bring(history, in: app, "workouts row") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-rows")
        guard openAllExercises(app) else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-all-exercises")
        exerciseRows(in: app).firstMatch.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "one exercise") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-exercise")
        let results = app.element("exerciseDetail.results")
        guard bring(results, in: app, "All results") else { return }
        results.tap()
        guard require(app.element("screen.exerciseResults"), in: app, "results") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-results")
        shootTabs(app, tag: "en-light-ax")
    }

    @MainActor
    func testScreensInHebrewAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .history)
        guard let app = openProgress(launch) else { return }
        attachReducedScreenshot(named: "progress-he-light-ax-overview")
        guard openAllExercises(app) else { return }
        attachReducedScreenshot(named: "progress-he-light-ax-all-exercises")
        exerciseRows(in: app).firstMatch.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "one exercise") else { return }
        attachReducedScreenshot(named: "progress-he-light-ax-exercise")
        let results = app.element("exerciseDetail.results")
        guard bring(results, in: app, "All results") else { return }
        results.tap()
        guard require(app.element("screen.exerciseResults"), in: app, "results") else { return }
        attachReducedScreenshot(named: "progress-he-light-ax-results")
        shootTabs(app, tag: "he-light-ax")
    }

    /// The other two tabs of the results; back on the first one afterwards.
    @MainActor
    private func shootTabs(_ app: XCUIApplication, tag: String) {
        let single = app.buttons["results.metric.estimatedOneRepMax"].firstMatch
        guard require(single, in: app, "tab One rep") else { return }
        single.tap()
        XCTAssertTrue(app.element("results.calculated").waitForExistence(timeout: 5))
        attachReducedScreenshot(named: "progress-\(tag)-results-one-rep")
        app.buttons["results.metric.volume"].firstMatch.tap()
        XCTAssertFalse(app.element("results.calculated").exists)
        attachReducedScreenshot(named: "progress-\(tag)-results-total")
        app.buttons["results.metric.topWeight"].firstMatch.tap()
    }

    // MARK: Little data

    /// One workout of one set: "A good start", and the map names only the part that has sets.
    @MainActor
    private func shootThinData(_ launch: UITestLaunch) {
        // The workout is done at the default size: at the largest one its menu is longer than the screen.
        var workout = launch
        workout.now = Self.frozenNow
        workout.textSize = nil
        var app = launchApp(workout)
        guard require(app.element("screen.workout"), in: app, "open workout", timeout: Self.launchTimeout) else { return }
        let main = app.buttons["workout.main"].firstMatch
        guard require(main, in: app, "round button") else { return }
        Thread.sleep(forTimeInterval: 1)
        // The first set of an exercise asks for the weight.
        main.tap()
        let field = app.textFields["typing.weight"].firstMatch
        guard require(field, in: app, "keypad") else { return }
        field.typeText("25")
        // The field takes the keyboard when it appears; what came before that is typed again.
        if (field.value as? String)?.contains("25") != true { field.typeText("25") }
        app.buttons["typing.done"].firstMatch.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.4)
        main.tap()
        guard require(app.element("workout.rest"), in: app, "rest after the first set") else { return }
        let answer = app.buttons["answer.2"].firstMatch
        if answer.waitForExistence(timeout: 5) {
            Thread.sleep(forTimeInterval: 0.4)
            answer.tap()
        }
        app.buttons["workout.menu"].firstMatch.tap()
        let end = app.buttons["workout.menu.end"].firstMatch
        guard require(end, in: app, "menu of the workout") else { return }
        end.tap()
        guard require(app.buttons["end.save"].firstMatch, in: app, "end with open sets") else { return }
        app.buttons["end.save"].firstMatch.tap()
        guard require(app.element("screen.finished"), in: app, "the end of the workout") else { return }
        app.buttons["finished.done"].firstMatch.tap()
        guard require(app.element("screen.today"), in: app, "Today after the workout") else { return }
        if launch.textSize != nil {
            var large = launch
            large.now = Self.frozenNow
            large.data = .examplePlan
            large.keepsData = true
            app = launchApp(large)
            guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        }
        XCTAssertTrue(app.openTab(.progress))
        guard require(app.element("progress.headline"), in: app, "headline of Progress") else { return }
        XCTAssertTrue(app.element("bodyNumbers").waitForExistence(timeout: 5))
        attachReducedScreenshot(named: "progress-\(launch.tag)-thin")
        let rows = app.element("progress.allExercises")
        app.scrollUp(to: rows, maxSwipes: 8)
        attachReducedScreenshot(named: "progress-\(launch.tag)-thin-rows")
    }

    @MainActor
    func testLittleData() throws {
        shootThinData(UITestLaunch(language: .english, data: .openWorkout))
        shootThinData(UITestLaunch(language: .hebrew, appearance: .dark, data: .openWorkout))
    }

    @MainActor
    func testLittleDataAtTheLargestTextSize() throws {
        shootThinData(UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .openWorkout))
        shootThinData(UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .openWorkout))
    }

    // MARK: Pounds

    @MainActor
    func testPounds() throws {
        var launch = UITestLaunch(language: .english, data: .history, now: Self.frozenNow)
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard app.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let pounds = app.buttons["settings.unit.lb"].firstMatch
        guard require(pounds, in: app, "pounds") else { return }
        pounds.tap()
        XCTAssertTrue(app.waitForProbe("unit", "lb"), "probe: \(app.probe())")
        XCTAssertTrue(app.openTab(.progress))
        guard openAllExercises(app) else { return }
        XCTAssertTrue(exerciseRows(in: app).firstMatch.label.contains("lb"), exerciseRows(in: app).firstMatch.label)
        exerciseRows(in: app).firstMatch.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "one exercise") else { return }
        XCTAssertTrue(app.element("exerciseDetail.change").label.contains("lb")
            || !app.element("exerciseDetail.change").label.contains("kg"))
        attachReducedScreenshot(named: "progress-en-light-lb-exercise")
    }
}
