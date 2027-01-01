import XCTest

/// The Today tab (docs/DESIGN.md 6.1): the workout that is due, its menu and its list, the open workout,
/// rest and done days, walks and runs, and the states without a plan.
///
/// The clock is frozen. With the seeded history (`data: .history`) and Sunday as the first day of the
/// week, Sunday 15 March 2026 is the day of Upper A with nothing done yet that week, and Tuesday
/// 17 March is a rest day after Upper A and Lower A, with Upper B next.
final class TodayUITests: XCTestCase {
    /// Sunday 15 March 2026, 09:30 UTC: Upper A is due.
    private static let dueDay = "2026-03-15T09:30:00Z"
    /// Tuesday 17 March 2026, 09:30 UTC: a rest day; Upper B is tomorrow.
    private static let restDay = "2026-03-17T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches and waits for the Today screen, the tab the app opens on.
    @MainActor
    private func openToday(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.element("screen.today"), in: app, "Today screen", timeout: Self.launchTimeout) else { return nil }
        return app
    }

    /// Scrolls the screen until `element` can be tapped.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        if element.waitForExistence(timeout: 5), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: 10) { return true }
        return require(element, in: app, what) && element.isHittable
    }

    private func value(of element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    /// Leaves the workout screen, so the tabs show again.
    @MainActor
    private func minimiseWorkout(in app: XCUIApplication) -> Bool {
        let minimise = app.buttons["workout.minimise"].firstMatch
        guard require(minimise, in: app, "minimise button") else { return false }
        minimise.tap()
        // Today says it itself: the bar of the open workout stands on the other two tabs only.
        guard require(app.buttons["today.resume"].firstMatch, in: app, "Today with the open workout") else { return false }
        XCTAssertFalse(app.element("workout.miniBar").exists, "No bar on Today")
        return true
    }

    /// Opens the "…" menu beside Start and returns the item whose label begins with `label`.
    @MainActor
    private func menuItem(_ label: String, in app: XCUIApplication) -> XCUIElement? {
        let more = app.buttons["today.more"].firstMatch
        guard require(more, in: app, "the menu beside Start") else { return nil }
        more.tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        return require(item, in: app, "menu item \(label)") ? item : nil
    }

    @MainActor
    private func listRow(_ index: Int, _ direction: String, in app: XCUIApplication) -> XCUIElement {
        app.element("today.preview.exercise.\(index).\(direction)")
    }

    // MARK: Due day

    /// The workout of the day: headline, size, one line of news, Start and the week.
    @MainActor
    func testDueDayInEnglish() throws {
        guard let app = openToday(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.dueDay)) else { return }
        let date = app.element("screen.today").label
        XCTAssertTrue(date.contains("Sunday") && date.contains("March") && date.contains("15"), "date: \(date)")
        XCTAssertEqual(app.element("today.title").label, "Upper A")
        XCTAssertTrue(app.element("today.summary").label.hasPrefix("7 exercises"), app.element("today.summary").label)
        XCTAssertTrue(app.element("today.news").label.contains("Triceps Pushdown"), app.element("today.news").label)
        XCTAssertTrue(app.element("today.news").label.contains("22.5"), app.element("today.news").label)

        let upperA = app.buttons["today.week.0.open"].firstMatch
        guard require(upperA, in: app, "Upper A in the week") else { return }
        XCTAssertEqual(upperA.label, "Upper A, Sunday, Today, not done")
        XCTAssertEqual(app.buttons["today.week.1.open"].firstMatch.label, "Lower A, Monday, not done")
        XCTAssertGreaterThanOrEqual(upperA.frame.height, 44)
        XCTAssertGreaterThanOrEqual(upperA.frame.width, 44)

        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start") else { return }
        XCTAssertEqual(start.label, "Start")
        XCTAssertTrue(start.isHittable)
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        XCTAssertTrue(upperA.isHittable, "The whole day fits one screen")
        XCTAssertFalse(app.buttons["today.resume"].firstMatch.exists)
        attachScreenshot(named: "today-en-light-due")
    }

    /// The same day in Hebrew and dark: right to left, and the list of the workout.
    @MainActor
    func testDueDayInHebrewDark() throws {
        guard let app = openToday(UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.dueDay)) else { return }
        let upperA = app.buttons["today.week.0.open"].firstMatch
        guard require(upperA, in: app, "Upper A in the week") else { return }
        XCTAssertTrue(upperA.label.contains("היום"), "label: \(upperA.label)")
        let lowerA = app.buttons["today.week.1.open"].firstMatch
        XCTAssertGreaterThan(upperA.frame.midX, lowerA.frame.midX, "The week runs from right to left in Hebrew")
        XCTAssertEqual(app.buttons["today.startWorkout"].firstMatch.label, "מתחילים")
        attachScreenshot(named: "today-he-dark-due")

        app.element("today.summary").tap()
        guard require(app.element("today.preview.sheet"), in: app, "the list of the workout") else { return }
        let pushdown = listRow(6, "increase", in: app)
        XCTAssertTrue(app.scrollUp(to: pushdown))
        XCTAssertTrue(pushdown.label.contains("22.5"), pushdown.label)
        attachReducedScreenshot(named: "today-he-dark-preview")
    }

    @MainActor
    func testDueDayAtTheLargestTextSize() throws {
        guard let app = openToday(
            UITestLaunch(language: .english, appearance: .light, textSize: .accessibilityXXXL, data: .history, now: Self.dueDay)
        ) else { return }
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start") else { return }
        XCTAssertTrue(start.isHittable, "Start stays above the tab bar at the largest text size")
        XCTAssertTrue(app.buttons["today.more"].firstMatch.isHittable, "The menu is at the top")
        attachReducedScreenshot(named: "today-en-ax-due")
        let upperA = app.buttons["today.week.0.open"].firstMatch
        XCTAssertTrue(app.scrollUp(to: upperA, maxSwipes: 12))
        attachReducedScreenshot(named: "today-en-ax-due-week")
    }

    /// Without history nothing is claimed about last time.
    @MainActor
    func testDueDayWithoutHistoryStartsLight() throws {
        guard let app = openToday(UITestLaunch(language: .english, appearance: .light, now: Self.dueDay)) else { return }
        XCTAssertEqual(app.probe()["workouts"], "0", "probe: \(app.probe())")
        XCTAssertTrue(app.element("today.news").label.contains("Your first workout: start light"), app.element("today.news").label)
        attachReducedScreenshot(named: "today-en-light-nohistory")

        app.element("today.summary").tap()
        let first = listRow(0, "firstTime", in: app)
        guard require(first, in: app, "first exercise without history") else { return }
        XCTAssertTrue(first.label.contains("Not done yet"), first.label)
        XCTAssertFalse(first.label.contains("Last time"), first.label)
        // A row of the list opens how to do the exercise, and leads back.
        first.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "how to do it") else { return }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
    }

    /// Before the first finished workout a rest day of the plan offers the next workout: nobody is told to rest.
    @MainActor
    func testFirstWorkoutOnAnyDay() throws {
        for launch in [
            UITestLaunch(language: .english, appearance: .light, now: Self.restDay),
            UITestLaunch(language: .hebrew, appearance: .dark, now: Self.restDay),
            UITestLaunch(language: .english, textSize: .accessibilityXXXL, now: Self.restDay),
            UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, now: Self.restDay),
        ] {
            guard let app = openToday(launch) else { return }
            XCTAssertEqual(app.element("today.title").label, "Upper B")
            XCTAssertTrue(app.element("today.bodyParts").exists, "What it trains")
            let start = app.buttons["today.startWorkout"].firstMatch
            XCTAssertTrue(start.exists && start.isHittable, "Start is in sight")
            attachReducedScreenshot(named: "today-\(launch.tag)-first-workout")
            app.terminate()
        }
    }

    // MARK: The menu

    /// "Take it easy today" takes the increase out, and is still on after a relaunch.
    @MainActor
    func testTakeItEasyChangesTheSuggestion() throws {
        let launch = UITestLaunch(language: .english, data: .history, now: Self.dueDay)
        guard let app = openToday(launch) else { return }
        guard let easy = menuItem("Take it easy today", in: app) else { return }
        attachReducedScreenshot(named: "today-en-light-menu")
        easy.tap()
        let news = app.element("today.news")
        let eased = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'no added weight'"), object: news)
        XCTAssertEqual(XCTWaiter().wait(for: [eased], timeout: 10), .completed, news.label)
        attachReducedScreenshot(named: "today-en-light-easy")

        app.element("today.summary").tap()
        guard require(listRow(6, "hold", in: app), in: app, "the increase became a hold") else { return }
        XCTAssertFalse(listRow(6, "increase", in: app).exists)

        app.terminate()
        var again = launch
        again.keepsData = true
        guard let relaunched = openToday(again) else { return }
        XCTAssertTrue(relaunched.element("today.news").label.contains("no added weight"))
        guard let off = menuItem("Take it easy today", in: relaunched) else { return }
        off.tap()
        let back = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Triceps'"), object: relaunched.element("today.news"))
        XCTAssertEqual(XCTWaiter().wait(for: [back], timeout: 10), .completed)
    }

    /// The weight sheet from the menu; after a weigh-in the menu does not offer it again.
    @MainActor
    func testWeighInFromTheMenu() throws {
        guard let app = openToday(UITestLaunch(language: .english, data: .history, now: Self.dueDay)) else { return }
        guard let stored = Int(app.probe()["measurements"] ?? "") else {
            XCTFail("The probe reports the number of measurements: \(app.probe())")
            return
        }
        guard let weigh = menuItem("Weigh in", in: app) else { return }
        weigh.tap()
        let field = app.textFields["logWeight.value"].firstMatch
        guard require(field, in: app, "weight field") else { return }
        field.tap()
        field.typeText("81.4")
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "probe: \(app.probe())")

        guard menuItem("Add a walk or run", in: app) != nil else { return }
        XCTAssertFalse(app.buttons["Weigh in"].exists, "No second weigh-in today")
    }

    // MARK: Rest day

    /// A rest day names the next workout, logs a walk, and lets it be deleted with Undo.
    @MainActor
    func testRestDayInEnglish() throws {
        guard let app = openToday(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.restDay)) else { return }
        XCTAssertEqual(app.element("today.title").label, "Rest day")
        XCTAssertEqual(app.element("today.summary").label, "Two workouts done, two to go.")
        XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists)
        XCTAssertEqual(app.buttons["today.week.0.done"].firstMatch.label, "Upper A, Sunday, Done")
        XCTAssertEqual(app.buttons["today.week.2.open"].firstMatch.label, "Upper B, Wednesday, not done")

        let next = app.buttons["today.next"].firstMatch
        guard require(next, in: app, "next workout") else { return }
        XCTAssertTrue(next.label.contains("Upper B") && next.label.contains("tomorrow"), next.label)
        attachScreenshot(named: "today-en-light-rest")

        next.tap()
        guard require(app.element("today.preview.sheet"), in: app, "the list") else { return }
        attachReducedScreenshot(named: "today-en-light-preview")
        app.buttons["sheet.close"].firstMatch.tap()
        XCTAssertTrue(app.element("today.preview.sheet").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "Looking at a list starts nothing")

        app.buttons["today.logCardio"].firstMatch.tap()
        let save = app.buttons["cardio.save"].firstMatch
        guard require(save, in: app, "walk or run sheet") else { return }
        app.element("cardio.minutes").tap()
        let minutes = app.alerts.textFields.firstMatch
        guard require(minutes, in: app, "minutes field") else { return }
        minutes.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "30")
        app.alerts.buttons["Done"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "today-en-light-cardio-sheet")
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        let entry = app.buttons["today.cardio.0"].firstMatch
        guard reveal(entry, in: app, "today's walk") else { return }
        XCTAssertTrue(entry.label.contains("30 minutes"), entry.label)
        attachReducedScreenshot(named: "today-en-light-rest-walk")

        entry.tap()
        let delete = app.buttons["cardio.delete"].firstMatch
        XCTAssertTrue(app.scrollUp(to: delete))
        delete.tap()
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "undo toast") else { return }
        XCTAssertTrue(entry.waitForNonExistence(timeout: 5), "The entry is gone")
        attachReducedScreenshot(named: "today-en-light-undo")
        undo.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "Undo brings the entry back")
    }

    @MainActor
    func testRestDayInHebrew() throws {
        guard let app = openToday(UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.restDay)) else { return }
        XCTAssertEqual(app.element("today.title").label, "יום מנוחה")
        let next = app.buttons["today.next"].firstMatch
        guard require(next, in: app, "next workout") else { return }
        XCTAssertTrue(next.label.contains("מחר"), next.label)
        attachScreenshot(named: "today-he-dark-rest")

        app.terminate()
        guard let large = openToday(
            UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .history, now: Self.restDay)
        ) else { return }
        attachReducedScreenshot(named: "today-he-ax-rest")
        XCTAssertTrue(large.scrollUp(to: large.buttons["today.next"].firstMatch, maxSwipes: 12))
    }

    // MARK: Starting and the open workout

    @MainActor
    func testStartAndContinue() throws {
        guard let app = openToday(UITestLaunch(language: .english, data: .history, now: Self.dueDay)) else { return }
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start") else { return }
        start.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen after Start") else { return }
        guard minimiseWorkout(in: app) else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "1"), "probe: \(app.probe())")

        let resume = app.buttons["today.resume"].firstMatch
        XCTAssertEqual(resume.label, "Continue")
        XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists, "No second workout can be started")
        XCTAssertFalse(app.buttons["today.more"].firstMatch.exists)
        XCTAssertTrue(app.element("today.summary").label.hasPrefix("0 of "), app.element("today.summary").label)
        XCTAssertTrue(app.element("today.news").label.contains("Next: "), app.element("today.news").label)
        XCTAssertEqual(app.buttons["today.week.0.inProgress"].firstMatch.label, "Upper A, Sunday, Open")
        attachScreenshot(named: "today-en-light-open")

        // Another day's list explains why it cannot start now.
        app.buttons["today.week.1.open"].firstMatch.tap()
        guard require(app.element("today.preview.sheet"), in: app, "the list") else { return }
        XCTAssertTrue(app.element("today.preview.blocked").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["today.preview.start"].firstMatch.exists, "One workout at a time")
        app.buttons["today.preview.resume"].firstMatch.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen after Continue") else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "1")
    }

    /// Any workout of the week can be started on any day, from its list.
    @MainActor
    func testStartADifferentWorkoutFromTheWeek() throws {
        guard let app = openToday(UITestLaunch(language: .english, data: .history, now: Self.dueDay)) else { return }
        app.buttons["today.week.1.open"].firstMatch.tap()
        guard require(app.element("today.preview.sheet"), in: app, "the list") else { return }
        XCTAssertTrue(app.staticTexts["Lower A"].firstMatch.exists)
        XCTAssertEqual(app.probe()["openWorkouts"], "0")
        let start = app.buttons["today.preview.start"].firstMatch
        guard require(start, in: app, "Start in the list") else { return }
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        start.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen") else { return }
        guard minimiseWorkout(in: app) else { return }
        XCTAssertEqual(app.buttons["today.week.1.inProgress"].firstMatch.label, "Lower A, Monday, Open")
        XCTAssertTrue(app.buttons["today.week.0.open"].firstMatch.exists, "Upper A is still not done")
    }

    // MARK: Without a plan

    /// An own, empty plan: Today asks what to train, and offers the example, the plan and a free workout.
    @MainActor
    func testEmptyPlan() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "first start", timeout: Self.launchTimeout) else { return }
        app.buttons["onboarding.own"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs") else { return }
        XCTAssertTrue(app.element("screen.plan").waitForExistence(timeout: 10), "Build my own opens the plan")
        XCTAssertTrue(app.openTab(.today))
        XCTAssertEqual(app.element("today.title").label.replacingOccurrences(of: "\n", with: " "), "What are we training?")
        XCTAssertTrue(app.waitForProbe("planDays", "0"), "probe: \(app.probe())")
        XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists)
        attachScreenshot(named: "today-en-light-empty-plan")

        app.buttons["today.example"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("planDays", "4"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["activePlans"], "1")
    }

    /// All four workouts of the week are done.
    @MainActor
    func testWeekDone() throws {
        let weekend = "2026-03-20T09:30:00Z"
        for launch in [
            UITestLaunch(language: .english, appearance: .light, data: .history, now: weekend),
            UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: weekend),
        ] {
            guard let app = openToday(launch) else { return }
            XCTAssertEqual(app.element("today.title").label, launch.language.code == "en" ? "Week done" : "השבוע הושלם")
            XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists)
            attachReducedScreenshot(named: "today-\(launch.tag)-week-done")
            app.terminate()
        }
    }

    /// Without a plan day: Today says so, and "Train without a plan" goes straight to the exercises.
    @MainActor
    func testTrainWithoutAPlanOpensTheExercises() throws {
        let app = launchApp(UITestLaunch(language: .english, appearance: .light, data: .onboarding, now: Self.dueDay))
        guard require(app.buttons["onboarding.own"].firstMatch, in: app, "first start", timeout: Self.launchTimeout) else { return }
        app.buttons["onboarding.own"].firstMatch.tap()
        XCTAssertTrue(app.openTab(.today), "An own plan starts on Plan")
        guard require(app.element("screen.today"), in: app, "Today") else { return }
        attachReducedScreenshot(named: "today-en-light-no-plan")
        let train = app.buttons["today.withoutPlan"].firstMatch
        guard reveal(train, in: app, "train without a plan") else { return }
        train.tap()
        let close = app.buttons["exercisePicker.cancel"].firstMatch
        guard require(close, in: app, "the exercises") else { return }
        attachReducedScreenshot(named: "today-en-light-no-plan-exercises")
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.'")).firstMatch.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.element("workout.exerciseName").waitForExistence(timeout: 5), "The workout has its exercise")
        attachReducedScreenshot(named: "today-en-light-no-plan-workout")
    }
}
