import XCTest

/// The History tab (docs/DESIGN.md 4.3) with the synthetic history of `-uiTestingSeedHistory` and a
/// frozen clock: the list by month, the calendar, the workout detail and its menu (Edit, Repeat,
/// Delete with Undo).
///
/// With "now" on Sunday 15 March 2026 the history holds 24 workouts on the six weeks before:
/// Upper A on Sundays, Lower A on Mondays (with a treadmill entry inside), Upper B on Wednesdays,
/// Lower B on Thursdays, and one stand-alone walk on Thursday 12 March. Today itself is free.
final class HistoryUITests: XCTestCase {
    /// Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches with the seeded history and opens the History tab.
    @MainActor
    private func openHistory(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        if launch.now == nil {
            launch.now = Self.frozenNow
        }
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        guard app.openTab(.history) else {
            attachScreenshot(named: "missing-history-\(launch.tag)")
            attachHierarchy(of: app, named: "hierarchy-missing-history-\(launch.tag)")
            XCTFail("The History tab opens")
            return nil
        }
        return app
    }

    /// Every element whose identifier starts with `prefix`, in the order of the screen.
    @MainActor
    private func elements(_ prefix: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    /// The first workout row whose VoiceOver label starts with `name`.
    @MainActor
    private func workoutRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history.workout.' AND label BEGINSWITH %@", name))
            .firstMatch
    }

    /// A day of the calendar grid, by its date (`yyyy-MM-dd`).
    @MainActor
    private func day(_ date: String, in app: XCUIApplication) -> XCUIElement {
        app.element("history.day.\(date)")
    }

    /// Switches the History tab to the list (0) or the calendar (1).
    @MainActor
    private func chooseMode(_ label: String, in app: XCUIApplication) -> Bool {
        let control = app.segmentedControls.firstMatch
        guard require(control, in: app, "List | Calendar control") else { return false }
        let segment = control.buttons[label].firstMatch
        guard require(segment, in: app, "segment \(label)") else { return false }
        segment.tap()
        return true
    }

    /// Opens the menu of the workout detail and taps one of its items. Items are found by identifier,
    /// or by their title when the identifier did not reach the menu.
    @MainActor
    private func chooseMenuItem(_ identifier: String, title: String, in app: XCUIApplication) -> Bool {
        var menu = app.buttons["workoutDetail.menu"].firstMatch
        if !menu.waitForExistence(timeout: 5) {
            menu = app.element("workoutDetail.menu")
        }
        guard require(menu, in: app, "menu of the workout detail") else { return false }
        menu.tap()
        let byIdentifier = app.buttons[identifier].firstMatch
        if byIdentifier.waitForExistence(timeout: 4) {
            byIdentifier.tap()
            return true
        }
        let byTitle = app.buttons[title].firstMatch
        guard require(byTitle, in: app, "menu item \(title)") else { return false }
        byTitle.tap()
        return true
    }

    /// Opens the detail of the first workout row whose label starts with `name`.
    @MainActor
    private func openDetail(of name: String, in app: XCUIApplication) -> Bool {
        let row = workoutRow(named: name, in: app)
        guard require(row, in: app, "row of \(name)") else { return false }
        if !row.isHittable {
            app.scrollUp(to: row, maxSwipes: 4)
        }
        row.tap()
        return require(app.element("screen.workoutDetail"), in: app, "workout detail of \(name)")
    }

