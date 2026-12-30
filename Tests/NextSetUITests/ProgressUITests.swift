import XCTest

/// The Progress tab (docs/DESIGN.md 4.4): the list of exercises with history and the recent records,
/// and the exercise screen with its chart, records and set history.
///
/// Most tests run on the seeded history (24 finished workouts over six weeks) with a frozen clock. The
/// chart samples (`progress.samples`, test builds only) add what that history does not have: a whole
/// year with lighter weeks, an assistance exercise, sessions without values, very large numbers.
final class ProgressUITests: XCTestCase {
    /// A fixed "now" for every launch: Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches and opens the Progress tab.
    @MainActor
    private func openProgress(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        guard app.openTab(.progress) else {
            XCTFail("The Progress tab did not open")
            attachScreenshot(named: "progress-missing-tab-\(launch.tag)")
            return nil
        }
        return app
    }

    /// The rows of the exercise list that are on screen.
    @MainActor
    private func exerciseRows(in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "progress.exercise."))
    }

    /// The sessions of the set history that are on screen.
    @MainActor
    private func sessionCards(in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "exerciseDetail.session."))
    }

    /// Scrolls step by step until `isThere` says so: towards the element when it is known to be above
    /// or below, otherwise down the content first and then back up. A row of a lazy container does not
    /// exist while it is far off screen, so waiting for it is not enough.
    @MainActor
    private func scroll(to element: XCUIElement, in app: XCUIApplication, until isThere: () -> Bool) {
        _ = element.waitForExistence(timeout: 2)
        var steps = 0
        while !isThere() && steps < 24 {
            let isAbove = element.exists && !element.frame.isEmpty && element.frame.midY < app.frame.minY + 110
            // Back up in smaller steps, so that an element that was passed is not passed again.
            nudge(app, up: !isAbove, by: isAbove ? 0.15 : 0.3)
            steps += 1
        }
        steps = 0
        while !isThere() && steps < 12 {
            nudge(app, up: false, by: 0.4)
            steps += 1
        }
    }

    /// Scrolls until a control can be tapped.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        scroll(to: element, in: app) { element.exists && element.isHittable }
        guard require(element, in: app, what) else { return false }
        XCTAssertTrue(element.isHittable, "\(what) can be tapped: \(element.frame)")
        return element.isHittable
    }

    /// Whether an element is between the navigation bar and the tab bar: all of it, or its middle when
    /// it is too tall for that.
    @MainActor
    private func isOnScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        let screen = app.frame
        guard !frame.isEmpty else { return false }
        let top = screen.minY + 110
        let bottom = screen.maxY - 100
        if frame.height < bottom - top - 200 {
            return frame.minY >= top && frame.maxY <= bottom
        }
        return frame.midY > top + 40 && frame.midY < bottom - 40
    }

    /// Moves the content of the screen by a share of its height, without a fling. The finger is at the
    /// right edge of the screen, beside the cards: whether a swipe that starts on the chart scrolls is
    /// the business of one test (`testHoldAndDragSelectsASession`), not of every one.
    @MainActor
    private func nudge(_ app: XCUIApplication, up: Bool, by share: CGFloat = 0.3) {
        let from = 0.5 + (up ? share / 2 : -share / 2)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: from))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 1 - from))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Scrolls until an element that is not a control (a chart, a card, a line of text) is on screen.
    @MainActor
    private func bring(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        scroll(to: element, in: app) { isOnScreen(element, in: app) }
        guard require(element, in: app, what) else { return false }
        XCTAssertTrue(isOnScreen(element, in: app), "\(what) is on screen: \(element.frame)")
        return isOnScreen(element, in: app)
    }

    /// Opens the first exercise of the list.
    @MainActor
    private func openFirstExercise(in app: XCUIApplication) -> Bool {
        let row = exerciseRows(in: app).firstMatch
        guard reveal(row, in: app, "first exercise row") else { return false }
        row.tap()
        if !app.element("screen.exerciseDetail").waitForExistence(timeout: 8), row.exists, row.isHittable {
            row.tap()
        }
        return require(app.element("screen.exerciseDetail"), in: app, "exercise detail")
    }

    /// Opens the chart samples and one of them.
    @MainActor
    private func openSample(_ id: String, in app: XCUIApplication) -> Bool {
        if !app.element("screen.progress.samples").exists {
            let button = app.element("progress.samples")
            guard require(button, in: app, "chart samples button") else { return false }
            button.tap()
            guard require(app.element("screen.progress.samples"), in: app, "chart samples") else { return false }
        }
        let row = app.element("progress.sample.\(id)")
        guard reveal(row, in: app, "sample \(id)") else { return false }
        row.tap()
        return require(app.element("screen.exerciseDetail"), in: app, "sample \(id) detail")
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Taps a chip of the chart and checks that it became the selected one.
    @MainActor
    private func choose(_ identifier: String, in app: XCUIApplication) -> Bool {
        let chip = app.buttons[identifier].firstMatch
        guard reveal(chip, in: app, identifier) else { return false }
        chip.tap()
        let selected = NSPredicate(format: "isSelected == true")
        let expectation = XCTNSPredicateExpectation(predicate: selected, object: chip)
        let result = XCTWaiter().wait(for: [expectation], timeout: 5)
        XCTAssertEqual(result, .completed, "\(identifier) is selected after a tap")
        return result == .completed
    }

    // MARK: English

    /// The list, its filter and search, then one exercise: metrics, ranges, a selected session, the
    /// records and the set history, which opens the workout.
    @MainActor
    func testListAndExerciseDetailInEnglish() throws {
        let launch = UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.frozenNow)
        guard let app = openProgress(launch) else { return }

        // The list.
        let rows = exerciseRows(in: app)
        guard require(rows.firstMatch, in: app, "exercise rows") else { return }
        let firstLabel = rows.firstMatch.label
        XCTAssertTrue(firstLabel.contains("kilograms"), "A row reads its last top set: \(firstLabel)")
        XCTAssertTrue(firstLabel.contains("reps"), "A row reads the reps of its last top set: \(firstLabel)")
        let record = app.element("progress.record.0")
        XCTAssertTrue(
            record.exists || app.element("progress.records.none").exists,
            "The recent records are shown, or a line that says there are none"
        )
        if record.exists {
            XCTAssertTrue(record.label.contains("kilograms"), "A recent record reads its value: \(record.label)")
        }
        XCTAssertFalse(app.staticTexts["No history yet"].exists)
        attachReducedScreenshot(named: "progress-en-light-list", scale: 2)
        // The list is lazy: further down there are more exercises.
        nudge(app, up: true, by: 0.5)
        XCTAssertGreaterThan(rows.count, 2, "Several exercises have history")
        attachReducedScreenshot(named: "progress-en-light-list-rows")

        // Muscle-group filter.
        let all = app.buttons["progress.filter.all"].firstMatch
        guard reveal(all, in: app, "filter All") else { return }
        XCTAssertTrue(all.isSelected, "All is the filter at first")
        let chest = app.buttons["progress.filter.chest"].firstMatch
        guard require(chest, in: app, "filter Chest") else { return }
        XCTAssertEqual(chest.label, "Chest")
        chest.tap()
        XCTAssertTrue(chest.isSelected)
        XCTAssertFalse(all.isSelected)
        guard require(rows.firstMatch, in: app, "rows of the chest filter") else { return }
        attachReducedScreenshot(named: "progress-en-light-list-chest")
        all.tap()
        XCTAssertTrue(all.isSelected)

        // Search.
        let search = app.searchFields.firstMatch
        guard reveal(search, in: app, "search field") else { return }
        search.tap()
        search.typeText("zzqq")
        guard require(app.element("progress.noResults"), in: app, "no results") else { return }
        XCTAssertEqual(rows.count, 0, "Nothing matches zzqq")
        XCTAssertFalse(app.element("progress.record.0").exists, "The records step aside while searching")
        attachReducedScreenshot(named: "progress-en-light-list-no-results")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        search.typeText("press")
        guard require(rows.firstMatch, in: app, "rows that match press") else { return }
        for index in 0..<min(rows.count, 4) {
            let label = rows.element(boundBy: index).label
            XCTAssertTrue(label.localizedCaseInsensitiveContains("press"), "Search result: \(label)")
        }
        attachReducedScreenshot(named: "progress-en-light-list-search")

        // One exercise.
        guard openFirstExercise(in: app) else { return }
        let name = app.element("exerciseDetail.name")
        guard require(name, in: app, "exercise name") else { return }
        XCTAssertTrue(name.label.localizedCaseInsensitiveContains("press"), "The exercise that was tapped: \(name.label)")
        XCTAssertTrue(firstLabel.isEmpty || !name.label.isEmpty)
        XCTAssertFalse(app.element("exerciseDetail.empty").exists, "The seeded history gives the exercise sessions")
        XCTAssertTrue(app.element("exerciseDetail.repRange").exists, "Rep range")
        XCTAssertTrue(app.element("exerciseDetail.step").exists, "Weight step")
        XCTAssertTrue(app.element("exerciseDetail.rest").exists, "Rest")

        // The chart and its header.
        let chart = app.element("exerciseDetail.chart")
        guard bring(chart, in: app, "chart") else { return }
        let header = app.element("exerciseDetail.chart.header")
        guard require(header, in: app, "chart header") else { return }
        XCTAssertTrue(header.label.hasPrefix("Top weight"), "Header: \(header.label)")
        XCTAssertTrue(header.label.contains("kilograms"), "Header: \(header.label)")
        attachScreenshot(named: "progress-en-light-detail-top-weight")

        // A tap on the chart selects a session; the header shows it until the selection is cleared.
        let latest = header.label
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4)).tap()
        let clear = app.buttons["exerciseDetail.chart.clear"].firstMatch
        if !clear.waitForExistence(timeout: 3) {
            // Hold and drag selects too.
            let start = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            let end = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.4))
            start.press(forDuration: 0.6, thenDragTo: end)
        }
        guard require(clear, in: app, "clear selection button") else { return }
        XCTAssertNotEqual(header.label, latest, "The header shows the selected session")
        XCTAssertTrue(header.label.hasPrefix("Top weight"))
        attachReducedScreenshot(named: "progress-en-light-detail-selection", scale: 2)
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5), "The button goes away with the selection")
        XCTAssertEqual(header.label, latest, "Back to the last session")

        // Metrics.
        guard choose("exerciseDetail.metric.estimatedOneRepMax", in: app) else { return }
        XCTAssertTrue(header.label.hasPrefix("Estimated 1RM"), "Header: \(header.label)")
        XCTAssertFalse(app.buttons["exerciseDetail.metric.topWeight"].firstMatch.isSelected)
        attachReducedScreenshot(named: "progress-en-light-detail-e1rm", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        XCTAssertTrue(header.label.hasPrefix("Volume"), "Header: \(header.label)")
        attachReducedScreenshot(named: "progress-en-light-detail-volume", scale: 2)
        guard choose("exerciseDetail.metric.topWeight", in: app) else { return }
        XCTAssertTrue(header.label.hasPrefix("Top weight"))

        // Ranges: six weeks of history fit in every range, so the chart stays.
        for range in ["sixMonths", "year", "all", "threeMonths"] {
            guard choose("exerciseDetail.range.\(range)", in: app) else { return }
            XCTAssertTrue(app.element("exerciseDetail.chart").exists, "The chart is shown for \(range)")
            XCTAssertFalse(app.element("exerciseDetail.chart.empty").exists)
        }
        XCTAssertEqual(app.buttons["exerciseDetail.range.threeMonths"].firstMatch.label, "Last 3 months")
        let best = app.element("exerciseDetail.chart.best")
        guard bring(best, in: app, "best in range") else { return }
        XCTAssertTrue((best.value as? String ?? "").contains("kg"), "Best in range: \(String(describing: best.value))")
        XCTAssertTrue(app.element("exerciseDetail.chart.change").exists)

        // Records.
        let heaviest = app.element("exerciseDetail.record.heaviestWeight")
        guard bring(heaviest, in: app, "heaviest weight") else { return }
        XCTAssertTrue(heaviest.label.hasPrefix("Heaviest weight"), "Record: \(heaviest.label)")
        XCTAssertTrue(heaviest.label.contains("kilograms"), "Record: \(heaviest.label)")
        XCTAssertTrue(heaviest.label.contains("2026"), "A record has its date: \(heaviest.label)")
        let estimate = app.element("exerciseDetail.record.bestE1RM")
        guard bring(estimate, in: app, "best estimated 1RM") else { return }
        XCTAssertTrue(estimate.label.hasPrefix("Best estimated 1RM"), "Record: \(estimate.label)")
        let reps = app.element("exerciseDetail.record.reps.0")
        guard bring(reps, in: app, "most reps at a weight") else { return }
        XCTAssertTrue(reps.label.contains("reps"), "Record: \(reps.label)")
        attachReducedScreenshot(named: "progress-en-light-detail-records", scale: 2)
        let toggle = app.buttons["exerciseDetail.records.toggle"].firstMatch
        if toggle.exists {
            XCTAssertFalse(app.element("exerciseDetail.record.reps.3").exists, "Three weights until the table is opened")
            guard reveal(toggle, in: app, "show all weights") else { return }
            toggle.tap()
            XCTAssertTrue(app.element("exerciseDetail.record.reps.3").waitForExistence(timeout: 5), "The table opens")
            XCTAssertEqual(toggle.label, "Show fewer")
        }

        // Set history: one card per session; a tap opens the workout.
        let session = sessionCards(in: app).firstMatch
        guard reveal(session, in: app, "first session of the set history") else { return }
        XCTAssertTrue(session.label.contains("kilograms"), "A session reads its sets: \(session.label)")
        attachReducedScreenshot(named: "progress-en-light-detail-history", scale: 2)
        session.tap()
        guard require(app.element("screen.workoutDetail"), in: app, "workout of the session") else { return }
        goBack(in: app)
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail after the workout") else { return }
        goBack(in: app)
        XCTAssertTrue(app.element("screen.progress").waitForExistence(timeout: 10), "Back on the list")
    }

    /// Holding a finger on the chart and dragging moves the selection along the sessions; a plain swipe
    /// over the chart scrolls the screen.
    @MainActor
    func testHoldAndDragSelectsASession() throws {
        let launch = UITestLaunch(language: .english, data: .history, now: Self.frozenNow)
        guard let app = openProgress(launch) else { return }
        guard openFirstExercise(in: app) else { return }
        let chart = app.element("exerciseDetail.chart")
        guard bring(chart, in: app, "chart") else { return }
        let header = app.element("exerciseDetail.chart.header")
        guard require(header, in: app, "chart header") else { return }
        let latest = header.label
        let clear = app.buttons["exerciseDetail.chart.clear"].firstMatch
        XCTAssertFalse(clear.exists, "Nothing is selected at first")

        let from = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4))
        let to = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.4))
        from.press(forDuration: 0.8, thenDragTo: to)
        XCTAssertTrue(clear.waitForExistence(timeout: 3), "A drag after a hold selects a session")
        XCTAssertNotEqual(header.label, latest, "The header shows the selected session")
        attachReducedScreenshot(named: "progress-en-light-detail-drag-selection", scale: 2)

        // A swipe that starts on the chart scrolls the screen, and leaves the selection alone.
        let selected = header.label
        let before = chart.frame.midY
        let low = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        let high = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        low.press(forDuration: 0.02, thenDragTo: high, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(!chart.exists || chart.frame.midY < before - 40, "The screen scrolled: \(before) → \(chart.exists ? chart.frame.midY : -1)")
        if header.exists {
            XCTAssertEqual(header.label, selected, "A swipe does not select another session")
        }
    }

    /// Without a finished workout the tab says so.
    @MainActor
    func testEmptyStateWithoutHistory() throws {
        guard let app = openProgress(UITestLaunch(language: .english, now: Self.frozenNow)) else { return }
        XCTAssertTrue(app.staticTexts["No history yet"].waitForExistence(timeout: 10))
        XCTAssertEqual(exerciseRows(in: app).count, 0)
        XCTAssertEqual(app.searchFields.count, 0, "Nothing to search")
        attachReducedScreenshot(named: "progress-en-light-empty")

        guard let hebrew = openProgress(UITestLaunch(language: .hebrew, appearance: .dark, now: Self.frozenNow)) else { return }
        XCTAssertTrue(hebrew.staticTexts["אין עדיין היסטוריה"].waitForExistence(timeout: 10))
        attachReducedScreenshot(named: "progress-he-dark-empty")
    }

    // MARK: Hebrew, dark

    /// The same screens right to left and dark: the chart keeps time from left to right.
    @MainActor
    func testListAndExerciseDetailInHebrewDark() throws {
        let launch = UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.frozenNow)
        guard let app = openProgress(launch) else { return }
        guard require(exerciseRows(in: app).firstMatch, in: app, "exercise rows") else { return }
        XCTAssertTrue(exerciseRows(in: app).firstMatch.label.contains("קילוגרם"), "Row: \(exerciseRows(in: app).firstMatch.label)")
        attachReducedScreenshot(named: "progress-he-dark-list", scale: 2)

        guard openFirstExercise(in: app) else { return }
        let chart = app.element("exerciseDetail.chart")
        guard bring(chart, in: app, "chart") else { return }
        let header = app.element("exerciseDetail.chart.header")
        XCTAssertTrue(header.label.hasPrefix("משקל מרבי"), "Header: \(header.label)")
        attachReducedScreenshot(named: "progress-he-dark-detail-top-weight", scale: 2)

        // The first session is at the left edge in Hebrew too.
        let latest = header.label
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.4)).tap()
        let clear = app.buttons["exerciseDetail.chart.clear"].firstMatch
        guard require(clear, in: app, "clear selection button") else { return }
        XCTAssertNotEqual(header.label, latest)
        XCTAssertEqual(clear.label, "נקה בחירה")
        attachReducedScreenshot(named: "progress-he-dark-detail-selection", scale: 2)
        clear.tap()

        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        XCTAssertTrue(header.label.hasPrefix("נפח"), "Header: \(header.label)")
        attachReducedScreenshot(named: "progress-he-dark-detail-volume", scale: 2)

        let heaviest = app.element("exerciseDetail.record.heaviestWeight")
        guard bring(heaviest, in: app, "heaviest weight") else { return }
        XCTAssertTrue(heaviest.label.hasPrefix("המשקל הכבד ביותר"), "Record: \(heaviest.label)")
        _ = bring(app.element("exerciseDetail.record.reps.0"), in: app, "most reps at a weight")
        attachReducedScreenshot(named: "progress-he-dark-detail-records", scale: 2)

        let session = sessionCards(in: app).firstMatch
        guard reveal(session, in: app, "first session of the set history") else { return }
        attachReducedScreenshot(named: "progress-he-dark-detail-history", scale: 2)
    }

    // MARK: Largest text

    /// At the largest text size nothing is cut off and every control can still be reached.
    @MainActor
    func testListAndExerciseDetailAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .history, now: Self.frozenNow)
        guard let app = openProgress(launch) else { return }
        // At this size the recent records fill the first screens; the exercises are further down.
        guard require(app.element("progress.record.0"), in: app, "recent records") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-list")
        guard reveal(app.buttons["progress.filter.all"].firstMatch, in: app, "filter All") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-list-filter")
        guard reveal(exerciseRows(in: app).firstMatch, in: app, "first exercise row") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-list-rows")

        guard openFirstExercise(in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-detail-info")
        let chart = app.element("exerciseDetail.chart")
        guard bring(chart, in: app, "chart") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-detail-chart", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        guard choose("exerciseDetail.range.all", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-detail-volume", scale: 2)
        let heaviest = app.element("exerciseDetail.record.heaviestWeight")
        guard bring(heaviest, in: app, "heaviest weight") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-detail-records")
        let session = sessionCards(in: app).firstMatch
        guard reveal(session, in: app, "first session of the set history") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-detail-history")

        // Hebrew at the same size.
        let hebrewLaunch = UITestLaunch(
            language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL, data: .history, now: Self.frozenNow
        )
        guard let hebrew = openProgress(hebrewLaunch) else { return }
        guard require(hebrew.element("progress.record.0"), in: hebrew, "recent records") else { return }
        attachReducedScreenshot(named: "progress-he-dark-ax-list")
        guard openFirstExercise(in: hebrew) else { return }
        guard bring(hebrew.element("exerciseDetail.chart"), in: hebrew, "chart") else { return }
        attachReducedScreenshot(named: "progress-he-dark-ax-detail-chart", scale: 2)
    }

    // MARK: Pounds

    /// After a change of the unit the list, the chart and the records are in pounds.
    @MainActor
    func testPounds() throws {
        var launch = UITestLaunch(language: .english, data: .history, now: Self.frozenNow)
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.more))
        let settings = app.element("more.settings")
        guard require(settings, in: app, "settings row") else { return }
        settings.tap()
        guard require(app.element("screen.more.settings"), in: app, "settings") else { return }
        let pounds = app.buttons["settings.unit.lb"].firstMatch
        guard require(pounds, in: app, "pounds") else { return }
        pounds.tap()
        XCTAssertTrue(app.waitForProbe("unit", "lb"), "probe: \(app.probe())")

        XCTAssertTrue(app.openTab(.progress))
        let rows = exerciseRows(in: app)
        guard require(rows.firstMatch, in: app, "exercise rows") else { return }
        XCTAssertTrue(rows.firstMatch.label.contains("pounds"), "Row: \(rows.firstMatch.label)")
        XCTAssertFalse(rows.firstMatch.label.contains("kilograms"))
        attachReducedScreenshot(named: "progress-en-light-lb-list")

        guard openFirstExercise(in: app) else { return }
        let header = app.element("exerciseDetail.chart.header")
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        XCTAssertTrue(header.label.contains("pounds"), "Header: \(header.label)")
        attachReducedScreenshot(named: "progress-en-light-lb-detail-top-weight", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        XCTAssertTrue(header.label.contains("pounds"), "Header: \(header.label)")
        attachReducedScreenshot(named: "progress-en-light-lb-detail-volume", scale: 2)
        let heaviest = app.element("exerciseDetail.record.heaviestWeight")
        guard bring(heaviest, in: app, "heaviest weight") else { return }
        XCTAssertTrue(heaviest.label.contains("pounds"), "Record: \(heaviest.label)")
        goBack(in: app)

        // Very large numbers in pounds.
        guard openSample("heavy", in: app) else { return }
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart of the heavy sample") else { return }
        attachReducedScreenshot(named: "progress-en-light-lb-sample-heavy", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-lb-sample-heavy-volume", scale: 2)
    }

    // MARK: Chart samples

    /// A year with lighter weeks, an assistance exercise, missing values, large numbers and a single
    /// session: what the seeded history does not have.
    @MainActor
    func testChartSamplesInEnglish() throws {
        var launch = UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)
        launch.showsGallery = true
        guard let app = openProgress(launch) else { return }

        // A year: the chart opens with three months, the lighter weeks are in the legend.
        guard openSample("year", in: app) else { return }
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        XCTAssertTrue(app.buttons["exerciseDetail.range.threeMonths"].firstMatch.isSelected, "A long history opens with three months")
        XCTAssertTrue(app.element("exerciseDetail.chart.legend").exists, "The lighter weeks are explained")
        attachReducedScreenshot(named: "progress-en-light-sample-year-3m", scale: 2)
        guard choose("exerciseDetail.range.sixMonths", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-year-6m", scale: 2)
        guard choose("exerciseDetail.range.year", in: app) else { return }
        attachScreenshot(named: "progress-en-light-sample-year-1y")
        guard choose("exerciseDetail.range.all", in: app) else { return }
        guard choose("exerciseDetail.metric.estimatedOneRepMax", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-year-all-e1rm", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-year-all-volume", scale: 2)
        // The rep table has many weights and opens.
        let toggle = app.buttons["exerciseDetail.records.toggle"].firstMatch
        guard reveal(toggle, in: app, "show all weights") else { return }
        XCTAssertTrue(toggle.label.hasPrefix("Show all"), "Toggle: \(toggle.label)")
        toggle.tap()
        XCTAssertTrue(app.element("exerciseDetail.record.reps.5").waitForExistence(timeout: 5))
        attachReducedScreenshot(named: "progress-en-light-sample-year-records")
        // A sample is not in the store: its sessions do not open a workout.
        let session = sessionCards(in: app).firstMatch
        guard bring(session, in: app, "first session of the sample") else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-year-history")
        session.tap()
        XCTAssertFalse(app.element("screen.workoutDetail").waitForExistence(timeout: 2))
        goBack(in: app)

        // Assistance: less is better, and there is no estimate and no volume.
        guard openSample("assistance", in: app) else { return }
        let explanation = app.element("exerciseDetail.assistance")
        guard require(explanation, in: app, "assistance explanation") else { return }
        XCTAssertTrue(explanation.label.hasPrefix("Less assistance is better"), "Explanation: \(explanation.label)")
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        XCTAssertFalse(app.buttons["exerciseDetail.metric.estimatedOneRepMax"].firstMatch.exists, "No estimate for assistance")
        XCTAssertFalse(app.buttons["exerciseDetail.metric.volume"].firstMatch.exists, "No volume for assistance")
        XCTAssertTrue(app.element("exerciseDetail.chart.header").label.hasPrefix("Assistance"))
        guard choose("exerciseDetail.range.all", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-assistance", scale: 2)
        let least = app.element("exerciseDetail.record.heaviestWeight")
        guard bring(least, in: app, "least assistance") else { return }
        XCTAssertTrue(least.label.hasPrefix("Least assistance"), "Record: \(least.label)")
        XCTAssertTrue(least.label.contains("25 kilograms"), "The record is the lowest assistance: \(least.label)")
        XCTAssertFalse(app.element("exerciseDetail.record.bestE1RM").exists)
        attachReducedScreenshot(named: "progress-en-light-sample-assistance-records")
        goBack(in: app)

        // Missing values: left out, counted under the chart, never drawn as zero.
        guard openSample("gaps", in: app) else { return }
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        guard choose("exerciseDetail.range.all", in: app) else { return }
        let missing = app.element("exerciseDetail.chart.missing")
        guard bring(missing, in: app, "sessions without a value") else { return }
        XCTAssertTrue(missing.label.hasSuffix("2"), "Two sessions have no weight: \(missing.label)")
        attachReducedScreenshot(named: "progress-en-light-sample-gaps", scale: 2)
        guard choose("exerciseDetail.metric.estimatedOneRepMax", in: app) else { return }
        XCTAssertTrue(missing.label.hasSuffix("3"), "Three sessions have no estimate: \(missing.label)")
        attachReducedScreenshot(named: "progress-en-light-sample-gaps-e1rm", scale: 2)
        goBack(in: app)

        // Large numbers and a very long name.
        guard openSample("heavy", in: app) else { return }
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-heavy", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: app) else { return }
        attachReducedScreenshot(named: "progress-en-light-sample-heavy-volume", scale: 2)
        goBack(in: app)

        // One session: one point, no change to show.
        guard openSample("single", in: app) else { return }
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        let change = app.element("exerciseDetail.chart.change")
        guard bring(change, in: app, "change in range") else { return }
        XCTAssertEqual(change.value as? String, "Not recorded", "One session has no change")
        attachReducedScreenshot(named: "progress-en-light-sample-single")
    }

    /// The samples right to left, dark and at the largest text size.
    @MainActor
    func testChartSamplesInHebrewDark() throws {
        var launch = UITestLaunch(language: .hebrew, appearance: .dark, now: Self.frozenNow)
        launch.showsGallery = true
        guard let app = openProgress(launch) else { return }
        guard openSample("year", in: app) else { return }
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        attachReducedScreenshot(named: "progress-he-dark-sample-year-3m", scale: 2)
        guard choose("exerciseDetail.range.all", in: app) else { return }
        attachScreenshot(named: "progress-he-dark-sample-year-all")
        goBack(in: app)
        guard openSample("assistance", in: app) else { return }
        XCTAssertTrue(app.element("exerciseDetail.assistance").waitForExistence(timeout: 5))
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        attachReducedScreenshot(named: "progress-he-dark-sample-assistance", scale: 2)
        goBack(in: app)
        guard openSample("heavy", in: app) else { return }
        attachReducedScreenshot(named: "progress-he-dark-sample-heavy-info")
        guard bring(app.element("exerciseDetail.chart"), in: app, "chart") else { return }
        attachReducedScreenshot(named: "progress-he-dark-sample-heavy", scale: 2)

        var large = UITestLaunch(language: .english, textSize: .accessibilityXXXL, now: Self.frozenNow)
        large.showsGallery = true
        guard let largeApp = openProgress(large) else { return }
        guard openSample("heavy", in: largeApp) else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-sample-heavy-info")
        guard bring(largeApp.element("exerciseDetail.chart"), in: largeApp, "chart") else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-sample-heavy", scale: 2)
        guard choose("exerciseDetail.metric.volume", in: largeApp) else { return }
        attachReducedScreenshot(named: "progress-en-light-ax-sample-heavy-volume", scale: 2)
    }
}
