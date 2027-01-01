import XCTest

/// Body weight (docs/DESIGN.md 6.3): the seven-day average with its judgement, the chart, weighing in, the list of
/// weigh-ins, the waist and the goal.
///
/// A UI test cannot import LiftCore. The expected numbers come from the `body.probe` element, which exists in
/// UI-testing mode only and reports what LiftCore `Trend` computes for the stored data.
final class BodyUITests: XCTestCase {
    /// A fixed "now" for every launch: Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"
    /// Pounds in one kilogram.
    private static let poundsPerKilogram = 2.2046226218

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches and opens the body weight.
    @MainActor
    private func openBody(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        if launch.now == nil {
            launch.now = Self.frozenNow
        }
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openScreen(.body), "The body weight opens")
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
    private func entryRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "body.entry."))
    }

    private func headline(_ judgement: String) -> String? {
        switch judgement {
        case "onTrack": "On track"
        case "fasterThanNeeded": "Faster than you need"
        case "slowerThanNeeded": "Slower than you need"
        case "inRange": "You’re there"
        default: nil
        }
    }

    /// Checks the big number and the two sentences against the probe.
    @MainActor
    private func checkHeader(_ app: XCUIApplication, pounds: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let probe = bodyProbe(app)
        let factor = pounds ? Self.poundsPerKilogram : 1
        guard let averageKg = Double(probe["averageKg"] ?? "") else {
            XCTFail("The probe has no average: \(probe)", file: file, line: line)
            return
        }
        let average = app.element("body.average")
        guard require(average, in: app, "7-day average") else { return }
        XCTAssertEqual(number(in: value(of: average)) ?? -1, averageKg * factor, accuracy: 0.0501,
                       "average \(value(of: average)) against \(probe)", file: file, line: line)
        XCTAssertTrue(value(of: average).contains(pounds ? "pounds" : "kilograms"), value(of: average), file: file, line: line)
        XCTAssertEqual(app.element("body.headline").label, headline(probe["judgement"] ?? ""), "\(probe)", file: file, line: line)
        let sentence = app.element("body.sentence").label
        XCTAssertTrue(sentence.contains(pounds ? "lb" : "kg") && sentence.contains("Your goal needs"), sentence, file: file, line: line)
    }

    @MainActor
    private func openGoal(_ app: XCUIApplication) -> Bool {
        let menu = app.element("body.menu")
        guard require(menu, in: app, "menu of the body weight") else { return false }
        menu.tap()
        let goal = app.buttons["body.menu.goal"].firstMatch.exists
            ? app.buttons["body.menu.goal"].firstMatch : app.buttons["Your goal"].firstMatch
        guard require(goal, in: app, "Your goal") else { return false }
        goal.tap()
        return require(app.element("goal.sheet"), in: app, "goal editor")
    }

    /// Replaces what a number field holds.
    @MainActor
    private func replace(_ field: XCUIElement, with text: String) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8) + text)
    }

    @MainActor
    private func close(_ app: XCUIApplication) {
        app.buttons["sheet.close"].firstMatch.tap()
    }

    // MARK: Header, chart and entries

    @MainActor
    func testHeaderChartAndEntriesInEnglish() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        let probe = bodyProbe(app)
        XCTAssertEqual(probe["weighIns"], "21", "probe: \(probe)")
        XCTAssertEqual(app.element("body.average").label, "7-day average")
        checkHeader(app, pounds: false)
        XCTAssertTrue(app.element("body.chart").exists)
        XCTAssertEqual(app.buttons["body.logWeight"].firstMatch.label, "Weigh in")
        shot("body-en-light-top", full: true)

        // A touch on the chart names the day, its weigh-in and the average.
        app.element("body.chart").coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        let callout = app.element("body.chart.callout")
        guard require(callout, in: app, "callout of the chart") else { return }
        XCTAssertTrue(callout.label.contains("kg") && callout.label.contains("average"), callout.label)

        // The last two weigh-ins, then the whole list.
        let all = app.element("body.entries.all")
        guard reveal(all, in: app, "All weigh-ins") else { return }
        XCTAssertEqual(entryRows(app).count, 2)
        XCTAssertTrue(entryRows(app).element(boundBy: 0).label.contains("kilograms"))
        XCTAssertGreaterThanOrEqual(entryRows(app).element(boundBy: 0).frame.height, 44)
        shot("body-en-light-bottom")
        all.tap()
        guard require(app.element("screen.entries"), in: app, "list of all weigh-ins") else { return }
        XCTAssertEqual(app.element("body.entries.title").label, "All weigh-ins")
        shot("body-en-light-all-entries", full: true)
        let approximate = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Approximate")).firstMatch
        guard reveal(approximate, in: app, "the approximate weigh-in") else { return }
        XCTAssertTrue(approximate.label.contains("Hotel scale"), approximate.label)
    }

    // MARK: Weigh in, edit, delete and undo

    @MainActor
    func testLogApproximateEditDeleteAndUndo() throws {
        // Finding and tapping the Undo message can take a slow simulator longer than the 6 s it stays.
        var slow = UITestLaunch(language: .english, data: .history)
        slow.extraArguments.append("-uiTestingLongUndo")
        guard let app = openBody(slow) else { return }
        guard let stored = Int(app.probe()["measurements"] ?? "") else {
            return XCTFail("The probe has no measurement count: \(app.probe())")
        }
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet") else { return }
        let save = app.buttons["logWeight.save"].firstMatch
        XCTAssertTrue(save.isEnabled, "The same weight as last time is one tap")
        let last = app.element("logWeight.last")
        guard require(last, in: app, "last weigh-in") else { return }
        guard let lastValue = number(in: last.label.replacingOccurrences(of: "Last time", with: "")) else {
            return XCTFail("No number in: \(last.label)")
        }
        XCTAssertEqual(number(in: save.label) ?? -1, lastValue, accuracy: 0.0001, "Save names what it stores: \(save.label)")
        shot("body-en-light-log", full: true)

        // Plus, the right half of the capsule under "Last time", steps by 0.1 from the last value.
        last.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 60, dy: 36)).tap()
        let field = app.textFields["logWeight.value"].firstMatch
        XCTAssertEqual(number(in: value(of: field)) ?? -1, lastValue + 0.1, accuracy: 0.0001, "after +: \(value(of: field))")
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(number(in: save.label) ?? -1, lastValue + 0.1, accuracy: 0.0001, save.label)

        XCTAssertEqual(app.flipSwitch("logWeight.approximate"), "1")
        save.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5), "The sheet closes after Save")
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "probe: \(app.probe())")
        checkHeader(app, pounds: false)
        let firstRow = entryRows(app).element(boundBy: 0)
        guard reveal(firstRow, in: app, "the new weigh-in") else { return }
        XCTAssertTrue(firstRow.label.contains("Approximate") && firstRow.label.contains("Today"), firstRow.label)

        // Edit: the mark can be taken off.
        firstRow.tap()
        guard require(app.element("logWeight.sheet"), in: app, "edit sheet") else { return }
        XCTAssertEqual(number(in: value(of: field)) ?? -1, lastValue + 0.1, accuracy: 0.0001)
        XCTAssertTrue(save.isEnabled)
        XCTAssertEqual(save.label, "Save", "A stored weigh-in is changed with a plain Save")
        XCTAssertEqual(app.flipSwitch("logWeight.approximate"), "0")
        save.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertFalse(firstRow.label.contains("Approximate"), firstRow.label)
        XCTAssertEqual(app.probe()["measurements"], String(stored + 1), "An edit adds nothing")

        // Delete from the sheet, then Undo.
        firstRow.tap()
        let delete = app.buttons["logWeight.delete"].firstMatch
        guard require(delete, in: app, "Delete") else { return }
        if !delete.isHittable { app.swipeUp() }
        delete.tap()
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo") else { return }
        undo.tap()
        XCTAssertTrue(app.waitForProbe("measurements", String(stored + 1)), "Undo brings it back: \(app.probe())")

        // Delete with a swipe in the list, and Undo there.
        let all = app.element("body.entries.all")
        guard reveal(all, in: app, "All weigh-ins") else { return }
        all.tap()
        guard require(app.element("screen.entries"), in: app, "list of all weigh-ins") else { return }
        entryRows(app).element(boundBy: 0).swipeLeft()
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

    @MainActor
    func testGoalBandAndNeededRate() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertNotEqual(bodyProbe(app)["goalMinKg"], "nil")
        checkHeader(app, pounds: false)

        guard openGoal(app) else { return }
        shot("body-en-light-goal", full: true)
        XCTAssertTrue(app.element("goal.rate").exists, "The needed rate is said in words")
        let minimum = app.textFields["goal.min"].firstMatch
        let maximum = app.textFields["goal.max"].firstMatch

        // A range the wrong way round is refused, with words.
        replace(minimum, with: "85")
        replace(maximum, with: "82")
        app.buttons["goal.save"].firstMatch.tap()
        guard require(app.element("goal.error"), in: app, "range error") else { return }
        XCTAssertEqual(app.element("goal.error").label, "The first number must be the smaller one.")
        XCTAssertTrue(app.element("goal.sheet").exists, "The editor stays open")
        replace(minimum, with: "80")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "goalMinKg", "80.0"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(bodyProbe(app)["goalMaxKg"], "82.0")
        checkHeader(app, pounds: false)

        // Without a range the screen says what is missing.
        guard openGoal(app) else { return }
        replace(minimum, with: "")
        replace(maximum, with: "")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "insufficiency", "noGoal"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(app.element("body.sentence").label, "Set a goal to see if you are on track.")
        XCTAssertFalse(app.element("body.headline").exists)

        // Without a date there is no needed rate; switched on again it starts twelve weeks ahead.
        guard openGoal(app) else { return }
        replace(minimum, with: "80")
        replace(maximum, with: "82")
        // Saved and opened again, so that the keyboard is gone: a swipe down to hide it can close the sheet.
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(app.element("goal.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "goalMinKg", "80.0"), "probe: \(bodyProbe(app))")
        guard openGoal(app) else { return }
        XCTAssertEqual(app.flipSwitch("goal.hasTargetDate"), "0")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(waitForBodyProbe(app, "insufficiency", "noTargetDate"), "probe: \(bodyProbe(app))")
        guard openGoal(app) else { return }
        XCTAssertEqual(app.flipSwitch("goal.hasTargetDate"), "1")
        app.buttons["goal.save"].firstMatch.tap()
        XCTAssertTrue(waitForBodyProbe(app, "daysToTarget", "84"), "probe: \(bodyProbe(app))")
        checkHeader(app, pounds: false)
    }

    // MARK: Waist

    @MainActor
    func testWaistAndLog() throws {
        guard let app = openBody(UITestLaunch(language: .english, data: .history)) else { return }
        XCTAssertEqual(bodyProbe(app)["waistDue"], "1", "The seeded waist value is ten days old")
        let row = app.element("body.waist")
        guard reveal(row, in: app, "waist row") else { return }
        XCTAssertTrue(row.label.contains("Waist") && row.label.contains("cm"), row.label)
        row.tap()
        guard require(app.element("screen.waist"), in: app, "waist screen") else { return }
        let latest = app.element("body.waist.latest")
        XCTAssertEqual(number(in: latest.label) ?? -1, Double(bodyProbe(app)["waistCm"] ?? "") ?? number(in: latest.label) ?? -2, accuracy: 0.0001)
        XCTAssertTrue(app.staticTexts["Once a week is enough."].firstMatch.exists)
        shot("body-en-light-waist", full: true)

        app.buttons["body.waist.log"].firstMatch.tap()
        guard require(app.element("logWaist.sheet"), in: app, "waist sheet") else { return }
        let save = app.buttons["logWaist.save"].firstMatch
        XCTAssertTrue(save.isEnabled, "The same waist as last time is one tap")
        let last = app.element("logWaist.last")
        guard require(last, in: app, "last waist value") else { return }
        guard let lastValue = number(in: last.label.replacingOccurrences(of: "Last time", with: "")) else {
            return XCTFail("No number in: \(last.label)")
        }
        // One step of the waist is half a centimetre.
        last.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 60, dy: 36)).tap()
        let field = app.textFields["logWaist.value"].firstMatch
        XCTAssertEqual(number(in: value(of: field)) ?? -1, lastValue + 0.5, accuracy: 0.0001)
        XCTAssertEqual(number(in: save.label) ?? -1, lastValue + 0.5, accuracy: 0.0001, save.label)
        shot("body-en-light-log-waist", full: true)
        save.tap()
        XCTAssertTrue(app.element("logWaist.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(wait { number(in: latest.label) == lastValue + 0.5 }, latest.label)
        XCTAssertTrue(app.element("body.waist.change").exists, "The change since the first one is said")
    }

    // MARK: Empty state and not enough data

    @MainActor
    func testEmptyStateAndFirstWeighIns() throws {
        guard let app = openBody(UITestLaunch(language: .english)) else { return }
        guard require(app.element("body.empty"), in: app, "empty state") else { return }
        XCTAssertFalse(app.element("body.chart").exists)
        XCTAssertFalse(app.element("body.average").exists)
        XCTAssertEqual(bodyProbe(app)["weighIns"], "0")
        shot("body-en-light-empty", full: true)

        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet") else { return }
        XCTAssertFalse(app.element("logWeight.last").exists)
        XCTAssertFalse(app.buttons["logWeight.save"].firstMatch.isEnabled, "Without an earlier value Save waits for a number")
        let field = app.textFields["logWeight.value"].firstMatch
        field.tap()
        field.typeText("82.4")
        app.buttons["logWeight.save"].firstMatch.tap()
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(waitForBodyProbe(app, "weighIns", "1"), "probe: \(bodyProbe(app))")
        XCTAssertEqual(number(in: value(of: app.element("body.average"))) ?? -1, 82.4, accuracy: 0.0001)
        XCTAssertFalse(app.element("body.headline").exists, "One weigh-in is never judged")
        XCTAssertEqual(app.element("body.sentence").label, "Weigh in on 1 more day to see the trend.")
        XCTAssertTrue(app.element("body.chart").exists)
        shot("body-en-light-first", full: true)
    }

    // MARK: Hebrew, dark and largest text

    @MainActor
    func testBodyInHebrewDark() throws {
        let launch = UITestLaunch(language: .hebrew, appearance: .dark, data: .history)
        guard let app = openBody(launch) else { return }
        XCTAssertTrue(hasHebrewLetters(app.element("body.headline").label), app.element("body.headline").label)
        XCTAssertTrue(hasHebrewLetters(app.element("body.sentence").label), app.element("body.sentence").label)
        shot("body-\(launch.tag)-top", full: true)
        app.buttons["body.logWeight"].firstMatch.tap()
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet") else { return }
        shot("body-\(launch.tag)-log", full: true)
        close(app)
        guard openGoal(app) else { return }
        shot("body-\(launch.tag)-goal", full: true)
        close(app)
        let waist = app.element("body.waist")
        guard reveal(waist, in: app, "waist row") else { return }
        waist.tap()
        guard require(app.element("screen.waist"), in: app, "waist screen") else { return }
        shot("body-\(launch.tag)-waist", full: true)
    }

    @MainActor
    func testBodyAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .history)
        guard let app = openBody(launch) else { return }
        shot("body-\(launch.tag)-top", full: true)
        let log = app.buttons["body.logWeight"].firstMatch
        guard reveal(log, in: app, "Weigh in") else { return }
        log.tap()
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet") else { return }
        XCTAssertTrue(app.buttons["logWeight.save"].firstMatch.isHittable, "Save stays in view")
        shot("body-\(launch.tag)-log", full: true)
        close(app)
        let waist = app.element("body.waist")
        guard reveal(waist, in: app, "waist row") else { return }
        shot("body-\(launch.tag)-bottom")
    }

    @MainActor
    func testBodyInHebrewAtTheLargestTextSize() throws {
        let launch = UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, data: .history)
        guard let app = openBody(launch) else { return }
        shot("body-\(launch.tag)-top", full: true)
        let log = app.buttons["body.logWeight"].firstMatch
        guard reveal(log, in: app, "Weigh in") else { return }
        log.tap()
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet") else { return }
        XCTAssertTrue(app.buttons["logWeight.save"].firstMatch.isHittable, "Save stays in view")
        shot("body-\(launch.tag)-log", full: true)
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
        XCTAssertTrue(app.openScreen(.body))
        guard require(app.element("screen.body"), in: app, "Body screen") else { return }
        checkHeader(app, pounds: true)
        shot("body-en-light-lb")
    }

    // MARK: Deep link

    /// `nextset://body/log-weight` (the shortcut and Today's reminder) opens the body weight with the sheet.
    @MainActor
    func testLogWeightLink() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .history, now: Self.frozenNow))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard let url = URL(string: "nextset://body/log-weight") else { return }
        app.open(url)
        guard require(app.element("logWeight.sheet"), in: app, "weigh-in sheet after the link") else { return }
        close(app)
        XCTAssertTrue(app.element("logWeight.sheet").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.element("screen.body").waitForExistence(timeout: 5), "The body weight is shown behind the sheet")
        XCTAssertTrue(app.tabButton(.progress).isSelected)
    }
}
