import XCTest

/// The shared screens and services of docs/CONTRIBUTING.md section 13 ("Seams"), driven through the
/// seam gallery (More tab, `-uiTestingGallery`): the rest timer and its bar, the exercise picker, the
/// exercise and workout detail screens, a finished workout in edit mode and the log-weight sheet.
///
/// When a feature replaces the inside of a seam, its owner moves the matching test into the feature's
/// own test class (and keeps the fixed identifiers these tests wait for).
final class SeamsUITests: XCTestCase {
    /// A fixed "now" for every launch whose screenshots show dates: Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches with the seam gallery and opens it.
    @MainActor
    private func openSeams(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        // The row is the last one of a lazy list: at large text sizes it exists only after scrolling.
        let row = app.element("more.seams")
        guard reveal(row, in: app, "Seams row") else { return nil }
        row.tap()
        // A tap is lost now and then on a busy simulator: one more try before giving up.
        if !app.element("screen.seams").waitForExistence(timeout: 8), row.exists, row.isHittable {
            row.tap()
        }
        guard require(app.element("screen.seams"), in: app, "seam gallery") else { return nil }
        return app
    }

    /// Taps a control of the gallery, scrolling to it first.
    @MainActor
    private func tapGallery(_ identifier: String, in app: XCUIApplication) -> Bool {
        let control = app.element(identifier)
        guard reveal(control, in: app, identifier) else { return false }
        control.tap()
        return true
    }

    /// Scrolls until `element` can be tapped: down the list first, then back up. A row of a lazy list
    /// does not exist while it is far off screen, so waiting for it is not enough.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        if element.waitForExistence(timeout: 2), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: 6) { return true }
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 8 {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        return require(element, in: app, what) && element.isHittable
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func value(of element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    // MARK: Rest timer

    /// The bar appears when a rest starts, +30 adds half a minute, Skip removes it, and a rest that ran
    /// out says so until it is dismissed. The clock is frozen, so the numbers are exact.
    @MainActor
    func testRestTimerBarInEnglish() throws {
        guard let app = openSeams(UITestLaunch(language: .english, data: .history, now: Self.frozenNow)) else { return }
        let bar = app.element("restTimer.bar")
        XCTAssertFalse(bar.exists, "No bar without a timer")

        guard tapGallery("seams.restTimer.start", in: app) else { return }
        guard require(bar, in: app, "rest timer bar") else { return }
        let remaining = app.element("restTimer.remaining")
        guard require(remaining, in: app, "time left") else { return }
        XCTAssertEqual(remaining.label, "Rest")
        XCTAssertTrue(value(of: remaining).contains("1 minute"), "90 s read as words: \(value(of: remaining))")
        XCTAssertTrue(value(of: remaining).contains("30 seconds"), "90 s read as words: \(value(of: remaining))")

        let extend = app.buttons["restTimer.extend"].firstMatch
        let skip = app.buttons["restTimer.skip"].firstMatch
        XCTAssertEqual(extend.label, "Add 30 seconds")
        XCTAssertEqual(skip.label, "Skip rest")
        XCTAssertGreaterThanOrEqual(extend.frame.height, 44, "+30 is at least 44 pt high")
        XCTAssertGreaterThanOrEqual(skip.frame.height, 44, "Skip is at least 44 pt high")
        XCTAssertGreaterThanOrEqual(extend.frame.width, 44)
        XCTAssertGreaterThanOrEqual(skip.frame.width, 44)
        attachScreenshot(named: "seams-en-light-resttimer")

        extend.tap()
        XCTAssertTrue(value(of: remaining).contains("2 minutes"), "+30 on 1:30 gives 2:00: \(value(of: remaining))")

        skip.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "Skip removes the bar")

        // A rest that ran to its end.
        guard tapGallery("seams.restTimer.over", in: app) else { return }
        let over = app.element("restTimer.over")
        guard require(over, in: app, "rest over message") else { return }
        XCTAssertTrue(over.label.contains("Rest over"), "label: \(over.label)")
        XCTAssertFalse(app.buttons["restTimer.skip"].firstMatch.exists, "Nothing to skip when the rest is over")
        attachReducedScreenshot(named: "seams-en-light-restover")
        let dismiss = app.buttons["restTimer.dismiss"].firstMatch
        XCTAssertEqual(dismiss.label, "Done")
        dismiss.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "Done removes the bar")

        // +30 on a rest that is over starts half a minute for the same exercise.
        guard tapGallery("seams.restTimer.over", in: app) else { return }
        guard require(app.buttons["restTimer.extend"].firstMatch, in: app, "+30 on a finished rest") else { return }
        app.buttons["restTimer.extend"].firstMatch.tap()
        guard require(app.element("restTimer.remaining"), in: app, "time left after +30") else { return }
        XCTAssertTrue(value(of: app.element("restTimer.remaining")).contains("30 seconds"))
    }