    /// A label without the invisible direction marks around numbers and names (U+2066 … U+2069).
    private func plain(_ text: String) -> String {
        String(text.unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) })
    }

    /// Waits until `condition` holds, asking again every quarter of a second.
    @MainActor
    private func wait(timeout: TimeInterval = 6, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return condition()
    }

    /// Drags a finger over the month grid, from the middle of one day to the middle of another day
    /// of the same week: what a person does to turn the month.
    @MainActor
    private func drag(from start: String, to end: String, in app: XCUIApplication) {
        let middle = CGVector(dx: 0.5, dy: 0.5)
        let from = day(start, in: app).coordinate(withNormalizedOffset: middle)
        let to = day(end, in: app).coordinate(withNormalizedOffset: middle)
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// Checks that the month title of the calendar comes to contain `text`; a screenshot and the
    /// hierarchy of the screen are kept when it does not.
    @MainActor
    private func expectMonth(_ text: String, _ message: String, in app: XCUIApplication) -> Bool {
        if monthTitle(shows: text, in: app) {
            return true
        }
        let ascii = String(message.unicodeScalars.filter { $0.isASCII && $0.properties.isAlphabetic })
        attachScreenshot(named: "history-diagnostic-\(ascii)")
        attachHierarchy(of: app, named: "hierarchy-history-month")
        XCTFail("\(message): the title is \(app.element("history.calendar.title").label)")
        return false
    }

    /// Waits until the month title of the calendar contains `text`.
    @MainActor
    private func monthTitle(shows text: String, in app: XCUIApplication) -> Bool {
        let title = app.element("history.calendar.title")
        return wait { title.exists && title.label.contains(text) }
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func workoutCount(in app: XCUIApplication) -> Int? {
        Int(app.probe()["workouts"] ?? "")
    }

    // MARK: List

    /// The list shows the fixtures newest first, grouped by month; a row opens the detail, and an
    /// exercise of the detail opens the exercise.
    @MainActor
    func testListAndDetailInEnglish() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(workoutCount(in: app), 24, "probe: \(app.probe())")
        XCTAssertTrue(app.navigationBars["History"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["March 2026"].firstMatch.exists, "The newest month is the first section")

        // The stand-alone walk is the newest entry; the first workout is Lower B of Thursday 12 March.
        let walk = elements("history.cardio.", in: app).firstMatch
        guard require(walk, in: app, "stand-alone cardio row") else { return }
        XCTAssertTrue(walk.label.hasPrefix("Cardio, Walk"), "label: \(walk.label)")
        XCTAssertTrue(walk.label.contains("March 12"), "label: \(walk.label)")
        XCTAssertTrue(plain(walk.label).contains("5 km/h"), "label: \(walk.label)")

        let first = elements("history.workout.", in: app).firstMatch
        guard require(first, in: app, "first workout row") else { return }
        XCTAssertTrue(first.label.hasPrefix("Lower B, Thursday, March 12, 2026"), "label: \(first.label)")
        XCTAssertTrue(first.label.contains(" sets"), "label: \(first.label)")
        XCTAssertTrue(first.label.contains("kilograms"), "label: \(first.label)")
        XCTAssertGreaterThanOrEqual(first.frame.height, 44)
        XCTAssertLessThan(walk.frame.minY, first.frame.minY, "The walk of the evening is above the workout of the afternoon")
        for name in ["Upper B, Wednesday, March 11", "Lower A, Monday, March 9"] {
            XCTAssertTrue(workoutRow(named: name, in: app).exists, "\(name) is in the list")
        }
        attachScreenshot(named: "history-en-light-list")

        // The detail of Lower A: header, figures, sets, the cardio inside the workout.
        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        XCTAssertTrue(app.navigationBars["Lower A"].firstMatch.exists)
        let date = app.element("workoutDetail.date")
        XCTAssertTrue(date.label.contains("Monday") && date.label.contains("March 9"), "date: \(date.label)")
        XCTAssertFalse(app.element("workoutDetail.time").label.isEmpty)
        for tile in ["duration", "sets", "volume", "records"] {
            let element = app.element("workoutDetail.\(tile)")
            XCTAssertTrue(element.exists, "tile \(tile)")
            XCTAssertFalse((element.value as? String ?? "").isEmpty, "tile \(tile) has a value")
        }
        XCTAssertTrue((app.element("workoutDetail.volume").value as? String ?? "").contains("kg"))
        let sets = elements("workoutDetail.set.", in: app)
        XCTAssertGreaterThan(sets.count, 0, "The sets of the first exercise are listed")
        let firstSet = sets.firstMatch.label
        XCTAssertTrue(firstSet.contains("kilograms") && firstSet.contains("reps"), "set: \(firstSet)")
        attachScreenshot(named: "history-en-light-detail")

        // An exercise name leads to the exercise.
        let exercise = elements("workoutDetail.exercise.", in: app).firstMatch
        guard require(exercise, in: app, "first exercise of the workout") else { return }
        exercise.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail") else { return }
        goBack(in: app)
        guard require(app.element("screen.workoutDetail"), in: app, "workout detail after the exercise") else { return }

        // The cardio entry of the workout is at the end.
        let cardio = elements("workoutDetail.cardio.", in: app).firstMatch
        var swipes = 0
        while !(cardio.exists && cardio.isHittable) && swipes < 12 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(cardio.exists, "The treadmill entry of the workout is shown")
        XCTAssertTrue(cardio.label.contains("Treadmill"), "cardio: \(cardio.label)")
        attachReducedScreenshot(named: "history-en-light-detail-end")

        goBack(in: app)
        guard require(app.element("screen.history"), in: app, "history after the detail") else { return }
    }

    /// Without a finished workout the tab says so.
    @MainActor
    func testEmptyState() throws {
        guard let app = openHistory(UITestLaunch(language: .english)) else { return }
        XCTAssertTrue(app.staticTexts["No workouts yet"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Workouts you finish appear here."].firstMatch.exists)
        XCTAssertFalse(app.segmentedControls.firstMatch.exists, "Nothing to switch without workouts")
        attachReducedScreenshot(named: "history-en-light-empty")
    }

    // MARK: Calendar

    /// The calendar marks the right days, lists a day's workouts under the grid, moves between months
    /// with the arrows, a swipe and Today, and the chosen mode is remembered.
    @MainActor
    func testCalendarInEnglish() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        guard chooseMode("Calendar", in: app) else { return }
        let title = app.element("history.calendar.title")
        guard require(title, in: app, "month title") else { return }
        XCTAssertEqual(title.label, "March 2026")

        // Markers: VoiceOver reads every day as one element.
        let expected: [(String, [String])] = [
            ("2026-03-01", ["Sunday", "Upper A done"]),
            ("2026-03-02", ["Monday", "Lower A done"]),
            ("2026-03-04", ["Wednesday", "Upper B done"]),
            ("2026-03-05", ["Thursday", "Lower B done"]),
            ("2026-03-08", ["Sunday", "Upper A done"]),
            ("2026-03-12", ["Thursday", "Lower B done", "Walk"]),
            ("2026-03-10", ["Tuesday", "No workouts"]),
            ("2026-03-15", ["Sunday", "Today", "No workouts"]),
            ("2026-03-31", ["Tuesday", "No workouts"]),
        ]
        for (date, parts) in expected {
            let cell = day(date, in: app)
            guard require(cell, in: app, "day \(date)") else { return }
            for part in parts {
                XCTAssertTrue(cell.label.contains(part), "\(date) reads \(part): \(cell.label)")
            }
            XCTAssertGreaterThanOrEqual(cell.frame.height, 44, "\(date) is at least 44 pt high")
        }
        XCTAssertFalse(day("2026-03-15", in: app).label.contains("done"))

        // The week starts on Sunday (the default): 1 March is the first column, 7 March the last,
        // 8 March is under 1 March.
        let first = day("2026-03-01", in: app).frame
        let second = day("2026-03-02", in: app).frame
        let seventh = day("2026-03-07", in: app).frame
        let eighth = day("2026-03-08", in: app).frame
        XCTAssertLessThan(first.minX, second.minX)
        XCTAssertLessThan(second.minX, seventh.minX)
        XCTAssertEqual(first.midY, seventh.midY, accuracy: 2)
        XCTAssertEqual(first.midX, eighth.midX, accuracy: 2)
        XCTAssertGreaterThan(eighth.minY, first.minY)

        // Today is selected and has no workout.
        XCTAssertTrue(day("2026-03-15", in: app).isSelected, "Today is the selected day")
        XCTAssertTrue(app.element("history.day.empty").exists, "Today has no workout")
        XCTAssertFalse(app.buttons["history.calendar.today"].firstMatch.isEnabled, "Already on today")
        attachScreenshot(named: "history-en-light-calendar")

        // A day with a workout and a walk.
        day("2026-03-12", in: app).tap()
        let header = app.element("history.selectedDay")
        XCTAssertTrue(header.label.contains("Thursday") || header.label.contains("THURSDAY"), "header: \(header.label)")
        let row = workoutRow(named: "Lower B, Thursday, March 12", in: app)
        guard require(row, in: app, "Lower B under the grid") else { return }
        XCTAssertTrue(elements("history.cardio.", in: app).firstMatch.exists, "The walk of the day is listed too")
        XCTAssertFalse(workoutRow(named: "Upper B", in: app).exists, "Only the entries of the selected day")
        XCTAssertFalse(app.element("history.day.empty").exists)
        XCTAssertTrue(day("2026-03-12", in: app).isSelected)
        XCTAssertFalse(day("2026-03-15", in: app).isSelected)
        XCTAssertTrue(app.buttons["history.calendar.today"].firstMatch.isEnabled)
        attachScreenshot(named: "history-en-light-calendar-day")

        // Previous month with the arrow: February, with the last day that has a workout selected.
        let previous = app.buttons["history.calendar.previous"].firstMatch
        XCTAssertEqual(previous.label, "Previous month")
        XCTAssertEqual(app.buttons["history.calendar.next"].firstMatch.label, "Next month")
        XCTAssertGreaterThanOrEqual(previous.frame.width, 44)
        XCTAssertGreaterThanOrEqual(previous.frame.height, 44)
        XCTAssertFalse(app.buttons["history.calendar.next"].firstMatch.isEnabled, "Nothing after the current month")
        previous.tap()
        XCTAssertTrue(monthTitle(shows: "February 2026", in: app), "title: \(title.label)")
        guard require(day("2026-02-26", in: app), in: app, "26 February") else { return }
        XCTAssertTrue(wait { day("2026-02-26", in: app).isHittable }, "February is on screen")
        XCTAssertTrue(day("2026-02-26", in: app).label.contains("Lower B done"))
        XCTAssertTrue(day("2026-02-01", in: app).label.contains("Upper A done"))
        XCTAssertTrue(wait { !day("2026-03-11", in: app).isHittable }, "March is off screen")
        XCTAssertTrue(day("2026-02-26", in: app).isSelected, "The last day with a workout is selected")
        XCTAssertTrue(workoutRow(named: "Lower B, Thursday, February 26", in: app).waitForExistence(timeout: 5))
        // February holds the oldest workout: the calendar starts there.
        XCTAssertFalse(previous.isEnabled, "Nothing before the first month with a workout")
        XCTAssertTrue(app.buttons["history.calendar.next"].firstMatch.isEnabled)
        attachReducedScreenshot(named: "history-en-light-calendar-february")

        // A swipe over the grid turns the month too: in English a swipe to the left goes forward…
        drag(from: "2026-02-13", to: "2026-02-08", in: app)
        guard expectMonth("March 2026", "A swipe to the left shows March", in: app) else { return }
        XCTAssertTrue(wait { day("2026-03-11", in: app).isHittable }, "March is on screen")
        XCTAssertTrue(wait { day("2026-03-15", in: app).isSelected }, "Today is selected again")
        XCTAssertTrue(app.element("history.day.empty").waitForExistence(timeout: 5), "Today has no workout")
        attachReducedScreenshot(named: "history-en-light-calendar-swiped")
        // … and a swipe to the right goes back.
        drag(from: "2026-03-08", to: "2026-03-13", in: app)
        guard expectMonth("February 2026", "A swipe to the right shows February", in: app) else { return }
        XCTAssertTrue(wait { day("2026-02-11", in: app).isHittable }, "February is on screen")
        XCTAssertTrue(wait { day("2026-02-26", in: app).isSelected })
        // At the first month a swipe to the right changes nothing.
        drag(from: "2026-02-08", to: "2026-02-13", in: app)
        XCTAssertTrue(monthTitle(shows: "February 2026", in: app))
        XCTAssertTrue(wait { day("2026-02-11", in: app).isHittable }, "Still February")

        // Today brings the current month back.
        app.buttons["history.calendar.today"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "March 2026", in: app), "title: \(title.label)")
        XCTAssertTrue(wait { day("2026-03-15", in: app).isHittable }, "March is on screen")
        XCTAssertTrue(day("2026-03-15", in: app).isSelected)

        // A workout under the grid opens its detail.
        day("2026-03-09", in: app).tap()
        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        goBack(in: app)
        guard require(title, in: app, "calendar after the detail") else { return }

        // The mode is remembered.
        let relaunched = launchApp(UITestLaunch(language: .english, data: .history, keepsData: true, now: Self.frozenNow))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(relaunched.openTab(.history))
        XCTAssertTrue(
            relaunched.element("history.calendar.title").waitForExistence(timeout: 10),
            "The calendar is shown again after a relaunch"
        )
    }

    /// Hebrew, dark: translated, right to left (Sunday is the right-most column), names stay as typed.
    @MainActor
    func testHistoryInHebrewDark() throws {
        let launch = UITestLaunch(language: .hebrew, appearance: .dark, data: .history)
        guard let app = openHistory(launch) else { return }
        XCTAssertTrue(app.navigationBars["היסטוריה"].firstMatch.exists)
        let first = elements("history.workout.", in: app).firstMatch
        guard require(first, in: app, "first workout row") else { return }
        XCTAssertTrue(first.label.hasPrefix("Lower B, "), "label: \(first.label)")
        XCTAssertTrue(first.label.contains("סטים"), "label: \(first.label)")
        XCTAssertFalse(first.label.contains("sets"), "label: \(first.label)")
        attachScreenshot(named: "history-\(launch.tag)-list")

        guard chooseMode("לוח שנה", in: app) else { return }
        let title = app.element("history.calendar.title")
        guard require(title, in: app, "month title") else { return }
        XCTAssertTrue(title.label.contains("2026") && title.label.contains("מרץ"), "title: \(title.label)")
        for (date, name) in [("2026-03-08", "Upper A"), ("2026-03-09", "Lower A"), ("2026-03-11", "Upper B"), ("2026-03-12", "Lower B")] {
            let cell = day(date, in: app)
            guard require(cell, in: app, "day \(date)") else { return }
            XCTAssertTrue(plain(cell.label).contains("\(name) בוצע"), "\(date): \(cell.label)")
        }
        XCTAssertTrue(plain(day("2026-03-12", in: app).label).contains("הליכה"), "The walk: \(day("2026-03-12", in: app).label)")
        XCTAssertTrue(day("2026-03-15", in: app).label.contains("היום"))
        XCTAssertTrue(day("2026-03-15", in: app).label.contains("אין אימונים"))

        // Right to left: Sunday 1 March is the right-most column, Saturday 7 March the left-most.
        let sunday = day("2026-03-01", in: app).frame
        let monday = day("2026-03-02", in: app).frame
        let saturday = day("2026-03-07", in: app).frame
        XCTAssertGreaterThan(sunday.minX, monday.minX)
        XCTAssertGreaterThan(monday.minX, saturday.minX)
        XCTAssertEqual(sunday.midY, saturday.midY, accuracy: 2)
        attachScreenshot(named: "history-\(launch.tag)-calendar")

        // In Hebrew a swipe to the left goes back.
        // (Sunday is at the right, so from Sunday to Friday is a swipe to the left.)
        drag(from: "2026-03-15", to: "2026-03-20", in: app)
        guard expectMonth("פברואר", "A swipe to the left shows February", in: app) else { return }
        XCTAssertTrue(wait { day("2026-02-26", in: app).isHittable }, "February is on screen")
        XCTAssertTrue(wait { day("2026-02-26", in: app).isSelected })
        // Still right to left: Sunday 1 February is the right-most column.
        XCTAssertGreaterThan(day("2026-02-01", in: app).frame.minX, day("2026-02-02", in: app).frame.minX)
        attachReducedScreenshot(named: "history-\(launch.tag)-calendar-february")
        // The arrow that points forward brings March back, and so does Today.
        app.buttons["history.calendar.next"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "מרץ", in: app), "title: \(title.label)")
        XCTAssertTrue(wait { day("2026-03-15", in: app).isHittable }, "March is on screen")
        drag(from: "2026-03-15", to: "2026-03-20", in: app)
        guard expectMonth("פברואר", "A second swipe to the left shows February", in: app) else { return }
        // A swipe to the right goes forward again.
        drag(from: "2026-02-20", to: "2026-02-15", in: app)
        guard expectMonth("מרץ", "A swipe to the right shows March", in: app) else { return }
        drag(from: "2026-03-15", to: "2026-03-20", in: app)
        guard expectMonth("פברואר", "A third swipe to the left shows February", in: app) else { return }
        app.buttons["history.calendar.today"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "מרץ", in: app), "title: \(title.label)")
        XCTAssertTrue(wait { day("2026-03-15", in: app).isHittable }, "March is on screen")

        day("2026-03-09", in: app).tap()
        guard openDetail(of: "Lower A, ", in: app) else { return }
        XCTAssertFalse(app.element("workoutDetail.date").label.isEmpty)
        XCTAssertEqual(app.element("workoutDetail.sets").label, "סטים")
        attachScreenshot(named: "history-\(launch.tag)-detail")
        guard chooseMenuItem("workoutDetail.edit", title: "ערוך", in: app) else { return }
        guard require(app.element("screen.workout"), in: app, "edit mode") else { return }
        attachReducedScreenshot(named: "history-\(launch.tag)-edit")
        app.buttons["workout.done"].firstMatch.tap()
        guard require(app.element("screen.workoutDetail"), in: app, "detail after the edit") else { return }
    }

    /// The largest text size, in Hebrew: nothing is cut off and every screen can still be used.
    @MainActor
    func testHistoryAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .history)
        guard let app = openHistory(launch) else { return }
        let first = elements("history.workout.", in: app).firstMatch
        guard require(first, in: app, "first workout row") else { return }
        attachScreenshot(named: "history-\(launch.tag)-list")

        guard chooseMode("לוח שנה", in: app) else { return }
        guard require(app.element("history.calendar.title"), in: app, "month title") else { return }
        attachScreenshot(named: "history-\(launch.tag)-calendar")
        let cell = day("2026-03-09", in: app)
        if !(cell.exists && cell.isHittable) {
            app.scrollUp(to: cell, maxSwipes: 4)
        }
        guard require(cell, in: app, "9 March") else { return }
        XCTAssertTrue(cell.label.contains("Lower A"), "label: \(cell.label)")
        // Seven columns still fit the screen.
        let sunday = day("2026-03-08", in: app).frame
        let saturday = day("2026-03-14", in: app).frame
        XCTAssertGreaterThan(sunday.minX, saturday.minX)
        XCTAssertGreaterThanOrEqual(saturday.minX, 0)
        XCTAssertLessThanOrEqual(sunday.maxX, app.frame.width)
        cell.tap()
        let row = workoutRow(named: "Lower A, ", in: app)
        if !(row.exists && row.isHittable) {
            app.scrollUp(to: row, maxSwipes: 6)
        }
        attachReducedScreenshot(named: "history-\(launch.tag)-calendar-day")
        guard openDetail(of: "Lower A, ", in: app) else { return }
        attachScreenshot(named: "history-\(launch.tag)-detail")
        app.swipeUp()
        attachReducedScreenshot(named: "history-\(launch.tag)-detail-sets")
    }

    // MARK: Settings

    /// Pounds and a week that starts on Monday reach the list and the calendar.
    @MainActor
    func testUnitAndFirstWeekday() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .history, now: Self.frozenNow))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        app.element("more.settings").tap()
        guard require(app.element("screen.more.settings"), in: app, "settings screen") else { return }
        app.buttons["settings.unit.lb"].tap()
        XCTAssertTrue(app.waitForProbe("unit", "lb"), "probe: \(app.probe())")
        let picker = app.element("settings.firstWeekday")
        guard require(picker, in: app, "first weekday row") else { return }
        picker.tap()
        let monday = app.buttons["Monday"].firstMatch
        guard require(monday, in: app, "Monday in the weekday menu") else { return }
        monday.tap()
        XCTAssertTrue(app.waitForProbe("firstWeekday", "2"), "probe: \(app.probe())")

        XCTAssertTrue(app.openTab(.history))
        let first = elements("history.workout.", in: app).firstMatch
        guard require(first, in: app, "first workout row") else { return }
        XCTAssertTrue(first.label.contains("pounds"), "label: \(first.label)")
        XCTAssertFalse(first.label.contains("kilograms"), "label: \(first.label)")
        attachReducedScreenshot(named: "history-en-light-list-lb")

        guard chooseMode("Calendar", in: app) else { return }
        guard require(day("2026-03-02", in: app), in: app, "2 March") else { return }
        // Monday first: Monday 2 March starts a row, Sunday 1 March ends the row above it.
        let sunday = day("2026-03-01", in: app).frame
        let monday2 = day("2026-03-02", in: app).frame
        let sunday8 = day("2026-03-08", in: app).frame
        XCTAssertLessThan(sunday.minY, monday2.minY, "1 March is in the row above 2 March")
        XCTAssertGreaterThan(sunday.minX, monday2.minX, "Sunday is the last column")
        XCTAssertEqual(sunday.midX, sunday8.midX, accuracy: 2)
        XCTAssertEqual(monday2.midY, sunday8.midY, accuracy: 2, "Monday 2 and Sunday 8 March share a row")
        attachScreenshot(named: "history-en-light-calendar-monday")

        day("2026-03-09", in: app).tap()
        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        XCTAssertTrue((app.element("workoutDetail.volume").value as? String ?? "").contains("lb"))
        attachReducedScreenshot(named: "history-en-light-detail-lb")
    }

    // MARK: Delete, repeat, edit

    /// Delete in the detail goes back to the list and offers Undo; a swipe on a row deletes too.
    @MainActor
    func testDeleteAndUndo() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(workoutCount(in: app), 24, "probe: \(app.probe())")
        guard openDetail(of: "Lower B, Thursday, March 12", in: app) else { return }
        guard chooseMenuItem("workoutDetail.delete", title: "Delete", in: app) else { return }

        // Back in the list the toast offers Undo. The offer lasts a few seconds only, so Undo is
        // tapped before anything slow is asked of the screen.
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo of the toast") else { return }
        undo.tap()
        XCTAssertTrue(app.waitForProbe("workouts", "24"), "probe: \(app.probe())")
        guard require(app.element("screen.history"), in: app, "history after Delete") else { return }
        XCTAssertFalse(app.element("screen.workoutDetail").exists, "The detail was closed")
        XCTAssertTrue(
            workoutRow(named: "Lower B, Thursday, March 12", in: app).waitForExistence(timeout: 5),
            "Undo puts the workout back in the list"
        )
        let message = app.element("undoToast.message")
        XCTAssertTrue(message.waitForNonExistence(timeout: 10), "The toast leaves after Undo")

        // Deleted again and left alone: the row is gone and stays gone.
        guard openDetail(of: "Lower B, Thursday, March 12", in: app) else { return }
        guard chooseMenuItem("workoutDetail.delete", title: "Delete", in: app) else { return }
        guard require(message, in: app, "undo toast") else { return }
        XCTAssertEqual(message.label, "Workout deleted")
        attachScreenshot(named: "history-en-light-deleted")
        XCTAssertTrue(app.waitForProbe("workouts", "23"), "probe: \(app.probe())")
        guard require(app.element("screen.history"), in: app, "history after the second Delete") else { return }
        XCTAssertFalse(workoutRow(named: "Lower B, Thursday, March 12", in: app).exists, "The row is gone")
        XCTAssertFalse(app.element("screen.workoutDetail").exists, "The detail was closed")
        XCTAssertTrue(message.waitForNonExistence(timeout: 30), "The toast leaves by itself")
        XCTAssertEqual(workoutCount(in: app), 23, "probe: \(app.probe())")

        // A swipe on a row: the stand-alone walk. Undo first, again before anything slow.
        guard swipeToDeleteTheWalk(in: app) else { return }
        guard require(undo, in: app, "Undo for the walk") else { return }
        undo.tap()
        XCTAssertTrue(elements("history.cardio.", in: app).firstMatch.waitForExistence(timeout: 5), "Undo puts the walk back")
        XCTAssertTrue(message.waitForNonExistence(timeout: 10), "The toast leaves after Undo")

        // And once more without Undo.
        guard swipeToDeleteTheWalk(in: app) else { return }
        guard require(message, in: app, "undo toast for the walk") else { return }
        XCTAssertEqual(message.label, "Cardio deleted")
        XCTAssertTrue(wait { !self.elements("history.cardio.", in: app).firstMatch.exists }, "The walk is gone")
        XCTAssertEqual(workoutCount(in: app), 23, "probe: \(app.probe())")
    }

    /// Swipes the stand-alone walk of the list away. A long swipe deletes at once; a short one shows
    /// the Delete button, which is tapped then.
    @MainActor
    private func swipeToDeleteTheWalk(in app: XCUIApplication) -> Bool {
        let walk = elements("history.cardio.", in: app).firstMatch
        guard require(walk, in: app, "stand-alone cardio row") else { return false }
        walk.swipeLeft()
        let delete = app.buttons["Delete"].firstMatch
        let undo = app.buttons["undoToast.undo"].firstMatch
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if undo.exists {
                return true
            }
            if delete.exists, delete.isHittable {
                delete.tap()
                return true
            }
        }
        XCTFail("The swipe neither deleted the walk nor showed Delete")
        return false
    }

    /// Edit opens the logging screen in edit mode; Repeat starts an open workout, and while one is
    /// open a second Repeat explains why not and leads to the open one.
    @MainActor
    func testEditAndRepeat() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "probe: \(app.probe())")
        guard openDetail(of: "Upper B, Wednesday, March 11", in: app) else { return }

        // Edit: the finished workout in the logging screen, with Done instead of minimise.
        guard chooseMenuItem("workoutDetail.edit", title: "Edit", in: app) else { return }
        guard require(app.element("screen.workout"), in: app, "edit mode") else { return }
        let done = app.buttons["workout.done"].firstMatch
        guard require(done, in: app, "Done of the edit mode") else { return }
        XCTAssertFalse(app.buttons["workout.minimise"].firstMatch.exists, "A finished workout cannot be minimised")
        attachReducedScreenshot(named: "history-en-light-edit")
        done.tap()
        guard require(app.element("screen.workoutDetail"), in: app, "detail after Done") else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "Editing opens no workout: \(app.probe())")
        XCTAssertEqual(workoutCount(in: app), 24)

        // Repeat: a new open workout comes in front.
        guard chooseMenuItem("workoutDetail.repeat", title: "Repeat", in: app) else { return }
        guard require(app.element("screen.workout"), in: app, "the repeated workout") else { return }
        let minimise = app.buttons["workout.minimise"].firstMatch
        guard require(minimise, in: app, "minimise of the open workout") else { return }
        XCTAssertFalse(app.buttons["workout.done"].firstMatch.exists, "The new workout is open, not in edit mode")
        attachReducedScreenshot(named: "history-en-light-repeated")
        minimise.tap()
        guard require(app.element("workout.miniBar"), in: app, "mini bar") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "1"), "probe: \(app.probe())")
        XCTAssertEqual(workoutCount(in: app), 25, "The repeated workout is a new one: \(app.probe())")

        // A second Repeat while it is open: explained, with a way to the open workout.
        guard require(app.element("screen.workoutDetail"), in: app, "detail under the open workout") else { return }
        guard chooseMenuItem("workoutDetail.repeat", title: "Repeat", in: app) else { return }
        let alert = app.alerts.firstMatch
        guard require(alert, in: app, "alert about the open workout") else { return }
        XCTAssertTrue(alert.staticTexts["A workout is already open"].exists)
        XCTAssertTrue(alert.staticTexts["Finish or discard it before you repeat this one."].exists)
        attachScreenshot(named: "history-en-light-repeat-refused")
        alert.buttons["Go to the open workout"].tap()
        guard require(app.buttons["workout.minimise"].firstMatch, in: app, "the open workout in front again") else { return }
    }
}
