import XCTest

/// Past workouts (docs/DESIGN.md 6.3) with the synthetic history of `-uiTestingSeedHistory` and a frozen clock: the
/// list by month, the calendar, one past workout with change, repeat and delete.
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

    @MainActor
    private func openHistory(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        if launch.now == nil {
            launch.now = Self.frozenNow
        }
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        guard app.openScreen(.history) else {
            attachScreenshot(named: "missing-history-\(launch.tag)")
            attachHierarchy(of: app, named: "hierarchy-missing-history-\(launch.tag)")
            XCTFail("The past workouts open")
            return nil
        }
        return app
    }

    @MainActor
    private func elements(_ prefix: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    @MainActor
    private func workoutRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history.workout.' AND label BEGINSWITH %@", name))
            .firstMatch
    }

    @MainActor
    private func day(_ date: String, in app: XCUIApplication) -> XCUIElement {
        app.element("history.day.\(date)")
    }

    @MainActor
    private func chooseMode(_ mode: String, in app: XCUIApplication) -> Bool {
        let segment = app.buttons["history.mode.\(mode)"].firstMatch
        guard require(segment, in: app, "segment \(mode)") else { return false }
        segment.tap()
        return true
    }

    @MainActor
    private func chooseMenuItem(_ identifier: String, title: String, in app: XCUIApplication) -> Bool {
        let menu = app.element("workoutDetail.menu")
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

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// A label without the invisible direction marks around numbers and names (U+2066 … U+2069).
    private func plain(_ text: String) -> String {
        String(text.unicodeScalars.filter { !(0x2066...0x2069).contains($0.value) })
    }

    @MainActor
    private func wait(timeout: TimeInterval = 6, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return condition()
    }

    @MainActor
    private func monthTitle(shows text: String, in app: XCUIApplication) -> Bool {
        wait { app.element("history.calendar.title").label.contains(text) }
    }

    @MainActor
    private func drag(from start: String, to end: String, in app: XCUIApplication) {
        let middle = CGVector(dx: 0.5, dy: 0.5)
        let from = day(start, in: app).coordinate(withNormalizedOffset: middle)
        let to = day(end, in: app).coordinate(withNormalizedOffset: middle)
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .fast, thenHoldForDuration: 0)
    }

    // MARK: List and detail

    @MainActor
    func testListAndDetailInEnglish() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(app.element("history.count").label, "24 workouts")
        XCTAssertTrue(app.element("history.since").label.hasPrefix("since "), app.element("history.since").label)

        let first = elements("history.workout.", in: app).firstMatch
        guard require(first, in: app, "first workout row") else { return }
        XCTAssertTrue(first.label.hasPrefix("Lower B, Thursday, March 12, 2026"), "label: \(first.label)")
        XCTAssertTrue(first.label.contains(" sets"), "label: \(first.label)")
        XCTAssertGreaterThanOrEqual(first.frame.height, 44)
        let walk = elements("history.cardio.", in: app).firstMatch
        guard require(walk, in: app, "the walk") else { return }
        XCTAssertLessThan(walk.frame.minY, first.frame.minY, "The walk of the evening is above the workout of the afternoon")
        for name in ["Upper B, Wednesday, March 11", "Lower A, Monday, March 9"] {
            XCTAssertTrue(workoutRow(named: name, in: app).exists, "\(name) is in the list")
        }
        XCTAssertEqual(
            app.staticTexts.matching(NSPredicate(format: "label == 'Heaviest yet'")).count + elements("history.workout.", in: app)
                .matching(NSPredicate(format: "label CONTAINS 'Heaviest yet'")).count, 1, "Only the newest workout with a new heaviest weight says so"
        )
        attachScreenshot(named: "history-en-light-list")

        // A walk opens where it is changed.
        walk.tap()
        guard require(app.element("cardio.minutes"), in: app, "the walk to change") else { return }
        XCTAssertTrue(app.element("cardio.minutes").label.contains("40"), app.element("cardio.minutes").label)
        attachReducedScreenshot(named: "history-en-light-walk")
        app.buttons["sheet.close"].firstMatch.tap()
        XCTAssertTrue(app.element("cardio.minutes").waitForNonExistence(timeout: 5))

        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        XCTAssertEqual(app.element("workoutDetail.name").label, "Lower A")
        let date = app.element("workoutDetail.date")
        XCTAssertTrue(date.label.contains("Monday") && date.label.contains("March 9"), "date: \(date.label)")
        for figure in ["duration", "sets", "volume"] {
            let element = app.element("workoutDetail.\(figure)")
            XCTAssertTrue(element.exists, figure)
            XCTAssertFalse((element.value as? String ?? "").isEmpty, "\(figure) has a value")
        }
        XCTAssertTrue(app.element("workoutDetail.volume").label.contains("kg"))
        let sets = elements("workoutDetail.set.", in: app)
        XCTAssertGreaterThan(sets.count, 0, "The sets are listed")
        XCTAssertTrue(plain(sets.firstMatch.label).contains("kg"), "set: \(sets.firstMatch.label)")
        attachScreenshot(named: "history-en-light-detail")

        // A tap on the sets of an exercise opens the change page there, without the menu.
        sets.firstMatch.tap()
        guard require(app.element("screen.workoutEdit"), in: app, "change page from the sets") else { return }
        app.buttons["workoutEdit.cancel"].firstMatch.tap()
        guard require(app.element("screen.workoutDetail"), in: app, "workout detail after the change page") else { return }

        let exercise = elements("workoutDetail.exercise.", in: app).firstMatch
        guard require(exercise, in: app, "first exercise of the workout") else { return }
        exercise.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail") else { return }
        goBack(in: app)
        guard require(app.element("screen.workoutDetail"), in: app, "workout detail after the exercise") else { return }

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
        XCTAssertTrue(app.element("history.count").waitForExistence(timeout: 5))
    }

    @MainActor
    func testEmptyState() throws {
        guard let app = openHistory(UITestLaunch(language: .english)) else { return }
        XCTAssertTrue(app.staticTexts["No workouts yet"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Workouts you finish appear here."].firstMatch.exists)
        XCTAssertFalse(app.buttons["history.mode.calendar"].exists)
        attachReducedScreenshot(named: "history-en-light-empty")
    }

    // MARK: Calendar

    @MainActor
    func testCalendarInEnglish() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        guard chooseMode("calendar", in: app) else { return }
        let title = app.element("history.calendar.title")
        guard require(title, in: app, "month title") else { return }
        XCTAssertEqual(title.label, "March 2026")
        let expected = [
            ("2026-03-01", ["Sunday", "Upper A done"]),
            ("2026-03-09", ["Monday", "Lower A done"]),
            ("2026-03-11", ["Wednesday", "Upper B done"]),
            ("2026-03-12", ["Thursday", "Lower B done", "Walk"]),
        ]
        for (date, parts) in expected {
            let cell = day(date, in: app)
            guard require(cell, in: app, "day \(date)") else { return }
            for part in parts {
                XCTAssertTrue(plain(cell.label).contains(part), "\(date): \(cell.label)")
            }
            XCTAssertGreaterThanOrEqual(cell.frame.height, 44)
        }
        XCTAssertTrue(day("2026-03-15", in: app).isSelected, "Today is selected")
        XCTAssertTrue(app.element("history.day.empty").exists, "Today has no workout")
        XCTAssertFalse(app.buttons["history.calendar.today"].exists, "No Today button when already there")
        XCTAssertFalse(app.buttons["history.calendar.next"].firstMatch.isEnabled, "Nothing after the current month")
        XCTAssertEqual(app.buttons["history.calendar.previous"].firstMatch.label, "Previous month")
        XCTAssertEqual(app.buttons["history.calendar.next"].firstMatch.label, "Next month")
        attachScreenshot(named: "history-en-light-calendar")

        day("2026-03-12", in: app).tap()
        guard require(workoutRow(named: "Lower B, Thursday, March 12", in: app), in: app, "Lower B under the grid") else { return }
        XCTAssertFalse(workoutRow(named: "Upper B", in: app).exists, "Only the entries of the selected day")
        XCTAssertTrue(app.buttons["history.calendar.today"].firstMatch.exists)

        app.buttons["history.calendar.previous"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "February 2026", in: app), title.label)
        XCTAssertTrue(wait { day("2026-02-26", in: app).isHittable })
        XCTAssertTrue(workoutRow(named: "Lower B, Thursday, February 26", in: app).waitForExistence(timeout: 5))
        app.buttons["history.calendar.today"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "March 2026", in: app), title.label)
        XCTAssertTrue(wait { day("2026-03-15", in: app).isSelected })

        // A swipe turns the month.
        drag(from: "2026-03-08", to: "2026-03-13", in: app)
        XCTAssertTrue(monthTitle(shows: "February 2026", in: app), "A swipe to the right shows February: \(title.label)")
        attachReducedScreenshot(named: "history-en-light-calendar-swiped")
        app.buttons["history.calendar.today"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "March 2026", in: app), title.label)

        day("2026-03-09", in: app).tap()
        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        goBack(in: app)
        guard require(title, in: app, "calendar after the detail") else { return }

        // The mode is remembered.
        let relaunched = launchApp(UITestLaunch(language: .english, data: .history, keepsData: true, now: Self.frozenNow))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(relaunched.openScreen(.history))
        XCTAssertTrue(
            relaunched.element("history.calendar.title").waitForExistence(timeout: 10),
            "The calendar is shown again after a relaunch"
        )
    }

    // MARK: Hebrew, dark

    @MainActor
    func testHistoryInHebrewDark() throws {
        let launch = UITestLaunch(language: .hebrew, appearance: .dark, data: .history)
        guard let app = openHistory(launch) else { return }
        let first = elements("history.workout.", in: app).firstMatch
        guard require(first, in: app, "first workout row") else { return }
        XCTAssertTrue(first.label.hasPrefix("Lower B, "), "label: \(first.label)")
        XCTAssertTrue(first.label.contains("סטים"), "label: \(first.label)")
        XCTAssertFalse(first.label.contains("sets"), "label: \(first.label)")
        attachScreenshot(named: "history-\(launch.tag)-list")

        guard chooseMode("calendar", in: app) else { return }
        let title = app.element("history.calendar.title")
        guard require(title, in: app, "month title") else { return }
        XCTAssertTrue(title.label.contains("2026") && title.label.contains("מרץ"), title.label)
        for (date, name) in [("2026-03-08", "Upper A"), ("2026-03-09", "Lower A")] {
            XCTAssertTrue(plain(day(date, in: app).label).contains("\(name) בוצע"), day(date, in: app).label)
        }
        // Right to left: Sunday 1 March is the right-most column, Saturday 7 March the left-most.
        let sunday = day("2026-03-01", in: app).frame
        let monday = day("2026-03-02", in: app).frame
        let saturday = day("2026-03-07", in: app).frame
        XCTAssertGreaterThan(sunday.minX, monday.minX)
        XCTAssertGreaterThan(monday.minX, saturday.minX)
        XCTAssertEqual(sunday.midY, saturday.midY, accuracy: 2)
        attachScreenshot(named: "history-\(launch.tag)-calendar")

        drag(from: "2026-03-15", to: "2026-03-20", in: app)
        XCTAssertTrue(monthTitle(shows: "פברואר", in: app), "A swipe to the left shows February: \(title.label)")
        app.buttons["history.calendar.next"].firstMatch.tap()
        XCTAssertTrue(monthTitle(shows: "מרץ", in: app), title.label)

        day("2026-03-09", in: app).tap()
        guard openDetail(of: "Lower A, ", in: app) else { return }
        XCTAssertEqual(app.element("workoutDetail.sets").label, "סטים")
        attachScreenshot(named: "history-\(launch.tag)-detail")
        guard chooseMenuItem("workoutDetail.edit", title: "תיקון האימון", in: app) else { return }
        guard require(app.element("screen.workoutEdit"), in: app, "change mode") else { return }
        attachReducedScreenshot(named: "history-\(launch.tag)-edit")
        guard openAndShootSet(in: app, tag: launch.tag) else { return }
        app.buttons["workoutEdit.done"].firstMatch.tap()
        XCTAssertTrue(app.element("screen.workoutDetail").waitForExistence(timeout: 8))
    }

    // MARK: Largest text

    @MainActor
    func testHistoryAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .history)
        guard let app = openHistory(launch) else { return }
        guard require(elements("history.workout.", in: app).firstMatch, in: app, "first workout row") else { return }
        attachScreenshot(named: "history-\(launch.tag)-list")

        guard chooseMode("calendar", in: app) else { return }
        guard require(app.element("history.calendar.title"), in: app, "month title") else { return }
        attachScreenshot(named: "history-\(launch.tag)-calendar")
        let cell = day("2026-03-09", in: app)
        if !(cell.exists && cell.isHittable) {
            app.scrollUp(to: cell, maxSwipes: 4)
        }
        guard require(cell, in: app, "9 March") else { return }
        XCTAssertTrue(cell.label.contains("Lower A"), cell.label)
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
        guard openDetail(of: "Lower A, ", in: app) else { return }
        attachScreenshot(named: "history-\(launch.tag)-detail")
        app.swipeUp()
        attachReducedScreenshot(named: "history-\(launch.tag)-detail-sets")
    }

    /// The first set of the change page, closed and with "More about this set" open; closed again without a change.
    @MainActor
    private func openAndShootSet(in app: XCUIApplication, tag: String) -> Bool {
        let set = elements("workoutEdit.set.", in: app).firstMatch
        if !(set.exists && set.isHittable) { app.scrollUp(to: set, maxSwipes: 6) }
        guard require(set, in: app, "first set") else { return false }
        set.tap()
        guard require(app.element("pastSet.sheet"), in: app, "change a set") else { return false }
        attachReducedScreenshot(named: "history-\(tag)-change-set")
        let more = app.buttons["pastSet.more"].firstMatch
        if !(more.exists && more.isHittable) { app.scrollUp(to: more, maxSwipes: 6) }
        guard require(more, in: app, "More about this set") else { return false }
        more.tap()
        XCTAssertTrue(app.element("pastSet.kind").waitForExistence(timeout: 5))
        app.swipeUp()
        attachReducedScreenshot(named: "history-\(tag)-change-set-more")
        app.buttons["pastSet.close"].firstMatch.tap()
        return require(app.element("screen.workoutEdit"), in: app, "change page")
    }

    @MainActor
    func testPastWorkoutInEnglishAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .history, now: Self.frozenNow)
        guard let app = openHistory(launch) else { return }
        let row = workoutRow(named: "Lower B, Thursday, March 12", in: app)
        if !(row.exists && row.isHittable) { app.scrollUp(to: row, maxSwipes: 6) }
        guard openDetail(of: "Lower B, Thursday, March 12", in: app) else { return }
        attachReducedScreenshot(named: "history-\(launch.tag)-detail")
        app.swipeUp()
        attachReducedScreenshot(named: "history-\(launch.tag)-detail-sets")
        guard chooseMenuItem("workoutDetail.edit", title: "Change this workout", in: app) else { return }
        guard require(app.element("screen.workoutEdit"), in: app, "change mode") else { return }
        _ = openAndShootSet(in: app, tag: launch.tag)
    }

    // MARK: Unit and first weekday

    @MainActor
    func testUnitAndFirstWeekday() throws {
        var launch = UITestLaunch(language: .english, data: .history, now: Self.frozenNow)
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard app.openScreen(.settings) else { return XCTFail("Settings did not open") }
        let pounds = app.buttons["settings.unit.lb"].firstMatch
        guard require(pounds, in: app, "pounds") else { return }
        pounds.tap()
        let picker = app.element("settings.firstWeekday")
        guard require(picker, in: app, "first weekday") else { return }
        picker.tap()
        let monday = app.buttons["Monday"].firstMatch
        guard require(monday, in: app, "Monday") else { return }
        monday.tap()

        guard app.openScreen(.history) else { return XCTFail("The past workouts did not open") }
        guard chooseMode("calendar", in: app) else { return }
        guard require(day("2026-03-02", in: app), in: app, "day") else { return }
        // Weeks now start on Monday: Sunday 8 March ends the week of Monday 2 March.
        XCTAssertEqual(day("2026-03-02", in: app).frame.midY, day("2026-03-08", in: app).frame.midY, accuracy: 2)
        day("2026-03-09", in: app).tap()
        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        XCTAssertTrue(app.element("workoutDetail.volume").label.contains("lb"))
        XCTAssertTrue(plain(elements("workoutDetail.set.", in: app).firstMatch.label).contains("lb"))
    }

    // MARK: Delete and undo

    @MainActor
    func testDeleteAndUndo() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(app.probe()["workouts"], "24", "probe: \(app.probe())")
        guard openDetail(of: "Lower B, Thursday, March 12", in: app) else { return }
        guard chooseMenuItem("workoutDetail.delete", title: "Delete workout", in: app) else { return }
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo") else { return }
        undo.tap()
        XCTAssertFalse(app.element("screen.workoutDetail").exists, "The detail was closed")
        XCTAssertTrue(workoutRow(named: "Lower B, Thursday, March 12", in: app).waitForExistence(timeout: 5), "Undo restores it")
        XCTAssertTrue(app.waitForProbe("workouts", "24"), "probe: \(app.probe())")

        // Delete with a swipe in the list.
        let row = workoutRow(named: "Lower B, Thursday, March 12", in: app)
        row.swipeLeft()
        let delete = app.buttons["Delete"].firstMatch
        if delete.waitForExistence(timeout: 2), delete.isHittable {
            delete.tap()
        }
        XCTAssertTrue(app.waitForProbe("workouts", "23"), "probe: \(app.probe())")
        XCTAssertEqual(app.element("history.count").label, "23 workouts")
    }

    // MARK: Nothing left

    /// A past workout that loses every set is not kept as an empty shell: Done asks, and Undo brings all of it back.
    @MainActor
    func testTakingEverythingOut() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        guard openDetail(of: "Upper B, Wednesday, March 11", in: app) else { return }
        let sets = app.element("workoutDetail.sets").value as? String ?? ""
        guard chooseMenuItem("workoutDetail.edit", title: "Change this workout", in: app) else { return }
        guard require(app.element("screen.workoutEdit"), in: app, "change mode") else { return }
        var left = 20
        while elements("workoutEdit.takeOut.", in: app).firstMatch.exists, left > 0 {
            let button = elements("workoutEdit.takeOut.", in: app).firstMatch
            if !button.isHittable { app.scrollUp(to: button, maxSwipes: 3) }
            let id = button.identifier
            button.tap()
            _ = app.element(id).waitForNonExistence(timeout: 4)
            left -= 1
        }
        app.buttons["workoutEdit.done"].firstMatch.tap()
        let keep = app.alerts.buttons["Keep editing"].firstMatch
        guard require(keep, in: app, "question about the empty workout") else { return }
        keep.tap()
        XCTAssertTrue(app.element("screen.workoutEdit").exists)
        app.buttons["workoutEdit.done"].firstMatch.tap()
        let delete = app.alerts.buttons["Delete workout"].firstMatch
        guard require(delete, in: app, "Delete workout") else { return }
        delete.tap()
        XCTAssertTrue(app.waitForProbe("workouts", "23"), "probe: \(app.probe())")
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo") else { return }
        undo.tap()
        XCTAssertTrue(app.waitForProbe("workouts", "24"), "probe: \(app.probe())")
        guard openDetail(of: "Upper B, Wednesday, March 11", in: app) else { return }
        XCTAssertEqual(app.element("workoutDetail.sets").value as? String, sets, "Every set is back")
    }

    // MARK: Change and repeat

    @MainActor
    func testChangeAndRepeat() throws {
        guard let app = openHistory(UITestLaunch(language: .english, data: .history)) else { return }
        guard openDetail(of: "Lower A, Monday, March 9", in: app) else { return }
        let before = app.element("workoutDetail.sets").value as? String ?? ""
        guard let count = Int(before) else { return XCTFail("sets: \(before)") }

        // A change that is thrown away leaves the workout as it was.
        guard chooseMenuItem("workoutDetail.edit", title: "Change this workout", in: app) else { return }
        guard require(app.element("screen.workoutEdit"), in: app, "change mode") else { return }
        let tick = elements("workoutEdit.tick.", in: app).firstMatch
        guard require(tick, in: app, "tick of the first set") else { return }
        tick.tap()
        attachScreenshot(named: "history-en-light-edit")
        app.buttons["workoutEdit.cancel"].firstMatch.tap()
        let discard = app.buttons["Throw away"].firstMatch
        guard require(discard, in: app, "Throw away") else { return }
        discard.tap()
        XCTAssertTrue(app.element("screen.workoutDetail").waitForExistence(timeout: 8))
        XCTAssertTrue(wait { app.element("workoutDetail.sets").value as? String == before })

        // A set is changed: one repetition more, stored at once.
        guard chooseMenuItem("workoutDetail.edit", title: "Change this workout", in: app) else { return }
        let set = elements("workoutEdit.set.", in: app).firstMatch
        guard require(set, in: app, "first set") else { return }
        let old = set.label
        set.tap()
        guard require(app.element("pastSet.sheet"), in: app, "change a set") else { return }
        XCTAssertFalse(app.element("pastSet.kind").exists, "Kind and question are closed")
        attachScreenshot(named: "history-en-light-change-set")
        app.buttons["pastSet.more"].firstMatch.tap()
        XCTAssertTrue(app.element("pastSet.kind").waitForExistence(timeout: 5))
        attachReducedScreenshot(named: "history-en-light-change-set-more")
        app.buttons["pastSet.more"].firstMatch.tap()
        app.element("setNumbers.reps").tap()
        let field = app.textFields.firstMatch
        guard require(field, in: app, "repetitions field") else { return }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "7")
        app.alerts.buttons["Done"].firstMatch.tap()
        app.buttons["pastSet.save"].firstMatch.tap()
        XCTAssertTrue(wait { set.label != old }, "The set shows the new repetitions: \(set.label)")

        // A set that is not ticked goes with Done, after a question.
        elements("workoutEdit.tick.", in: app).firstMatch.tap()
        app.buttons["workoutEdit.done"].firstMatch.tap()
        let confirm = app.alerts.buttons["Save without these sets"].firstMatch
        guard require(confirm, in: app, "question about the open set") else { return }
        confirm.tap()
        XCTAssertTrue(app.element("screen.workoutDetail").waitForExistence(timeout: 8))
        XCTAssertTrue(wait { app.element("workoutDetail.sets").value as? String == String(count - 1) })

        guard chooseMenuItem("workoutDetail.repeat", title: "Do it again", in: app) else { return }
        XCTAssertTrue(app.element("screen.workout").waitForExistence(timeout: 10), "The workout opens")
        attachReducedScreenshot(named: "history-en-light-repeated")
    }
}
