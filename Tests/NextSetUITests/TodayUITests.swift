import XCTest

/// The Today tab (docs/DESIGN.md 4.1, docs/SPEC.md "Today"): the workout that is due with its
/// suggestions, the rest day, the week strip and its preview sheet, starting and resuming a workout,
/// the "not feeling well" switch and the quick logs.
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

    /// Flips the "not feeling well" switch and waits until it reports `value`. The shared
    /// `flipSwitch` reads the value at once, and the switch can be missing from the accessibility
    /// tree for a moment while the screen recomputes.
    @MainActor
    private func flipNotFeelingWell(in app: XCUIApplication, to value: String) -> Bool {
        let toggle = app.switches["today.notFeelingWell"].firstMatch
        let inner = toggle.switches.firstMatch
        if inner.exists {
            inner.tap()
        } else {
            toggle.tap()
        }
        let flipped = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND value == %@", value),
            object: toggle
        )
        return XCTWaiter().wait(for: [flipped], timeout: 10) == .completed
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

    // MARK: Due day

    /// The workout of the day with last results and suggestions, the week strip, the pinned Start
    /// button and the quick weight row.
    @MainActor
    func testDueDayInEnglish() throws {
        guard let app = openToday(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.dueDay)) else { return }
        let title = app.element("screen.today").label
        XCTAssertTrue(title.contains("Sunday") && title.contains("March") && title.contains("15"), "title: \(title)")

        // Week strip: four workouts, none done yet, today's first.
        let upperA = app.buttons["today.week.0.open"].firstMatch
        guard require(upperA, in: app, "Upper A in the week strip") else { return }
        XCTAssertEqual(upperA.label, "Upper A, Sunday, Today, Open")
        XCTAssertEqual(app.buttons["today.week.1.open"].firstMatch.label, "Lower A, Monday, Open")
        XCTAssertEqual(app.buttons["today.week.2.open"].firstMatch.label, "Upper B, Wednesday, Open")
        XCTAssertEqual(app.buttons["today.week.3.open"].firstMatch.label, "Lower B, Thursday, Open")
        XCTAssertGreaterThanOrEqual(upperA.frame.height, 44, "A week tile is at least 44 pt high")
        XCTAssertGreaterThanOrEqual(upperA.frame.width, 44)

        // The exercises of Upper A: six holds and one increase, each with its last result.
        let first = app.element("today.exercise.0.hold")
        guard require(first, in: app, "first exercise of the due card") else { return }
        XCTAssertFalse(first.label.isEmpty, "The row is named after its exercise")
        XCTAssertTrue(value(of: first).contains("Last time"), "value: \(value(of: first))")
        let pushdown = app.element("today.exercise.6.increase")
        guard require(pushdown, in: app, "the exercise with an increase") else { return }
        XCTAssertTrue(pushdown.label.contains("Triceps Pushdown"), "label: \(pushdown.label)")
        XCTAssertTrue(value(of: pushdown).contains("22.5"), "The suggestion is 22.5 kg: \(value(of: pushdown))")
        XCTAssertFalse(app.element("today.increaseNotice").exists, "One increase needs no notice")

        // Start is pinned above the tab bar.
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start workout") else { return }
        XCTAssertEqual(start.label, "Start workout")
        XCTAssertTrue(start.isHittable, "Start can be tapped without scrolling")
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        XCTAssertLessThan(start.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "Start is above the tab bar")
        XCTAssertFalse(app.buttons["today.resume"].firstMatch.exists)
        XCTAssertFalse(app.buttons["today.logCardio"].firstMatch.exists, "Cardio is offered on rest days")
        attachReducedScreenshot(named: "today-en-light-due")

        // Further down: the switch and the weight row.
        let weight = app.buttons["today.logWeight"].firstMatch
        guard reveal(weight, in: app, "Log today's weight") else { return }
        XCTAssertEqual(weight.label, "Log today's weight")
        XCTAssertGreaterThanOrEqual(weight.frame.height, 44)
        XCTAssertTrue(app.switches["today.notFeelingWell"].firstMatch.exists)
        attachReducedScreenshot(named: "today-en-light-due-bottom")

        // The weight sheet; after a weigh-in the row is gone.
        guard let stored = Int(app.probe()["measurements"] ?? "") else {
            XCTFail("The probe reports the number of measurements: \(app.probe())")
            return
        }
        weight.tap()
        let field = app.textFields["logWeight.value"].firstMatch
        guard require(field, in: app, "weight field") else { return }
        field.tap()
        field.typeText("81.4")
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "One more measurement is stored: \(app.probe())")
        XCTAssertTrue(weight.waitForNonExistence(timeout: 5), "No weight row after today's weigh-in")
    }

    /// The same day in Hebrew and dark mode: right to left, numbers left to right.
    @MainActor
    func testDueDayInHebrewDark() throws {
        guard let app = openToday(UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.dueDay)) else { return }
        let upperA = app.buttons["today.week.0.open"].firstMatch
        guard require(upperA, in: app, "Upper A in the week strip") else { return }
        XCTAssertTrue(upperA.label.contains("היום"), "label: \(upperA.label)")
        XCTAssertTrue(upperA.label.contains("פתוח"), "label: \(upperA.label)")
        let lowerA = app.buttons["today.week.1.open"].firstMatch
        XCTAssertGreaterThan(upperA.frame.midX, lowerA.frame.midX, "The week runs from right to left in Hebrew")

        let pushdown = app.element("today.exercise.6.increase")
        guard require(pushdown, in: app, "the exercise with an increase") else { return }
        XCTAssertTrue(value(of: pushdown).contains("22.5"), "value: \(value(of: pushdown))")
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start workout") else { return }
        XCTAssertEqual(start.label, "התחל אימון")
        attachReducedScreenshot(named: "today-he-dark-due")

        let toggle = app.switches["today.notFeelingWell"].firstMatch
        guard reveal(toggle, in: app, "not feeling well switch") else { return }
        app.swipeUp()
        XCTAssertTrue(toggle.label.contains("לא מרגישים טוב"), "label: \(toggle.label)")
        attachReducedScreenshot(named: "today-he-dark-due-bottom")

        // The preview sheet of another day.
        var swipes = 0
        while !(lowerA.exists && lowerA.isHittable) && swipes < 10 {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        lowerA.tap()
        guard require(app.element("today.preview.sheet"), in: app, "preview sheet") else { return }
        XCTAssertEqual(app.buttons["today.preview.start"].firstMatch.label, "התחל אימון")
        attachReducedScreenshot(named: "today-he-dark-preview")
    }

    /// The due day at the largest text size: nothing is cut off and Start stays reachable.
    @MainActor
    func testDueDayAtTheLargestTextSize() throws {
        guard let app = openToday(
            UITestLaunch(language: .english, appearance: .light, textSize: .accessibilityXXXL, data: .history, now: Self.dueDay)
        ) else { return }
        let upperA = app.buttons["today.week.0.open"].firstMatch
        guard require(upperA, in: app, "Upper A in the week strip") else { return }
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start workout") else { return }
        XCTAssertTrue(start.isHittable, "Start can be tapped at the largest text size")
        attachReducedScreenshot(named: "today-en-ax-due")

        let pushdown = app.element("today.exercise.6.increase")
        guard reveal(pushdown, in: app, "the exercise with an increase") else { return }
        attachReducedScreenshot(named: "today-en-ax-due-exercises")

        let toggle = app.switches["today.notFeelingWell"].firstMatch
        guard reveal(toggle, in: app, "not feeling well switch") else { return }
        attachReducedScreenshot(named: "today-en-ax-due-bottom")
    }

    /// Without history every exercise is new: no last result, a light start and the reason for it.
    @MainActor
    func testDueDayWithoutHistoryStartsLight() throws {
        guard let app = openToday(UITestLaunch(language: .english, appearance: .light, now: Self.dueDay)) else { return }
        XCTAssertEqual(app.probe()["workouts"], "0", "probe: \(app.probe())")
        let first = app.element("today.exercise.0.firstTime")
        guard require(first, in: app, "first exercise without history") else { return }
        XCTAssertTrue(value(of: first).contains("No history yet"), "value: \(value(of: first))")
        XCTAssertFalse(value(of: first).contains("Last time"), "Nothing was done before: \(value(of: first))")
        XCTAssertFalse(app.element("today.increaseNotice").exists)
        XCTAssertTrue(app.buttons["today.startWorkout"].firstMatch.isHittable)
        attachReducedScreenshot(named: "today-en-light-nohistory")

        app.terminate()
        guard let hebrew = openToday(UITestLaunch(language: .hebrew, appearance: .light, now: Self.dueDay)) else { return }
        guard require(hebrew.element("today.exercise.0.firstTime"), in: hebrew, "first exercise without history, Hebrew") else { return }
        attachReducedScreenshot(named: "today-he-light-nohistory")
    }

    // MARK: Rest day

    /// A rest day names the next workout, shows what is done this week, lets any open workout start
    /// and logs cardio.
    @MainActor
    func testRestDayInEnglish() throws {
        guard let app = openToday(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.restDay)) else { return }
        let title = app.element("screen.today").label
        XCTAssertTrue(title.contains("Tuesday") && title.contains("17"), "title: \(title)")
        guard require(app.element("today.restDay"), in: app, "rest day card") else { return }
        XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists, "Nothing is due on a rest day")

        XCTAssertEqual(app.buttons["today.week.0.done"].firstMatch.label, "Upper A, Sunday, Completed")
        XCTAssertEqual(app.buttons["today.week.1.done"].firstMatch.label, "Lower A, Monday, Completed")
        XCTAssertEqual(app.buttons["today.week.2.open"].firstMatch.label, "Upper B, Wednesday, Open")
        XCTAssertEqual(app.buttons["today.week.3.open"].firstMatch.label, "Lower B, Thursday, Open")

        let next = app.buttons["today.next"].firstMatch
        guard require(next, in: app, "next workout") else { return }
        XCTAssertEqual(next.label, "Next workout, Upper B, Tomorrow")
        XCTAssertGreaterThanOrEqual(next.frame.height, 44)
        attachReducedScreenshot(named: "today-en-light-rest")

        // The next workout's preview: three increases bring the notice of progression rule 7.
        next.tap()
        guard require(app.element("today.preview.sheet"), in: app, "preview sheet") else { return }
        XCTAssertTrue(app.element("today.preview.increaseNotice").waitForExistence(timeout: 5), "More than two increases are flagged")
        XCTAssertTrue(app.buttons["today.preview.start"].firstMatch.isEnabled)
        attachReducedScreenshot(named: "today-en-light-rest-preview")
        app.buttons["today.preview.close"].firstMatch.tap()
        XCTAssertTrue(app.element("today.preview.sheet").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "Looking at a preview starts nothing")

        // Any open workout can start today.
        let other = app.buttons["today.other.0"].firstMatch
        guard reveal(other, in: app, "start another workout") else { return }
        XCTAssertEqual(other.label, "Upper B, Wednesday")
        XCTAssertTrue(app.buttons["today.other.1"].firstMatch.exists, "Lower B is offered too")

        // Cardio: only the minutes are known.
        let cardio = app.buttons["today.logCardio"].firstMatch
        guard reveal(cardio, in: app, "Log cardio") else { return }
        XCTAssertEqual(cardio.label, "Log cardio")
        cardio.tap()
        guard require(app.element("todayCardio.sheet"), in: app, "cardio sheet") else { return }
        let minutes = app.textFields["todayCardio.minutes"].firstMatch
        guard require(minutes, in: app, "minutes field") else { return }
        let save = app.buttons["todayCardio.save"].firstMatch
        XCTAssertTrue(save.isEnabled, "Every field may stay empty")
        minutes.tap()
        minutes.typeText("30")
        let typed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '30'"), object: minutes)
        XCTAssertEqual(XCTWaiter().wait(for: [typed], timeout: 5), .completed, "The field shows what was typed: \(value(of: minutes))")
        XCTAssertTrue(save.isEnabled)
        attachReducedScreenshot(named: "today-en-light-cardio-sheet")
        save.tap()
        XCTAssertTrue(app.element("todayCardio.sheet").waitForNonExistence(timeout: 5))

        let entry = app.element("today.cardio.0")
        guard reveal(entry, in: app, "today's cardio entry") else { return }
        XCTAssertTrue(entry.label.contains("30"), "label: \(entry.label)")
        XCTAssertFalse(entry.label.contains("km/h"), "An unknown speed is not shown: \(entry.label)")
        attachReducedScreenshot(named: "today-en-light-rest-cardio")

        // Deleting it can be undone.
        let delete = app.buttons["today.cardio.0.delete"].firstMatch
        guard reveal(delete, in: app, "delete cardio") else { return }
        XCTAssertEqual(delete.label, "Delete cardio")
        XCTAssertGreaterThanOrEqual(delete.frame.height, 44)
        XCTAssertGreaterThanOrEqual(delete.frame.width, 44)
        delete.tap()
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "undo toast") else { return }
        XCTAssertTrue(entry.waitForNonExistence(timeout: 5), "The entry is gone")
        undo.tap()
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "Undo brings the entry back")
    }

    /// The rest day in Hebrew, light and at the largest text size.
    @MainActor
    func testRestDayInHebrew() throws {
        guard let app = openToday(UITestLaunch(language: .hebrew, appearance: .light, data: .history, now: Self.restDay)) else { return }
        guard require(app.element("today.restDay"), in: app, "rest day card") else { return }
        let done = app.buttons["today.week.0.done"].firstMatch
        guard require(done, in: app, "Upper A done") else { return }
        XCTAssertTrue(done.label.contains("בוצע"), "label: \(done.label)")
        let next = app.buttons["today.next"].firstMatch
        guard require(next, in: app, "next workout") else { return }
        XCTAssertTrue(next.label.contains("מחר"), "label: \(next.label)")
        attachReducedScreenshot(named: "today-he-light-rest")

        let cardio = app.buttons["today.logCardio"].firstMatch
        guard reveal(cardio, in: app, "Log cardio") else { return }
        XCTAssertEqual(cardio.label, "תעד אירובי")
        attachReducedScreenshot(named: "today-he-light-rest-bottom")
        cardio.tap()
        guard require(app.element("todayCardio.sheet"), in: app, "cardio sheet") else { return }
        attachReducedScreenshot(named: "today-he-light-cardio-sheet")
        app.buttons["todayCardio.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("todayCardio.sheet").waitForNonExistence(timeout: 5))

        // The same screen in dark mode at the largest text size.
        app.terminate()
        guard let large = openToday(
            UITestLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL, data: .history, now: Self.restDay)
        ) else { return }
        guard require(large.element("today.restDay"), in: large, "rest day card at the largest text size") else { return }
        attachReducedScreenshot(named: "today-he-dark-ax-rest")
        let largeNext = large.buttons["today.next"].firstMatch
        guard reveal(largeNext, in: large, "next workout at the largest text size") else { return }
        attachReducedScreenshot(named: "today-he-dark-ax-rest-next")
    }

    // MARK: Starting

    /// Start on the due card creates the workout and the shell shows it; back on Today the workout is
    /// resumed, not started twice.
    @MainActor
    func testStartWorkoutFromToday() throws {
        guard let app = openToday(UITestLaunch(language: .english, data: .history, now: Self.dueDay)) else { return }
        let start = app.buttons["today.startWorkout"].firstMatch
        guard require(start, in: app, "Start workout") else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "0")
        start.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen after Start") else { return }
        guard minimiseWorkout(in: app) else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "1"), "probe: \(app.probe())")

        // Today now resumes.
        let resume = app.buttons["today.resume"].firstMatch
        guard require(resume, in: app, "Resume workout") else { return }
        XCTAssertEqual(resume.label, "Resume workout")
        XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists, "No second workout can be started")
        let inProgress = app.buttons["today.week.0.inProgress"].firstMatch
        guard require(inProgress, in: app, "Upper A in progress") else { return }
        XCTAssertEqual(inProgress.label, "Upper A, Sunday, Today, In progress")
        let progress = app.element("today.resume.progress")
        guard require(progress, in: app, "sets done so far") else { return }
        XCTAssertTrue(progress.label.hasPrefix("0 of "), "label: \(progress.label)")
        XCTAssertFalse(app.switches["today.notFeelingWell"].firstMatch.exists, "The switch belongs to starting a workout")
        attachReducedScreenshot(named: "today-en-light-resume")

        // Another day's preview explains why it cannot start now.
        app.buttons["today.week.1.open"].firstMatch.tap()
        guard require(app.element("today.preview.sheet"), in: app, "preview sheet") else { return }
        XCTAssertTrue(app.element("today.preview.blocked").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["today.preview.start"].firstMatch.isEnabled, "One workout at a time")
        attachReducedScreenshot(named: "today-en-light-preview-blocked")
        app.buttons["today.preview.close"].firstMatch.tap()
        XCTAssertTrue(app.element("today.preview.sheet").waitForNonExistence(timeout: 5))

        resume.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen after Resume") else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "1", "Resume starts nothing new")
    }

    /// Any workout of the week can be started on any day: the tile opens a preview, Start begins it.
    @MainActor
    func testStartADifferentWorkoutFromTheWeekStrip() throws {
        guard let app = openToday(UITestLaunch(language: .english, data: .history, now: Self.dueDay)) else { return }
        let lowerA = app.buttons["today.week.1.open"].firstMatch
        guard require(lowerA, in: app, "Lower A in the week strip") else { return }
        lowerA.tap()

        guard require(app.element("today.preview.sheet"), in: app, "preview sheet") else { return }
        XCTAssertTrue(app.navigationBars["Lower A"].firstMatch.waitForExistence(timeout: 5), "The sheet is titled with the workout")
        XCTAssertTrue(app.element("today.preview.sheet").label.contains("Open"), "label: \(app.element("today.preview.sheet").label)")
        let firstRow = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'today.preview.exercise.0.'")
        ).firstMatch
        guard require(firstRow, in: app, "first exercise of the preview") else { return }
        XCTAssertTrue(value(of: firstRow).contains("Last time"), "value: \(value(of: firstRow))")
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "A preview is not a workout")
        attachReducedScreenshot(named: "today-en-light-preview")

        let start = app.buttons["today.preview.start"].firstMatch
        guard require(start, in: app, "Start in the preview") else { return }
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        start.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen after Start in the preview") else { return }
        guard minimiseWorkout(in: app) else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "1"), "probe: \(app.probe())")

        // Lower A is the one in progress; Upper A stays open.
        let inProgress = app.buttons["today.week.1.inProgress"].firstMatch
        guard require(inProgress, in: app, "Lower A in progress") else { return }
        XCTAssertEqual(inProgress.label, "Lower A, Monday, In progress")
        XCTAssertTrue(app.buttons["today.week.0.open"].firstMatch.exists, "Upper A is still open")
        XCTAssertTrue(app.buttons["today.resume"].firstMatch.exists)

        // Its preview resumes.
        inProgress.tap()
        let resume = app.buttons["today.preview.resume"].firstMatch
        guard require(resume, in: app, "Resume in the preview") else { return }
        resume.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen after Resume in the preview") else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "1")
    }

    // MARK: Not feeling well

    /// The switch turns the one increase of the day into a hold, says why, and survives a relaunch.
    @MainActor
    func testNotFeelingWellChangesASuggestion() throws {
        let launch = UITestLaunch(language: .english, data: .history, now: Self.dueDay)
        guard let app = openToday(launch) else { return }
        let increase = app.element("today.exercise.6.increase")
        let hold = app.element("today.exercise.6.hold")
        guard require(increase, in: app, "the exercise with an increase") else { return }
        XCTAssertTrue(value(of: increase).contains("22.5"), "value: \(value(of: increase))")
        XCTAssertFalse(hold.exists)

        let toggle = app.switches["today.notFeelingWell"].firstMatch
        guard reveal(toggle, in: app, "not feeling well switch") else { return }
        XCTAssertTrue(toggle.label.contains("Not feeling well"), "label: \(toggle.label)")
        XCTAssertTrue(toggle.label.contains("No increases"), "The switch says what it does: \(toggle.label)")
        XCTAssertEqual(value(of: toggle), "0")
        XCTAssertGreaterThanOrEqual(toggle.frame.height, 44)
        XCTAssertTrue(flipNotFeelingWell(in: app, to: "1"), "The switch is on")

        XCTAssertTrue(hold.waitForExistence(timeout: 5), "The increase became a hold")
        XCTAssertFalse(increase.exists)
        XCTAssertFalse(value(of: hold).contains("22.5"), "No increase is suggested: \(value(of: hold))")
        XCTAssertTrue(value(of: hold).contains("20"), "The weight stays at 20 kg: \(value(of: hold))")
        attachReducedScreenshot(named: "today-en-light-notfeelingwell")

        // The setting is stored: it is still on after a relaunch.
        app.terminate()
        var again = launch
        again.keepsData = true
        guard let relaunched = openToday(again) else { return }
        guard require(relaunched.element("today.exercise.6.hold"), in: relaunched, "hold after a relaunch") else { return }
        let stored = relaunched.switches["today.notFeelingWell"].firstMatch
        guard reveal(stored, in: relaunched, "switch after a relaunch") else { return }
        XCTAssertEqual(value(of: stored), "1")

        // Off again: the increase is back.
        XCTAssertTrue(flipNotFeelingWell(in: relaunched, to: "0"), "The switch is off")
        XCTAssertTrue(relaunched.element("today.exercise.6.increase").waitForExistence(timeout: 5), "The increase is back")
    }

    // MARK: Empty states

    /// A plan without workouts sends the user to the Plan screen.
    @MainActor
    func testPlanWithoutWorkoutsLinksToThePlan() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .onboarding))
        guard require(app.element("onboarding.welcome"), in: app, "onboarding welcome", timeout: Self.launchTimeout) else { return }
        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.plan"), in: app, "onboarding plan step") else { return }
        app.buttons["onboarding.plan.own"].tap()
        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.units"), in: app, "onboarding units step") else { return }
        app.buttons["onboarding.done"].tap()
        guard require(app.element("screen.today"), in: app, "Today after the onboarding") else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "0"), "probe: \(app.probe())")

        let open = app.buttons["today.openPlan"].firstMatch
        guard require(open, in: app, "Go to Plan") else { return }
        XCTAssertEqual(open.label, "Go to Plan")
        XCTAssertTrue(app.staticTexts["No workouts in the plan yet"].exists)
        XCTAssertFalse(app.buttons["today.startWorkout"].firstMatch.exists)
        attachReducedScreenshot(named: "today-en-light-empty-plan")

        open.tap()
        XCTAssertTrue(app.element("screen.plan").waitForExistence(timeout: 10), "The Plan tab opens")
    }
}
