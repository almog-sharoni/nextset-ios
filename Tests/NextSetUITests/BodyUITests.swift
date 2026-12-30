import XCTest

/// The Body tab (docs/DESIGN.md 4.5): the seven-day average with its rates and judgement, the weight
/// chart, logging and editing weigh-ins, the waist and the goal.
///
/// A UI test cannot import LiftCore. The expected numbers therefore come from the `body.probe` element,
/// which exists in UI-testing mode only and reports what LiftCore `Trend` computes for the stored data;
/// the tests compare what the screen shows with it.
final class BodyUITests: XCTestCase {
    /// A fixed "now" for every launch: Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"
    /// Pounds in one kilogram (the international avoirdupois pound).
    private static let poundsPerKilogram = 2.2046226218

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches and opens the Body tab.
    @MainActor
    private func openBody(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        if launch.now == nil {
            launch.now = Self.frozenNow
        }
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openTab(.body), "The Body tab opens")
        guard require(app.element("screen.body"), in: app, "Body screen") else { return nil }
        return app
    }

    /// What LiftCore computes for the stored data, as reported by the Body screen.
    @MainActor
    private func bodyProbe(_ app: XCUIApplication) -> [String: String] {
        let probe = app.element("body.probe")
        guard probe.waitForExistence(timeout: 5) else { return [:] }
        var values: [String: String] = [:]
        for pair in probe.label.split(separator: " ") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                values[String(parts[0])] = String(parts[1])
            }
        }
        return values
    }

    /// Waits until the Body probe reports `value` for `key`.
    @MainActor
    private func waitForBodyProbe(_ app: XCUIApplication, _ key: String, _ value: String, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if bodyProbe(app)[key] == value { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return bodyProbe(app)[key] == value
    }

    /// The first number in a text; the minus sign of the app (U+2212) is read as a minus.
    private func number(in text: String) -> Double? {
        let cleaned = text.replacingOccurrences(of: "\u{2212}", with: "-")
        guard let range = cleaned.range(of: #"[-+]?[0-9]+(\.[0-9]+)?"#, options: .regularExpression) else { return nil }
        return Double(cleaned[range])
    }

    private func value(of element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    /// Scrolls until the element can be tapped, further down first, then back up. Fails the test with a
    /// screenshot and the element tree when it cannot, so that no test can stop half way and pass.
    @MainActor
    private func reveal(
        _ element: XCUIElement,
        in app: XCUIApplication,
        _ what: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Bool {
        if element.waitForExistence(timeout: 2), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: 8) { return true }
        // At the largest text size the screen is well over ten screens high.
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 30 {
            app.swipeDown()
            swipes += 1
        }
        if element.exists && element.isHittable { return true }
        attachScreenshot(named: "unreachable-\(what.replacingOccurrences(of: " ", with: "-"))")
        attachHierarchy(of: app, named: "hierarchy-unreachable")
        XCTFail("\(what) cannot be scrolled into view", file: file, line: line)
        return false
    }

    /// Back to the top of the screen.
    @MainActor
    private func scrollToTop(_ app: XCUIApplication) {
        let top = app.element("body.average")
        var swipes = 0
        while !(top.exists && top.isHittable) && swipes < 12 {
            app.swipeDown(velocity: .fast)
            swipes += 1
        }
    }

    /// The rows of weigh-ins and waist values on screen, top to bottom.
    @MainActor
    private func entryRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "body.entry."))
    }

    /// The wording of a judgement of LiftCore in English.
    private func englishLine(forJudgement judgement: String) -> String? {
        switch judgement {
        case "onTrack": "On track"
        case "fasterThanNeeded": "Faster than needed"
        case "slowerThanNeeded": "Slower than needed"
        case "inRange": "In the goal range"
        default: nil
        }
    }

    /// A screenshot for the review. Reduced (JPEG) unless `full`: the job log has room for 8 MB of
    /// attachments, and a full PNG takes up to 1 MB of it.
    @MainActor
    private func shot(_ name: String, full: Bool = false, scale: CGFloat = 1.5) {
        if full {
            attachScreenshot(named: name)
        } else {
            attachReducedScreenshot(named: name, scale: scale)
        }
    }

    /// Screenshots of the whole screen, top to bottom.
    @MainActor
    private func tour(_ app: XCUIApplication, named name: String, swipes: Int = 4, scale: CGFloat = 1.5) {
        for step in 0...swipes {
            if step > 0 {
                app.swipeUp(velocity: .slow)
            }
            shot("\(name)-\(step)", scale: scale)
        }
    }

    /// Checks the header against the Body probe in the given unit.
    @MainActor
    private func checkHeader(_ app: XCUIApplication, pounds: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let probe = bodyProbe(app)
        let factor = pounds ? Self.poundsPerKilogram : 1
        guard let averageKg = Double(probe["averageKg"] ?? ""),
              let rateKg = Double(probe["rateKg"] ?? ""),
              let neededKg = Double(probe["neededKg"] ?? "")
        else {
            XCTFail("The probe has no average, rate or needed rate: \(probe)", file: file, line: line)
            return
        }
        let average = app.element("body.average")
        guard require(average, in: app, "7-day average") else { return }
        let shownAverage = number(in: value(of: average))
        XCTAssertEqual(shownAverage ?? -1, averageKg * factor, accuracy: 0.0501,
                       "average \(value(of: average)) against \(probe)", file: file, line: line)
        XCTAssertTrue(value(of: average).contains(pounds ? "pounds" : "kilograms"), value(of: average), file: file, line: line)

        let rate = app.element("body.rate")
        let needed = app.element("body.needed")
        XCTAssertEqual(number(in: value(of: rate)) ?? -99, rateKg * factor, accuracy: 0.00501,
                       "rate \(value(of: rate)) against \(probe)", file: file, line: line)
        XCTAssertEqual(number(in: value(of: needed)) ?? -99, neededKg * factor, accuracy: 0.00501,
                       "needed \(value(of: needed)) against \(probe)", file: file, line: line)
        XCTAssertTrue(value(of: rate).contains(pounds ? "lb" : "kg"), value(of: rate), file: file, line: line)
        XCTAssertTrue(value(of: needed).contains(pounds ? "lb" : "kg"), value(of: needed), file: file, line: line)
    }

    // MARK: Header, chart and entries

    /// The header shows LiftCore's numbers for the seeded history; the chart has its legend, a period
    /// picker and a selection; the entries are listed newest first with the approximate one marked.
    @MainActor
    func testHeaderChartAndEntriesInEnglish() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        let probe = bodyProbe(app)
        XCTAssertEqual(probe["weighIns"], "21", "probe: \(probe)")

        // Header.
        XCTAssertEqual(app.element("body.average").label, "7-day average")
        checkHeader(app, pounds: false)
        let judgement = app.element("body.judgement")
        guard require(judgement, in: app, "judgement line") else { return }
        let expectedLine = englishLine(forJudgement: probe["judgement"] ?? "")
        XCTAssertNotNil(expectedLine, "The seeded history is enough to judge: \(probe)")
        XCTAssertEqual(judgement.label, expectedLine)
        XCTAssertFalse(app.element("body.missing.0").exists, "Nothing is missing")
        let basis = app.element("body.basis").label
        XCTAssertTrue(basis.contains(probe["currentWeighIns"] ?? "?"), "basis: \(basis), probe: \(probe)")
        XCTAssertEqual(app.buttons["body.logWeight"].firstMatch.label, "Log weight")
        shot("body-en-light-top", full: true)

        // Chart: three months by default, with the goal.
        let chart = app.element("body.chart")
        guard reveal(app.element("body.chart.legend.average"), in: app, "chart legend") else { return }
        XCTAssertTrue(chart.exists)
        XCTAssertEqual(app.element("body.chart.legend.weighIn").label, "Weigh-in")
        XCTAssertEqual(app.element("body.chart.legend.approximate").label, "Approximate weigh-in")
        XCTAssertEqual(app.element("body.chart.legend.average").label, "7-day average")
        XCTAssertEqual(app.element("body.chart.legend.goalRange").label, "Goal range")
        XCTAssertEqual(app.element("body.chart.legend.goalDate").label, "Goal date")
        XCTAssertFalse(app.element("body.chart.empty").exists)
        shot("body-en-light-chart-3m", full: true)

        // One month: the approximate weigh-in (36 days back) and the goal date (70 days ahead) are
        // outside, and the legend says only what is drawn.
        app.buttons["1M"].firstMatch.tap()
        XCTAssertTrue(app.element("body.chart.legend.goalDate").waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.element("body.chart.legend.approximate").exists)
        XCTAssertTrue(app.element("body.chart.legend.goalRange").exists)
        shot("body-en-light-chart-1m")
        app.buttons["6M"].firstMatch.tap()
        XCTAssertTrue(app.element("body.chart.legend.goalDate").waitForExistence(timeout: 5))
        shot("body-en-light-chart-6m")
        app.buttons["All"].firstMatch.tap()
        XCTAssertTrue(app.element("body.chart.legend.approximate").waitForExistence(timeout: 5))
        shot("body-en-light-chart-all")
        app.buttons["3M"].firstMatch.tap()

        // Selection: a tap shows the day, its weigh-in and its average; it stays until cleared.
        XCTAssertTrue(app.element("body.chart.hint").waitForExistence(timeout: 5))
        chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let selection = app.element("body.chart.selection")
        guard require(selection, in: app, "chart selection") else { return }
        XCTAssertFalse(app.element("body.chart.hint").exists)
        let selected = selection.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
        XCTAssertTrue(selected.contains("kg"), "selection: \(selected)")
        XCTAssertTrue(selected.contains("7-day average"), "selection: \(selected)")
        shot("body-en-light-chart-selection")
        app.buttons["body.chart.selection.clear"].firstMatch.tap()
        XCTAssertTrue(app.element("body.chart.hint").waitForExistence(timeout: 5))

        // Entries: the latest five, newest first; "See all" opens the whole list.
        let all = app.element("body.entries.all")
        guard reveal(all, in: app, "See all weigh-ins") else { return }
        let rows = entryRows(app)
        XCTAssertGreaterThanOrEqual(rows.count, 5)
        XCTAssertTrue(rows.element(boundBy: 0).label.contains("kilograms"), rows.element(boundBy: 0).label)
        XCTAssertGreaterThanOrEqual(rows.element(boundBy: 0).frame.height, 44)
        shot("body-en-light-entries")
        all.tap()
        guard require(app.element("screen.body.entries"), in: app, "list of all weigh-ins") else { return }
        XCTAssertTrue(app.navigationBars["Weigh-ins"].firstMatch.exists)
        shot("body-en-light-all-entries")
        let approximate = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Approximate")).firstMatch
        guard reveal(approximate, in: app, "the approximate weigh-in") else { return }
        XCTAssertTrue(approximate.label.contains("Hotel scale"), approximate.label)
        shot("body-en-light-all-entries-approximate")
    }

    // MARK: Log, mark approximate, edit, delete and undo

    @MainActor
    func testLogApproximateEditDeleteAndUndo() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        guard let stored = Int(app.probe()["measurements"] ?? "") else {
            XCTFail("The probe has no measurement count: \(app.probe())")
            return
        }
        let averageBefore = bodyProbe(app)["averageKg"]

        // Log: the field is empty, the last weigh-in is the starting point of − and +.
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        let save = app.buttons["logWeight.save"].firstMatch
        XCTAssertFalse(save.isEnabled, "Nothing to save before a weight is entered")
        let last = app.element("logWeight.last")
        guard require(last, in: app, "last weigh-in") else { return }
        guard let lastValue = number(in: last.label.replacingOccurrences(of: "Last time:", with: "")) else {
            XCTFail("No number in: \(last.label)")
            return
        }
        let field = app.textFields["logWeight.value"].firstMatch
        let plus = app.buttons["logWeight.plus"].firstMatch
        let minus = app.buttons["logWeight.minus"].firstMatch
        XCTAssertEqual(plus.label, "Increase by 0.1 kg".replacingOccurrences(of: "0.1 kg", with: "\u{2066}0.1 kg\u{2069}"))
        XCTAssertGreaterThanOrEqual(plus.frame.width, 44)
        XCTAssertGreaterThanOrEqual(minus.frame.height, 44)
        plus.tap()
        XCTAssertEqual(number(in: value(of: field)) ?? -1, lastValue + 0.1, accuracy: 0.0001, "after +: \(value(of: field))")
        plus.tap()
        plus.tap()
        minus.tap()
        let entered = lastValue + 0.2
        XCTAssertEqual(number(in: value(of: field)) ?? -1, entered, accuracy: 0.0001, "after + + −: \(value(of: field))")
        XCTAssertTrue(save.isEnabled)

        // Approximate, with a note.
        if app.buttons["logWeight.keyboardDone"].firstMatch.exists {
            app.buttons["logWeight.keyboardDone"].firstMatch.tap()
        }
        XCTAssertEqual(app.flipSwitch("logWeight.approximate"), "1")
        let note = app.element("logWeight.note")
        guard reveal(note, in: app, "note field") else { return }
        note.tap()
        app.typeText("Gym scale")
        shot("body-en-light-log")
        save.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5), "The sheet closes after Save")
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "probe: \(app.probe())")

        // The screen follows: average, basis, legend, the new row on top.
        XCTAssertNotEqual(bodyProbe(app)["averageKg"], averageBefore)
        checkHeader(app, pounds: false)
        XCTAssertTrue(app.element("body.basis").label.contains("approximate"), app.element("body.basis").label)
        shot("body-en-light-after-log")
        let firstRow = entryRows(app).element(boundBy: 0)
        guard reveal(firstRow, in: app, "the new weigh-in") else { return }
        XCTAssertTrue(firstRow.label.contains("Approximate"), firstRow.label)
        XCTAssertTrue(firstRow.label.contains("Today"), firstRow.label)
        XCTAssertTrue(firstRow.label.contains("Gym scale"), firstRow.label)
        XCTAssertEqual(number(in: firstRow.label) ?? -1, entered, accuracy: 0.0001, firstRow.label)
        shot("body-en-light-entries-after-log")

        // Edit: the stored values come back; the mark can be taken off.
        firstRow.tap()
        guard require(app.element("logWeight.sheet"), in: app, "edit sheet") else { return }
        XCTAssertTrue(app.navigationBars["Edit weight"].firstMatch.exists)
        XCTAssertEqual(number(in: value(of: field)) ?? -1, entered, accuracy: 0.0001)
        XCTAssertEqual(value(of: app.switches["logWeight.approximate"].firstMatch), "1")
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(app.flipSwitch("logWeight.approximate"), "0")
        shot("body-en-light-edit")
        save.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        guard reveal(firstRow, in: app, "the edited weigh-in") else { return }
        XCTAssertFalse(firstRow.label.contains("Approximate"), firstRow.label)
        XCTAssertEqual(app.probe()["measurements"], String(stored + 1), "An edit adds nothing")

        // Delete from the edit sheet, then Undo.
        firstRow.tap()
        guard require(app.element("logWeight.sheet"), in: app, "edit sheet") else { return }
        let delete = app.buttons["logWeight.delete"].firstMatch
        guard reveal(delete, in: app, "Delete") else { return }
        delete.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5), "The sheet closes after Delete")
        // The toast stays for six seconds: nothing slow comes between it and the tap (the list below
        // checks what a delete stores).
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo") else { return }
        XCTAssertEqual(app.element("undoToast.message").label, "Measurement deleted")
        shot("body-en-light-undo")
        undo.tap()
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "Undo brings it back: \(app.probe())")
        guard reveal(firstRow, in: app, "the restored weigh-in") else { return }
        XCTAssertEqual(number(in: firstRow.label) ?? -1, entered, accuracy: 0.0001, firstRow.label)

        // Delete with a swipe in the full list, and Undo there.
        let all = app.element("body.entries.all")
        guard reveal(all, in: app, "See all weigh-ins") else { return }
        all.tap()
        guard require(app.element("screen.body.entries"), in: app, "list of all weigh-ins") else { return }
        let listRow = entryRows(app).element(boundBy: 0)
        guard require(listRow, in: app, "first row of the list") else { return }
        listRow.swipeLeft()
        let swipeDelete = app.buttons["Delete"].firstMatch
        if swipeDelete.waitForExistence(timeout: 2), swipeDelete.isHittable {
            swipeDelete.tap()
        }
        XCTAssertTrue(app.waitForProbe("measurements", String(stored)), "probe: \(app.probe())")
        guard require(undo, in: app, "Undo in the list") else { return }
        undo.tap()
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "probe: \(app.probe())")
    }

    // MARK: Goal

    /// Without a goal range the header says what is missing; with one the chart has its band and the
    /// needed rate is LiftCore's. A range the wrong way round is refused.
    @MainActor
    func testGoalBandAndNeededRate() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertNotEqual(bodyProbe(app)["goalMinKg"], "nil")
        let edit = app.buttons["body.goal.edit"].firstMatch
        guard reveal(edit, in: app, "Edit goal") else { return }
        XCTAssertEqual(edit.label, "Edit goal")
        XCTAssertTrue(app.element("body.goal.range").label.contains("kg"), app.element("body.goal.range").label)
        XCTAssertTrue(app.element("body.goal.date").label.contains("70 days left"), app.element("body.goal.date").label)
        shot("body-en-light-goal")

        // Take the range away.
        edit.tap()
        guard require(app.element("goal.sheet"), in: app, "goal editor") else { return }
        XCTAssertTrue(app.navigationBars["Goal"].firstMatch.exists)
        shot("body-en-light-goal-editor")
        app.buttons["goal.min.clear"].firstMatch.tap()
        app.buttons["goal.max.clear"].firstMatch.tap()
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "goalMinKg", "nil"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(bodyProbe(app)["insufficiency"], "noGoal")
        XCTAssertEqual(app.element("body.judgement").label, "No goal weight set")
        XCTAssertEqual(app.element("body.missing.0").label, "Set a goal weight to see the rate you need.")
        XCTAssertEqual(value(of: app.element("body.needed")), "Not recorded")
        XCTAssertFalse(app.element("body.chart.legend.goalRange").exists, "No band without a range")
        scrollToTop(app)
        shot("body-en-light-no-goal-range")

        // A range the wrong way round is refused, with words.
        guard reveal(edit, in: app, "Edit goal") else { return }
        edit.tap()
        guard require(app.element("goal.sheet"), in: app, "goal editor") else { return }
        let minimum = app.textFields["goal.min"].firstMatch
        let maximum = app.textFields["goal.max"].firstMatch
        minimum.tap()
        minimum.typeText("85")
        maximum.tap()
        maximum.typeText("82")
        app.buttons["goal.save"].firstMatch.tap()
        guard require(app.element("goal.error"), in: app, "range error") else { return }
        XCTAssertTrue(app.element("goal.sheet").exists, "The editor stays open")
        shot("body-en-light-goal-error")

        // Corrected: 80 to 82.
        app.buttons["goal.min.clear"].firstMatch.tap()
        minimum.tap()
        minimum.typeText("80")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "goalMinKg", "80.0"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(bodyProbe(app)["goalMaxKg"], "82.0")
        let probe = bodyProbe(app)
        XCTAssertEqual(app.element("body.judgement").label, englishLine(forJudgement: probe["judgement"] ?? ""), "probe: \(probe)")
        XCTAssertFalse(app.element("body.missing.0").exists)
        checkHeader(app, pounds: false)
        XCTAssertTrue(app.element("body.chart.legend.goalRange").exists, "The band is back")
        let range = app.element("body.goal.range").label
        XCTAssertTrue(range.contains("80") && range.contains("82"), range)
        scrollToTop(app)
        shot("body-en-light-new-goal-top")
        _ = reveal(app.element("body.chart.legend.goalRange"), in: app, "legend of the goal range")
        shot("body-en-light-new-goal-chart")

        // Without a target date there is no needed rate, and the screen says why.
        guard reveal(edit, in: app, "Edit goal") else { return }
        edit.tap()
        guard require(app.element("goal.sheet"), in: app, "goal editor") else { return }
        XCTAssertEqual(app.flipSwitch("goal.targetDate.toggle"), "0")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "insufficiency", "noTargetDate"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(app.element("body.judgement").label, "No target date set")
        XCTAssertEqual(app.element("body.missing.0").label, "Add a target date to your goal to see the rate you need.")
        XCTAssertFalse(app.element("body.chart.legend.goalDate").exists)

        // Switched on again it starts twelve weeks ahead.
        guard reveal(edit, in: app, "Edit goal") else { return }
        edit.tap()
        guard require(app.element("goal.sheet"), in: app, "goal editor") else { return }
        XCTAssertEqual(app.flipSwitch("goal.targetDate.toggle"), "1")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "daysToTarget", "84"), "probe: \(bodyProbe(app))")
        checkHeader(app, pounds: false)
        XCTAssertTrue(app.element("body.chart.legend.goalDate").exists)
    }

    // MARK: Waist

    @MainActor
    func testWaistDueHintAndLog() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(bodyProbe(app)["waistDue"], "1", "The seeded waist value is ten days old")
        let due = app.element("body.waist.due")
        guard reveal(due, in: app, "waist due hint") else { return }
        XCTAssertEqual(due.label, "Due this week")
        let latest = app.element("body.waist.latest")
        XCTAssertEqual(latest.label, "Waist")
        XCTAssertEqual(number(in: value(of: latest)) ?? -1, Double(bodyProbe(app)["waistCm"] ?? "") ?? -2, accuracy: 0.0001)
        XCTAssertTrue(value(of: latest).contains("centimeters"), value(of: latest))
        XCTAssertEqual(app.element("body.waist.change").label, "No earlier measurement to compare with")
        shot("body-en-light-waist-due")

        let log = app.buttons["body.waist.log"].firstMatch
        guard reveal(log, in: app, "Log waist") else { return }
        XCTAssertEqual(log.label, "Log waist")
        log.tap()
        guard require(app.element("logWaist.sheet"), in: app, "log-waist sheet") else { return }
        XCTAssertTrue(app.navigationBars["Log waist"].firstMatch.exists)
        let save = app.buttons["logWaist.save"].firstMatch
        XCTAssertFalse(save.isEnabled)
        let last = app.element("logWaist.last")
        guard require(last, in: app, "last waist value") else { return }
        XCTAssertTrue(last.label.contains("cm"), last.label)
        guard let lastValue = number(in: last.label.replacingOccurrences(of: "Last time:", with: "")) else {
            XCTFail("No number in: \(last.label)")
            return
        }
        // One step of the waist is half a centimetre.
        app.buttons["logWaist.plus"].firstMatch.tap()
        let field = app.textFields["logWaist.value"].firstMatch
        XCTAssertEqual(number(in: value(of: field)) ?? -1, lastValue + 0.5, accuracy: 0.0001)
        shot("body-en-light-log-waist")
        save.tap()
        XCTAssertTrue(app.element("logWaist.sheet").waitForNonExistence(timeout: 5))

        XCTAssertTrue(waitForBodyProbe(app, "waistDue", "0"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(bodyProbe(app)["waistChangeCm"], "0.5")
        XCTAssertTrue(due.waitForNonExistence(timeout: 5), "Measured today: nothing is due")
        XCTAssertEqual(number(in: value(of: latest)) ?? -1, lastValue + 0.5, accuracy: 0.0001)
        XCTAssertTrue(value(of: latest).contains("Today"), value(of: latest))
        let change = app.element("body.waist.change").label
        XCTAssertEqual(number(in: change) ?? -1, 0.5, accuracy: 0.0001, change)
        XCTAssertTrue(change.contains("+"), change)
        XCTAssertTrue(change.contains("Since"), change)
        guard reveal(log, in: app, "Log waist") else { return }
        shot("body-en-light-waist-logged")
    }

    // MARK: Empty state and not enough data

    /// No weigh-ins: the screen says so. After the first one it shows the value and says what is
    /// missing; a second weigh-in on the same day changes the average and not one word of the judgement.
    @MainActor
    func testEmptyStateAndFirstWeighIns() throws {
        guard let app = openBody(UITestLaunch(language: .english)) else { return }
        guard require(app.element("body.empty"), in: app, "empty state") else { return }
        XCTAssertTrue(app.staticTexts["No weigh-ins yet"].firstMatch.exists)
        XCTAssertFalse(app.element("body.chart").exists)
        XCTAssertFalse(app.element("body.average").exists)
        XCTAssertEqual(bodyProbe(app)["weighIns"], "0")
        shot("body-en-light-empty")
        tour(app, named: "body-en-light-empty-tour", swipes: 1)
        scrollToTopOfEmpty(app)

        // First weigh-in: nothing to start − and + from.
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        XCTAssertFalse(app.element("logWeight.last").exists)
        XCTAssertFalse(app.buttons["logWeight.plus"].firstMatch.isEnabled)
        let field = app.textFields["logWeight.value"].firstMatch
        field.tap()
        field.typeText("82.4")
        XCTAssertTrue(app.buttons["logWeight.plus"].firstMatch.isEnabled)
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "weighIns", "1"), "probe: \(bodyProbe(app))")

        let average = app.element("body.average")
        guard require(average, in: app, "7-day average") else { return }
        XCTAssertEqual(number(in: value(of: average)) ?? -1, 82.4, accuracy: 0.0001)
        let judgement = app.element("body.judgement")
        XCTAssertEqual(bodyProbe(app)["judgement"], "insufficientData")
        XCTAssertEqual(judgement.label, "Not enough weigh-ins to judge the trend")
        let missing = app.element("body.missing.0")
        XCTAssertTrue(missing.label.contains("So far: 1"), missing.label)
        XCTAssertEqual(value(of: app.element("body.rate")), "Not recorded")
        XCTAssertEqual(value(of: app.element("body.needed")), "Not recorded")
        XCTAssertTrue(app.element("body.chart").exists)
        shot("body-en-light-first-weigh-in")
        let lineAfterOne = judgement.label
        let missingAfterOne = missing.label

        // A second, very different weigh-in on the same day.
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        XCTAssertTrue(app.element("logWeight.last").label.contains("82.4"), app.element("logWeight.last").label)
        field.tap()
        field.typeText("95")
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "weighIns", "2"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(number(in: value(of: average)) ?? -1, 88.7, accuracy: 0.0001, "The day's two weigh-ins are averaged")
        XCTAssertEqual(judgement.label, lineAfterOne, "One more weigh-in on the same day changes no word")
        XCTAssertEqual(missing.label, missingAfterOne)
        XCTAssertTrue(app.element("body.basis").label.contains("2"), app.element("body.basis").label)
        tour(app, named: "body-en-light-two-weigh-ins", swipes: 2)
    }

    /// Back to the top of the screen while it has no header.
    @MainActor
    private func scrollToTopOfEmpty(_ app: XCUIApplication) {
        let button = app.buttons["body.logWeight"].firstMatch
        var swipes = 0
        while !(button.exists && button.isHittable) && swipes < 8 {
            app.swipeDown(velocity: .fast)
            swipes += 1
        }
    }

    // MARK: Languages, appearances, sizes, units

    /// Hebrew, dark: the screen is right-to-left, the texts are Hebrew, the numbers read left to right.
    @MainActor
    func testHebrewDark() throws {
        guard let app = openBody(UITestLaunch(language: .hebrew, appearance: .dark, data: .history)) else { return }
        let probe = bodyProbe(app)
        XCTAssertEqual(probe["weighIns"], "21", "probe: \(probe)")
        let average = app.element("body.average")
        XCTAssertTrue(hasHebrewLetters(average.label), average.label)
        XCTAssertEqual(number(in: value(of: average)) ?? -1, Double(probe["averageKg"] ?? "") ?? -2, accuracy: 0.0501)
        XCTAssertTrue(hasHebrewLetters(app.element("body.judgement").label), app.element("body.judgement").label)
        XCTAssertTrue(hasHebrewLetters(app.element("body.basis").label))
        XCTAssertEqual(app.buttons["body.logWeight"].firstMatch.label, "תיעוד משקל")
        // Right-to-left: the two rates start at the right edge, the current one first.
        XCTAssertGreaterThan(app.element("body.rate").frame.midX, app.element("body.needed").frame.midX)
        tour(app, named: "body-he-dark", swipes: 4, scale: 2)

        scrollToTop(app)
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        XCTAssertTrue(app.navigationBars["תיעוד משקל"].firstMatch.exists)
        // Numbers read left to right in Hebrew too: − stays on the left of +.
        XCTAssertLessThan(app.buttons["logWeight.minus"].firstMatch.frame.midX, app.buttons["logWeight.plus"].firstMatch.frame.midX)
        app.buttons["logWeight.plus"].firstMatch.tap()
        shot("body-he-dark-log")
        app.buttons["logWeight.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertEqual(bodyProbe(app)["weighIns"], "21", "Cancel stores nothing")

        let edit = app.buttons["body.goal.edit"].firstMatch
        guard reveal(edit, in: app, "goal button") else { return }
        edit.tap()
        guard require(app.element("goal.sheet"), in: app, "goal editor") else { return }
        shot("body-he-dark-goal-editor")
        app.buttons["goal.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))

        let all = app.element("body.entries.all")
        guard reveal(all, in: app, "all weigh-ins") else { return }
        all.tap()
        guard require(app.element("screen.body.entries"), in: app, "list of all weigh-ins") else { return }
        shot("body-he-dark-all-entries")
    }

    @MainActor
    func testHebrewLightAndEnglishDark() throws {
        guard let hebrew = openBody(UITestLaunch(language: .hebrew, appearance: .light, data: .history)) else { return }
        XCTAssertTrue(hasHebrewLetters(hebrew.element("body.judgement").label))
        tour(hebrew, named: "body-he-light", swipes: 4, scale: 2)

        scrollToTop(hebrew)
        let waist = hebrew.buttons["body.waist.log"].firstMatch
        guard reveal(waist, in: hebrew, "waist button") else { return }
        waist.tap()
        guard require(hebrew.element("logWaist.sheet"), in: hebrew, "waist sheet") else { return }
        shot("body-he-light-log-waist", scale: 2)

        guard let empty = openBody(UITestLaunch(language: .hebrew)) else { return }
        guard require(empty.element("body.empty"), in: empty, "empty state") else { return }
        XCTAssertTrue(hasHebrewLetters(empty.buttons["body.logWeight"].firstMatch.label))
        tour(empty, named: "body-he-light-empty", swipes: 1, scale: 2)

        guard let english = openBody(UITestLaunch(language: .english, appearance: .dark, data: .history)) else { return }
        checkHeader(english, pounds: false)
        tour(english, named: "body-en-dark", swipes: 4, scale: 2)
    }

    /// At the largest text size nothing is cut off and every control can still be reached.
    @MainActor
    func testLargestTextSize() throws {
        for language in [UITestLanguage.english, .hebrew] {
            let launch = UITestLaunch(language: language, textSize: .accessibilityXXXL, data: .history)
            guard let app = openBody(launch) else { return }
            let probe = bodyProbe(app)
            let average = app.element("body.average")
            guard require(average, in: app, "7-day average") else { return }
            XCTAssertEqual(number(in: value(of: average)) ?? -1, Double(probe["averageKg"] ?? "") ?? -2, accuracy: 0.0501)
            // The whole average fits inside the screen.
            XCTAssertGreaterThanOrEqual(average.frame.minX, 0)
            XCTAssertLessThanOrEqual(average.frame.maxX, app.frame.width)
            tour(app, named: "body-\(launch.tag)", swipes: 9)

            for identifier in ["body.logWeight", "body.waist.log", "body.goal.edit"] {
                let button = app.buttons[identifier].firstMatch
                guard reveal(button, in: app, identifier) else { return }
                XCTAssertGreaterThanOrEqual(button.frame.height, 44, identifier)
            }
            let logWeight = app.buttons["body.logWeight"].firstMatch
            guard reveal(logWeight, in: app, "Log weight") else { return }
            logWeight.tap()
            guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
            shot("body-\(launch.tag)-log")
            XCTAssertTrue(app.buttons["logWeight.plus"].firstMatch.isHittable)
            app.buttons["logWeight.plus"].firstMatch.tap()
            XCTAssertTrue(app.buttons["logWeight.save"].firstMatch.isEnabled)
            if app.buttons["logWeight.keyboardDone"].firstMatch.exists {
                app.buttons["logWeight.keyboardDone"].firstMatch.tap()
            }
            shot("body-\(launch.tag)-log-stepped")
            XCTAssertTrue(app.buttons["logWeight.cancel"].firstMatch.isHittable)
            app.buttons["logWeight.cancel"].firstMatch.tap()
            XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))

            let edit = app.buttons["body.goal.edit"].firstMatch
            guard reveal(edit, in: app, "goal button") else { return }
            edit.tap()
            guard require(app.element("goal.sheet"), in: app, "goal editor") else { return }
            shot("body-\(launch.tag)-goal-editor")
            XCTAssertTrue(app.buttons["goal.cancel"].firstMatch.isHittable)
            app.buttons["goal.cancel"].firstMatch.tap()
            XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        }
    }

    /// In pounds every weight of the screen is in pounds and LiftCore's kilograms are behind it; a
    /// weight typed in pounds is stored in kilograms. The waist stays in centimetres.
    @MainActor
    func testPounds() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        app.element("more.settings").tap()
        guard require(app.element("screen.more.settings"), in: app, "settings screen") else { return }
        app.buttons["settings.unit.lb"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("unit", "lb"), "probe: \(app.probe())")
        XCTAssertTrue(app.openTab(.body), "The Body tab opens")
        guard require(app.element("body.average"), in: app, "7-day average") else { return }

        checkHeader(app, pounds: true)
        tour(app, named: "body-en-light-lb", swipes: 4)
        XCTAssertTrue(app.element("body.goal.range").label.contains("lb"), app.element("body.goal.range").label)
        XCTAssertTrue(value(of: app.element("body.waist.latest")).contains("centimeters"))
        scrollToTop(app)

        // Log in pounds.
        guard let stored = Int(app.probe()["measurements"] ?? "") else {
            XCTFail("The probe has no measurement count: \(app.probe())")
            return
        }
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet") else { return }
        XCTAssertTrue(app.element("logWeight.last").label.contains("lb"), app.element("logWeight.last").label)
        let field = app.textFields["logWeight.value"].firstMatch
        field.tap()
        field.typeText("183.5")
        shot("body-en-light-lb-log")
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "probe: \(app.probe())")
        checkHeader(app, pounds: true)
        let firstRow = entryRows(app).element(boundBy: 0)
        guard reveal(firstRow, in: app, "the new weigh-in") else { return }
        XCTAssertEqual(number(in: firstRow.label) ?? -1, 183.5, accuracy: 0.0001, firstRow.label)
        XCTAssertTrue(firstRow.label.contains("pounds"), firstRow.label)

        // Opened again and saved without typing: the stored kilograms do not move.
        let averageBefore = bodyProbe(app)["averageKg"]
        firstRow.tap()
        guard require(app.element("logWeight.sheet"), in: app, "edit sheet") else { return }
        XCTAssertEqual(number(in: value(of: field)) ?? -1, 183.5, accuracy: 0.0001)
        XCTAssertEqual(app.flipSwitch("logWeight.approximate"), "1")
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        guard reveal(firstRow, in: app, "the edited weigh-in") else { return }
        XCTAssertTrue(firstRow.label.contains("Approximate"), firstRow.label)
        XCTAssertEqual(bodyProbe(app)["averageKg"], averageBefore, "Marking it approximate does not move the value")
    }

    // MARK: Deep link

    /// `nextset://body/log-weight` (the shortcut and Today's reminder) opens the Body tab with the sheet.
    @MainActor
    func testLogWeightLink() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .history, now: Self.frozenNow))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard let url = URL(string: "nextset://body/log-weight") else { return }
        app.open(url)
        guard require(app.element("logWeight.sheet"), in: app, "log-weight sheet after the link") else { return }
        XCTAssertTrue(app.navigationBars["Log weight"].firstMatch.exists)
        app.buttons["logWeight.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.element("screen.body").waitForExistence(timeout: 5), "The Body tab is shown behind the sheet")
        XCTAssertTrue(app.tabButton(.body).isSelected)
    }
}