    /// With the real clock the bar counts down, and a running rest is still there after a relaunch.
    @MainActor
    func testRestTimerCountsDownAndSurvivesARelaunch() throws {
        guard let app = openSeams(UITestLaunch(language: .english)) else { return }
        guard tapGallery("seams.restTimer.start", in: app) else { return }
        let remaining = app.element("restTimer.remaining")
        guard require(remaining, in: app, "time left") else { return }
        let first = value(of: remaining)
        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (remaining.value as? String ?? "") != first },
            object: nil
        )
        XCTAssertEqual(XCTWaiter().wait(for: [changed], timeout: 10), .completed, "The time left changes: \(first)")
        XCTAssertFalse(value(of: remaining).contains("30 seconds"), "Less than 1:30 is left: \(value(of: remaining))")

        guard let relaunched = openSeams(UITestLaunch(language: .english, keepsData: true)) else { return }
        guard require(relaunched.element("restTimer.bar"), in: relaunched, "rest timer bar after a relaunch") else { return }
        // Words for the time left: "58 seconds", or "1 minute" when exactly a minute is left.
        let afterRelaunch = value(of: relaunched.element("restTimer.remaining"))
        XCTAssertTrue(
            afterRelaunch.contains("second") || afterRelaunch.contains("minute"),
            "The time left after a relaunch: \(afterRelaunch)"
        )
        relaunched.buttons["restTimer.skip"].firstMatch.tap()
        XCTAssertTrue(relaunched.element("restTimer.bar").waitForNonExistence(timeout: 5))

        // A skipped rest does not come back.
        guard let again = openSeams(UITestLaunch(language: .english, keepsData: true)) else { return }
        XCTAssertFalse(again.element("restTimer.bar").exists, "No bar after a skip and a relaunch")
    }

    // MARK: Picker, detail screens, log weight

    /// The exercise picker searches and returns the chosen exercise; the detail screens show the seeded
    /// history; a finished workout opens in edit mode; a weight is logged.
    @MainActor
    func testPickerDetailsAndLogWeightInEnglish() throws {
        guard let app = openSeams(UITestLaunch(language: .english, data: .history, now: Self.frozenNow)) else { return }

        // Exercise picker.
        guard tapGallery("seams.picker.open", in: app) else { return }
        guard require(app.element("exercisePicker"), in: app, "exercise picker") else { return }
        XCTAssertTrue(app.navigationBars["Exercise library"].firstMatch.exists, "The picker shows the title it was given")
        attachReducedScreenshot(named: "seams-en-light-picker")
        let search = app.searchFields.firstMatch
        guard require(search, in: app, "search field") else { return }
        XCTAssertEqual(search.placeholderValue, "Search exercises")
        search.tap()
        search.typeText("zzqq")
        guard require(app.element("exercisePicker.empty"), in: app, "empty search result") else { return }
        XCTAssertTrue(app.staticTexts["No exercises found"].firstMatch.exists)
        attachReducedScreenshot(named: "seams-en-light-picker-empty")
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        // Every word has to match: of the seeded exercises only one has both.
        search.typeText("incline chest")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.'"))
        guard require(rows.firstMatch, in: app, "search result") else { return }
        XCTAssertTrue(rows.firstMatch.label.hasPrefix("Incline Chest Press Machine"), "label: \(rows.firstMatch.label)")
        XCTAssertGreaterThanOrEqual(rows.firstMatch.frame.height, 44)
        rows.firstMatch.tap()
        XCTAssertTrue(app.element("exercisePicker").waitForNonExistence(timeout: 5), "The picker closes after a choice")
        XCTAssertEqual(app.element("seams.picker.result").label, "Picked: Incline Chest Press Machine")

        // Cancel changes nothing.
        guard tapGallery("seams.picker.open", in: app) else { return }
        guard require(app.buttons["exercisePicker.cancel"].firstMatch, in: app, "Cancel of the picker") else { return }
        XCTAssertEqual(app.buttons["exercisePicker.cancel"].firstMatch.label, "Cancel")
        app.buttons["exercisePicker.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("exercisePicker").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.element("seams.picker.result").label, "Picked: Incline Chest Press Machine")

        // Exercise detail.
        guard tapGallery("seams.exerciseDetail", in: app) else { return }
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail") else { return }
        XCTAssertFalse(app.element("exerciseDetail.name").label.isEmpty)
        XCTAssertTrue(app.staticTexts["Last sessions"].firstMatch.exists || app.staticTexts["LAST SESSIONS"].firstMatch.exists)
        XCTAssertFalse(app.element("exerciseDetail.empty").exists, "The seeded history gives the exercise sessions")
        attachScreenshot(named: "seams-en-light-exercise-detail")
        goBack(in: app)
        guard require(app.element("screen.seams"), in: app, "gallery after the exercise detail") else { return }

        // Workout detail.
        guard tapGallery("seams.workoutDetail", in: app) else { return }
        guard require(app.element("screen.workoutDetail"), in: app, "workout detail") else { return }
        XCTAssertFalse(app.element("workoutDetail.date").label.isEmpty)
        attachScreenshot(named: "seams-en-light-workout-detail")
        goBack(in: app)
        guard require(app.element("screen.seams"), in: app, "gallery after the workout detail") else { return }

        // A finished workout in edit mode: Done instead of minimise, no rest timer.
        guard tapGallery("seams.restTimer.start", in: app) else { return }
        guard tapGallery("seams.workoutEdit", in: app) else { return }
        guard require(app.element("screen.workout"), in: app, "finished workout in edit mode") else { return }
        let done = app.buttons["workout.done"].firstMatch
        guard require(done, in: app, "Done of the edit mode") else { return }
        XCTAssertEqual(done.label, "Done")
        XCTAssertFalse(app.buttons["workout.minimise"].firstMatch.exists, "A finished workout cannot be minimised")
        // The gallery underneath still has its own bar; the edit screen shows none that can be reached.
        XCTAssertFalse(
            app.buttons["restTimer.skip"].firstMatch.isHittable,
            "No rest timer while a finished workout is edited"
        )
        attachReducedScreenshot(named: "seams-en-light-workout-edit")
        done.tap()
        guard require(app.element("screen.seams"), in: app, "gallery after Done") else { return }
        XCTAssertTrue(app.element("restTimer.bar").exists, "The rest timer of the gallery is still running")
        app.buttons["restTimer.skip"].firstMatch.tap()

        // Log weight.
        guard let stored = Int(app.probe()["measurements"] ?? "") else {
            XCTFail("The probe reports the number of measurements: \(app.probe())")
            return
        }
        XCTAssertGreaterThan(stored, 0, "The seeded history has body weights")
        guard tapGallery("seams.logWeight.open", in: app) else { return }
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        XCTAssertTrue(app.navigationBars["Log weight"].firstMatch.exists)
        let save = app.buttons["logWeight.save"].firstMatch
        XCTAssertEqual(save.label, "Save")
        XCTAssertFalse(save.isEnabled, "Nothing to save before a weight is typed")
        let field = app.textFields["logWeight.value"].firstMatch
        guard require(field, in: app, "weight field") else { return }
        field.tap()
        field.typeText("82.4")
        XCTAssertTrue(save.isEnabled, "A positive number can be saved")
        attachScreenshot(named: "seams-en-light-logweight")
        save.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5), "The sheet closes after Save")
        let saved = app.element("seams.logWeight.result").label
        XCTAssertTrue(saved.contains("82.4") && saved.contains("kg"), "The saved weight comes back: \(saved)")
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "One more measurement is stored: \(app.probe())")

        // Cancel stores nothing.
        guard tapGallery("seams.logWeight.open", in: app) else { return }
        guard require(app.buttons["logWeight.cancel"].firstMatch, in: app, "Cancel of the sheet") else { return }
        app.buttons["logWeight.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.probe()["measurements"], String(stored + 1), "Cancel stores nothing")
    }

    // MARK: Hebrew and large text

    /// The same seams in Hebrew and dark mode: texts are translated, numbers stay left to right, and
    /// the controls are on the Hebrew side.
    @MainActor
    func testSeamsInHebrewDark() throws {
        let launch = UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.frozenNow)
        guard let app = openSeams(launch) else { return }

        guard tapGallery("seams.restTimer.start", in: app) else { return }
        guard require(app.element("restTimer.bar"), in: app, "rest timer bar") else { return }
        let extend = app.buttons["restTimer.extend"].firstMatch
        let skip = app.buttons["restTimer.skip"].firstMatch
        XCTAssertEqual(extend.label, "הוספת 30 שניות")
        XCTAssertEqual(skip.label, "דילוג על המנוחה")
        XCTAssertEqual(app.element("restTimer.remaining").label, "מנוחה")
        XCTAssertLessThan(skip.frame.midX, app.frame.midX, "In Hebrew the buttons are at the left (trailing) edge")
        attachScreenshot(named: "seams-he-dark-resttimer")
        skip.tap()

        guard tapGallery("seams.picker.open", in: app) else { return }
        guard require(app.element("exercisePicker"), in: app, "exercise picker") else { return }
        XCTAssertEqual(app.buttons["exercisePicker.cancel"].firstMatch.label, "ביטול")
        XCTAssertEqual(app.searchFields.firstMatch.placeholderValue, "חיפוש תרגילים")
        attachScreenshot(named: "seams-he-dark-picker")
        app.buttons["exercisePicker.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("exercisePicker").waitForNonExistence(timeout: 5))

        guard tapGallery("seams.exerciseDetail", in: app) else { return }
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail") else { return }
        attachScreenshot(named: "seams-he-dark-exercise-detail")
        goBack(in: app)
        guard require(app.element("screen.seams"), in: app, "gallery after the exercise detail") else { return }

        guard tapGallery("seams.workoutDetail", in: app) else { return }
        guard require(app.element("screen.workoutDetail"), in: app, "workout detail") else { return }
        attachScreenshot(named: "seams-he-dark-workout-detail")
        goBack(in: app)
        guard require(app.element("screen.seams"), in: app, "gallery after the workout detail") else { return }

        guard tapGallery("seams.logWeight.open", in: app) else { return }
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        XCTAssertTrue(app.navigationBars["תיעוד משקל"].firstMatch.exists)
        XCTAssertEqual(app.buttons["logWeight.save"].firstMatch.label, "שמירה")
        let field = app.textFields["logWeight.value"].firstMatch
        guard require(field, in: app, "weight field") else { return }
        field.tap()
        field.typeText("82.4")
        attachScreenshot(named: "seams-he-dark-logweight")
        app.buttons["logWeight.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
    }

    /// At the largest text size the rest timer bar and the sheets stay usable: nothing is cut off and
    /// the buttons can be tapped.
    @MainActor
    func testSeamsAtTheLargestTextSize() throws {
        let launch = UITestLaunch(
            language: .english, textSize: .accessibilityXXXL, data: .history, now: Self.frozenNow
        )
        guard let app = openSeams(launch) else { return }

        guard tapGallery("seams.restTimer.start", in: app) else { return }
        guard require(app.element("restTimer.bar"), in: app, "rest timer bar") else { return }
        let extend = app.buttons["restTimer.extend"].firstMatch
        let skip = app.buttons["restTimer.skip"].firstMatch
        XCTAssertTrue(extend.isHittable, "+30 can be tapped at AX5")
        XCTAssertTrue(skip.isHittable, "Skip can be tapped at AX5")
        attachReducedScreenshot(named: "seams-en-light-ax-resttimer")
        extend.tap()
        XCTAssertTrue(value(of: app.element("restTimer.remaining")).contains("2 minutes"))
        skip.tap()
        XCTAssertTrue(app.element("restTimer.bar").waitForNonExistence(timeout: 5))

        guard tapGallery("seams.exerciseDetail", in: app) else { return }
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail") else { return }
        attachReducedScreenshot(named: "seams-en-light-ax-exercise-detail")
        goBack(in: app)
        guard require(app.element("screen.seams"), in: app, "gallery after the exercise detail") else { return }

        guard tapGallery("seams.logWeight.open", in: app) else { return }
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        attachReducedScreenshot(named: "seams-en-light-ax-logweight")
        XCTAssertTrue(app.buttons["logWeight.cancel"].firstMatch.isHittable)
        app.buttons["logWeight.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
    }
}
