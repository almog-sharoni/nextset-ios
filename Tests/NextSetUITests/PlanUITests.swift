import XCTest

/// The plan editor (More > Plan): the active plan and its workouts, the editor of a workout, the editor
/// of an exercise of a workout, and the list of all plans.
///
/// A new workout is checked on the plan screen and in the store (the probe), and on Today's week strip
/// once Today has one (`expectOnTodaysWeekStrip`): what a tile looks like is the Today feature's test.
final class PlanUITests: XCTestCase {
    /// A fixed "now": Sunday 15 March 2026, 09:30 UTC. Time does not pass in the app, so an Undo toast
    /// stays until it is used.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches the app and opens More > Plan.
    @MainActor
    private func openPlan(_ launch: UITestLaunch, unit: String? = nil) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        if let unit {
            guard tap("more.settings", in: app) else { return nil }
            guard require(app.buttons["settings.unit.\(unit)"].firstMatch, in: app, "unit \(unit)") else { return nil }
            app.buttons["settings.unit.\(unit)"].firstMatch.tap()
            XCTAssertTrue(app.waitForProbe("unit", unit), "probe: \(app.probe())")
            goBack(in: app)
        }
        let row = app.element("more.plan")
        guard reveal(row, in: app, "Plan row") else { return nil }
        row.tap()
        // A tap is lost now and then on a busy simulator: one more try before giving up.
        if !app.element("screen.more.plan").waitForExistence(timeout: 8), row.exists, row.isHittable {
            row.tap()
        }
        guard require(app.element("screen.more.plan"), in: app, "plan screen") else { return nil }
        return app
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

    /// Scrolls until `element` is on screen: down the list first, then back up. For what a test reads
    /// but does not tap (a text, a value): such an element need not be "hittable".
    @MainActor
    private func see(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        func isOnScreen() -> Bool {
            guard element.exists else { return false }
            let frame = element.frame
            return !frame.isEmpty && app.windows.firstMatch.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
        if element.waitForExistence(timeout: 2), isOnScreen() { return true }
        var swipes = 0
        while !isOnScreen() && swipes < 6 {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        swipes = 0
        while !isOnScreen() && swipes < 8 {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        return require(element, in: app, what) && isOnScreen()
    }

    /// Taps the element with an identifier, scrolling to it first.
    @MainActor
    @discardableResult
    private func tap(_ identifier: String, in app: XCUIApplication) -> Bool {
        let control = app.element(identifier)
        guard reveal(control, in: app, identifier) else { return false }
        control.tap()
        return true
    }

    /// Taps a control that opens `opened`, once more if the first tap was lost (a busy simulator
    /// swallows a tap now and then, mostly right after the launch).
    @MainActor
    private func tap(_ identifier: String, opening opened: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        guard tap(identifier, in: app) else { return false }
        if opened.waitForExistence(timeout: 6) { return true }
        let control = app.element(identifier)
        if control.exists, control.isHittable {
            control.tap()
        }
        return require(opened, in: app, what)
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func value(of element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    /// The value of a control found by identifier, scrolling to it first.
    @MainActor
    private func value(_ identifier: String, in app: XCUIApplication) -> String {
        let element = app.element(identifier)
        guard see(element, in: app, identifier) else { return "" }
        return value(of: element)
    }

    /// `text` without invisible direction marks: a formatter may wrap a name or a number in them.
    private func plain(_ text: String) -> String {
        let marks: Set<UInt32> = [0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x2066, 0x2067, 0x2068, 0x2069]
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !marks.contains($0.value) }))
    }

    /// Waits until `condition` holds.
    @MainActor
    private func waitUntil(timeout: TimeInterval = 8, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return condition()
    }

    /// Waits until the label of the element with an identifier contains every one of `parts`.
    @MainActor
    private func expectLabel(
        of identifier: String,
        contains parts: [String],
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let element = app.element(identifier)
        guard see(element, in: app, identifier) else { return }
        let found = waitUntil {
            let label = self.plain(element.label)
            return parts.allSatisfy { label.contains($0) }
        }
        XCTAssertTrue(found, "\(identifier) should contain \(parts); label: \(element.label)", file: file, line: line)
    }

    /// Adds an exercise to the open workout through the library sheet.
    @MainActor
    private func addExercise(_ name: String, in app: XCUIApplication) -> Bool {
        guard tap("planDay.addExercise", in: app) else { return false }
        return pickExercise(name, in: app)
    }

    /// Chooses an exercise by name in the open library sheet.
    @MainActor
    private func pickExercise(_ name: String, in app: XCUIApplication) -> Bool {
        guard require(app.element("exercisePicker"), in: app, "exercise picker") else { return false }
        let search = app.searchFields.firstMatch
        guard require(search, in: app, "search field of the picker") else { return false }
        search.tap()
        search.typeText(name)
        let row = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.'"))
            .matching(NSPredicate(format: "label BEGINSWITH %@", name))
            .firstMatch
        guard require(row, in: app, "\(name) in the picker") else { return false }
        row.tap()
        return app.element("exercisePicker").waitForNonExistence(timeout: 8)
    }

    /// Types at the end of a text field of a list row and ends the editing.
    @MainActor
    private func append(_ text: String, to field: XCUIElement) {
        // The text starts at the leading edge: a tap near the other edge puts the cursor at its end.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        field.typeText(text + "\n")
    }

    // MARK: A new workout

    /// The owner's main path: add a workout with a weekday and three exercises, reorder them, change
    /// sets, rep range, rest and step of one, change the colour, see it in the plan, reorder the
    /// workouts, delete it and take that back.
    @MainActor
    func testAddAWorkoutWithThreeExercisesInEnglish() throws {
        let launch = UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)
        guard let app = openPlan(launch) else { return }
        XCTAssertTrue(app.navigationBars["Plan"].firstMatch.exists, "The screen keeps the title of its row")
        XCTAssertEqual(value(of: app.textFields["plan.name"].firstMatch), "Upper/Lower")
        XCTAssertEqual(app.element("plan.status").label, "Active plan", "The example plan is the active plan")
        expectLabel(of: "plan.day.0", contains: ["Upper A", "Sunday", "7 exercises"], in: app)
        expectLabel(of: "plan.day.3", contains: ["Lower B", "Thursday"], in: app)
        XCTAssertGreaterThanOrEqual(app.element("plan.day.0").frame.height, 44)
        XCTAssertFalse(app.element("plan.sortByWeekday").exists, "The example plan is in week order")
        attachReducedScreenshot(named: "plan-\(launch.tag)-root")

        // The sheet: a name is needed, the weekday is optional, the colour is the next unused one.
        let nameField = app.textFields["planDayForm.name"].firstMatch
        guard tap("plan.addWorkout", opening: nameField, in: app, "name field of the new workout") else { return }
        let add = app.buttons["planDayForm.add"].firstMatch
        XCTAssertFalse(add.isEnabled, "A workout needs a name")
        nameField.tap()
        nameField.typeText("Push Day\n")
        XCTAssertTrue(waitUntil { add.isEnabled }, "A name enables Add")
        let color = app.element("planDayForm.color")
        XCTAssertTrue(value(of: color).contains("Purple") || color.label.contains("Purple"),
                      "The first unused plate is purple: \(color.label) / \(value(of: color))")
        app.element("planDayForm.weekday").tap()
        let wednesday = app.buttons["Wednesday"].firstMatch
        guard require(wednesday, in: app, "Wednesday in the weekday menu") else { return }
        XCTAssertTrue(app.buttons["Any day"].firstMatch.exists, "A workout can be for any day")
        wednesday.tap()
        XCTAssertTrue(waitUntil {
            let picker = app.element("planDayForm.weekday")
            return picker.label.contains("Wednesday") || self.value(of: picker).contains("Wednesday")
                || app.staticTexts["Wednesday"].firstMatch.exists
        }, "The row shows the chosen weekday")
        attachReducedScreenshot(named: "plan-\(launch.tag)-add-workout")
        add.tap()

        // The new workout opens, empty.
        guard require(app.element("screen.plan.day"), in: app, "editor of the new workout") else { return }
        XCTAssertTrue(app.navigationBars["Push Day"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.waitForProbe("planDays", "5"), "probe: \(app.probe())")
        XCTAssertTrue(app.element("planDay.empty").exists, "A new workout has no exercises")
        XCTAssertFalse(app.element("planDay.reorder").exists, "Nothing to reorder yet")
        attachReducedScreenshot(named: "plan-\(launch.tag)-day-empty")

        for name in ["Incline Chest Press Machine", "Seated Cable Row", "Hammer Curl"] {
            XCTAssertTrue(addExercise(name, in: app), "\(name) is added")
        }
        expectLabel(of: "planDay.item.0", contains: ["Incline Chest Press Machine", "12 to 15 reps"], in: app)
        expectLabel(of: "planDay.item.1", contains: ["Seated Cable Row"], in: app)
        expectLabel(of: "planDay.item.2", contains: ["Hammer Curl", "10 to 12 reps"], in: app)
        XCTAssertFalse(app.element("planDay.empty").exists)

        // Reorder with the buttons of the reorder mode.
        guard tap("planDay.reorder", in: app) else { return }
        guard require(app.buttons["planDay.item.0.down"].firstMatch, in: app, "move buttons") else { return }
        XCTAssertFalse(app.buttons["planDay.item.0.up"].firstMatch.isEnabled, "The first row cannot move up")
        XCTAssertFalse(app.buttons["planDay.item.2.down"].firstMatch.isEnabled, "The last row cannot move down")
        XCTAssertEqual(plain(app.buttons["planDay.item.0.down"].firstMatch.label), "Move Incline Chest Press Machine down")
        XCTAssertGreaterThanOrEqual(app.buttons["planDay.item.0.down"].firstMatch.frame.height, 44)
        XCTAssertGreaterThanOrEqual(app.buttons["planDay.item.0.down"].firstMatch.frame.width, 44)
        app.buttons["planDay.item.0.down"].firstMatch.tap()
        expectLabel(of: "planDay.item.0", contains: ["Seated Cable Row"], in: app)
        app.buttons["planDay.item.2.up"].firstMatch.tap()
        expectLabel(of: "planDay.item.1", contains: ["Hammer Curl"], in: app)
        expectLabel(of: "planDay.item.2", contains: ["Incline Chest Press Machine"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-day-reorder")
        guard tap("planDay.reorder", in: app) else { return }
        XCTAssertTrue(app.buttons["planDay.item.0.down"].firstMatch.waitForNonExistence(timeout: 5), "Done leaves the reorder mode")

        // Sets, rep range, rest and step of the first exercise (Seated Cable Row: 12–15, 2:30, 5 kg).
        guard tap("planDay.item.0", in: app) else { return }
        guard require(app.element("screen.plan.item"), in: app, "editor of the exercise") else { return }
        XCTAssertEqual(app.element("planItem.name").label, "Seated Cable Row")
        let setsBefore = Int(value("planItem.sets.value", in: app)) ?? -1
        XCTAssertGreaterThan(setsBefore, 0, "The planned sets are a number")
        XCTAssertEqual(app.element("planItem.sets.value").label, "Sets")
        XCTAssertEqual(plain(app.buttons["planItem.sets.increment"].firstMatch.label), "Increase Sets")
        XCTAssertGreaterThanOrEqual(app.buttons["planItem.sets.increment"].firstMatch.frame.height, 44)
        guard tap("planItem.sets.increment", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.sets.value")) == String(setsBefore + 1) })

        XCTAssertEqual(value("planItem.repMin.value", in: app), "12")
        XCTAssertEqual(value("planItem.repMax.value", in: app), "15")
        XCTAssertFalse(app.element("planItem.reps.reset").exists, "Nothing to reset while the exercise's values apply")
        guard tap("planItem.repMin.decrement", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.repMin.value")) == "11" })
        guard tap("planItem.repMax.increment", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.repMax.value")) == "16" })
        XCTAssertTrue(see(app.element("planItem.reps.custom"), in: app, "mark of a custom rep range"))
        XCTAssertEqual(app.element("planItem.reps.custom").label, "Custom for this workout")
        XCTAssertTrue(app.element("planItem.reps.reset").exists)
        expectLabel(of: "planItem.reps.default", contains: ["Exercise default", "12", "15"], in: app)

        XCTAssertTrue(value("planItem.rest.value", in: app).contains("30 seconds"), "2:30 to start with")
        guard tap("planItem.rest.increment", in: app) else { return }
        guard tap("planItem.rest.increment", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.rest.value")).hasPrefix("3 minutes") },
                      "Two steps of 15 s on 2:30: \(value(of: app.element("planItem.rest.value")))")
        XCTAssertTrue(reveal(app.element("planItem.rest.reset"), in: app, "reset of the rest"))

        XCTAssertEqual(value("planItem.step.value", in: app), "5 kilograms")
        guard tap("planItem.step.increment", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.step.value")) == "10 kilograms" },
                      "The next step after 5 kg: \(value(of: app.element("planItem.step.value")))")
        expectLabel(of: "planItem.step.default", contains: ["Exercise default", "5 kg"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-item-custom-end")

        // "Use exercise default" takes a custom value back.
        guard tap("planItem.step.reset", in: app) else { return }
        XCTAssertTrue(app.element("planItem.step.custom").waitForNonExistence(timeout: 5))
        XCTAssertEqual(value("planItem.step.value", in: app), "5 kilograms")
        _ = see(app.element("planItem.sets.value"), in: app, "top of the exercise editor")
        attachReducedScreenshot(named: "plan-\(launch.tag)-item-custom")
        goBack(in: app)

        // The workout shows the new values.
        guard require(app.element("screen.plan.day"), in: app, "workout after the exercise") else { return }
        expectLabel(
            of: "planDay.item.0",
            contains: ["Seated Cable Row", "\(setsBefore + 1) sets", "11 to 16 reps", "3 minutes"],
            in: app
        )

        // Colour: the picker names every colour; the choice is saved at once.
        guard tap("planDay.color", in: app) else { return }
        let teal = app.buttons["plateColor.teal"].firstMatch
        guard require(teal, in: app, "teal in the colour picker") else { return }
        XCTAssertTrue(teal.label.contains("Teal"), "A colour has a name: \(teal.label)")
        XCTAssertTrue(app.buttons["plateColor.purple"].firstMatch.isSelected, "The colour in use is marked")
        XCTAssertTrue(app.buttons["plateColor.red"].firstMatch.label.contains("Upper A"), "A colour says which workout uses it")
        attachReducedScreenshot(named: "plan-\(launch.tag)-colour-picker")
        teal.tap()
        XCTAssertTrue(teal.waitForNonExistence(timeout: 5), "The picker closes after a choice")
        XCTAssertTrue(waitUntil {
            let row = app.element("planDay.color")
            return self.value(of: row).contains("Teal") || row.label.contains("Teal")
        }, "The row names the new colour")
        attachReducedScreenshot(named: "plan-\(launch.tag)-day")
        goBack(in: app)

        // The plan lists the workout with weekday and number of exercises.
        guard require(app.element("screen.more.plan"), in: app, "plan after the workout") else { return }
        expectLabel(of: "plan.day.4", contains: ["Push Day", "Wednesday", "3 exercises"], in: app)

        // Two workouts on Wednesday: sorting by weekday puts the new one after Upper B.
        guard tap("plan.sortByWeekday", in: app) else { return }
        expectLabel(of: "plan.day.3", contains: ["Push Day"], in: app)
        expectLabel(of: "plan.day.2", contains: ["Upper B", "Wednesday"], in: app)
        XCTAssertTrue(app.element("plan.sortByWeekday").waitForNonExistence(timeout: 5), "In week order there is nothing to sort")

        // Reorder the workouts.
        guard tap("plan.reorder", in: app) else { return }
        guard tap("plan.day.3.up", in: app) else { return }
        expectLabel(of: "plan.day.2", contains: ["Push Day"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-root-reorder")
        guard tap("plan.reorder", in: app) else { return }
        XCTAssertTrue(app.buttons["plan.day.2.up"].firstMatch.waitForNonExistence(timeout: 5))
        _ = see(app.element("plan.day.0"), in: app, "top of the plan")
        attachReducedScreenshot(named: "plan-\(launch.tag)-root-after")

        // Delete the workout and take it back.
        guard tap("plan.day.2", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "workout to delete") else { return }
        guard tap("planDay.delete", in: app) else { return }
        guard require(app.element("screen.more.plan"), in: app, "plan after the delete") else { return }
        let message = app.element("undoToast.message")
        guard require(message, in: app, "undo toast") else { return }
        XCTAssertEqual(message.label, "Workout removed from the plan")
        XCTAssertTrue(app.waitForProbe("planDays", "4"), "probe: \(app.probe())")
        attachReducedScreenshot(named: "plan-\(launch.tag)-deleted-undo")
        app.buttons["undoToast.undo"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("planDays", "5"), "probe: \(app.probe())")
        expectLabel(of: "plan.day.2", contains: ["Push Day", "Wednesday", "3 exercises"], in: app)
        XCTAssertEqual(app.probe()["plans"], "1")
        XCTAssertEqual(app.probe()["workouts"], "0", "Editing the plan creates no workout")

        expectOnTodaysWeekStrip("Push Day", workouts: 5, in: app)
    }

    /// Today's week strip shows one tile per workout of the active plan (`today.week.<index>.<state>`,
    /// the Today feature). While Today is still the placeholder screen there is no strip and nothing
    /// is checked; once it is merged this asserts that a workout added in the editor is on it.
    @MainActor
    private func expectOnTodaysWeekStrip(_ name: String, workouts: Int, in app: XCUIApplication) {
        XCTAssertTrue(app.openTab(.today), "The Today tab opens")
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'today.week.'"))
        guard tiles.firstMatch.waitForExistence(timeout: 5) else {
            XCTContext.runActivity(named: "Today has no week strip yet: the new workout was checked on the plan screen only") { _ in }
            return
        }
        XCTAssertEqual(tiles.count, workouts, "One tile per workout of the plan")
        let tile = tiles.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "\(name) is on Today's week strip")
        attachReducedScreenshot(named: "plan-today-week-strip")
    }

    // MARK: The example plan, in lb

    /// Changing the example: rename a workout, the weight step in lb, remove an exercise and take it
    /// back, put another exercise in its place, and a copy of the workout.
    @MainActor
    func testEditTheExampleWorkoutInPounds() throws {
        let launch = UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)
        guard let app = openPlan(launch, unit: "lb") else { return }
        guard tap("plan.day.0", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
        XCTAssertTrue(app.navigationBars["Upper A"].firstMatch.exists)
        expectLabel(of: "planDay.item.0", contains: ["Chest Press Machine", "3 sets", "10 to 12 reps"], in: app)

        // The name is saved while typing.
        let nameField = app.textFields["planDay.name"].firstMatch
        guard require(nameField, in: app, "name of the workout") else { return }
        append(" X", to: nameField)
        let newName = value(of: nameField)
        XCTAssertNotEqual(newName, "Upper A")
        XCTAssertTrue(newName.contains("X"), "The typed letter is in the name: \(newName)")
        XCTAssertTrue(app.navigationBars[newName].firstMatch.waitForExistence(timeout: 5), "The title follows the name")

        // Weight step in lb: 2.5 kg is shown as 5.5 lb; the stepper walks 5, 10, 20 lb.
        guard tap("planDay.item.0", in: app) else { return }
        guard require(app.element("screen.plan.item"), in: app, "Chest Press Machine in Upper A") else { return }
        XCTAssertEqual(value("planItem.step.value", in: app), "5.5 pounds")
        guard tap("planItem.step.increment", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.step.value")) == "10 pounds" },
                      "The next step after 5.5 lb: \(value(of: app.element("planItem.step.value")))")
        expectLabel(of: "planItem.step.default", contains: ["5.5 lb"], in: app)
        XCTAssertTrue(app.element("planItem.step.custom").exists)
        attachReducedScreenshot(named: "plan-\(launch.tag)-item-lb")

        // Remove the exercise from the workout, and Undo.
        guard tap("planItem.remove", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "workout after the removal") else { return }
        let message = app.element("undoToast.message")
        guard require(message, in: app, "undo toast") else { return }
        XCTAssertEqual(message.label, "Exercise removed from the plan")
        // Undo at once: the toast stays for a few seconds only, and a query on a slow runner
        // can take longer than that.
        app.buttons["undoToast.undo"].firstMatch.tap()
        expectLabel(of: "planDay.item.0", contains: ["Chest Press Machine", "3 sets"], in: app)

        // Another exercise in the same place: the sets stay, the custom step goes.
        guard tap("planDay.item.0", in: app) else { return }
        guard require(app.element("screen.plan.item"), in: app, "Chest Press Machine again") else { return }
        guard tap("planItem.replace", in: app) else { return }
        XCTAssertTrue(pickExercise("DB Bench Press", in: app), "DB Bench Press is chosen")
        guard see(app.element("planItem.name"), in: app, "name of the new exercise") else { return }
        XCTAssertTrue(waitUntil { app.element("planItem.name").label == "DB Bench Press" },
                      "The editor shows the new exercise: \(app.element("planItem.name").label)")
        XCTAssertEqual(value("planItem.sets.value", in: app), "3", "The planned sets stay")
        XCTAssertFalse(app.element("planItem.step.custom").exists, "The step set for the other exercise is gone")
        goBack(in: app)
        guard require(app.element("screen.plan.day"), in: app, "workout after the replacement") else { return }
        expectLabel(of: "planDay.item.0", contains: ["DB Bench Press", "3 sets"], in: app)
        expectLabel(of: "planDay.item.1", contains: ["Wide Grip Lat Pulldown"], in: app)

        // A copy: after the original, for any day, with the same exercises.
        guard tap("planDay.duplicate", in: app) else { return }
        guard require(app.element("screen.more.plan"), in: app, "plan after the copy") else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "5"), "probe: \(app.probe())")
        expectLabel(of: "plan.day.0", contains: [newName, "Sunday", "7 exercises"], in: app)
        expectLabel(of: "plan.day.1", contains: ["\(newName) copy", "Any day", "7 exercises"], in: app)
        expectLabel(of: "plan.day.2", contains: ["Lower A"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-root-copy")
    }

    // MARK: From scratch, several plans

    /// No plan, a new plan, the example workouts as a start, the active plan, a copy, delete and Undo.
    @MainActor
    func testStartFromScratchAndSeveralPlans() throws {
        let launch = UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)
        guard let app = openPlan(launch) else { return }

        // Deleting the only plan leaves the editor with a way forward; Undo brings the plan back.
        guard tap("plan.delete", in: app) else { return }
        guard require(app.element("plan.noActivePlan"), in: app, "no active plan") else { return }
        XCTAssertTrue(app.waitForProbe("plans", "0"), "probe: \(app.probe())")
        XCTAssertTrue(app.buttons["plan.create"].firstMatch.exists, "A plan can be created")
        XCTAssertFalse(app.element("plan.allPlans").exists, "No plans, no list of plans")
        guard require(app.element("undoToast.message"), in: app, "undo toast") else { return }
        XCTAssertEqual(app.element("undoToast.message").label, "Plan deleted")
        attachReducedScreenshot(named: "plan-\(launch.tag)-no-plan")
        app.buttons["undoToast.undo"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("plans", "1"), "probe: \(app.probe())")
        guard require(app.element("plan.day.0"), in: app, "the plan after Undo") else { return }
        XCTAssertEqual(app.probe()["planDays"], "4")
        XCTAssertEqual(app.probe()["activePlans"], "1", "The plan is active again")

        // All plans.
        guard tap("plan.allPlans", in: app) else { return }
        guard require(app.element("screen.plan.plans"), in: app, "list of plans") else { return }
        XCTAssertTrue(app.navigationBars["All plans"].firstMatch.exists)
        expectLabel(of: "plans.row.0", contains: ["Upper/Lower", "Active plan", "4 workouts"], in: app)

        // A new plan opens empty and guides to the first workout.
        guard tap("plans.new", in: app) else { return }
        guard require(app.element("screen.plan.detail"), in: app, "the new plan") else { return }
        XCTAssertTrue(app.waitForProbe("plans", "2"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["activePlans"], "1")
        guard require(app.element("plan.empty"), in: app, "empty plan") else { return }
        XCTAssertEqual(app.element("plan.empty").label, "No workouts yet")
        XCTAssertTrue(app.buttons["plan.setActive"].firstMatch.exists, "A new plan next to an active one is not active")
        attachReducedScreenshot(named: "plan-\(launch.tag)-empty-plan")
        guard tap("plan.addWorkout", opening: app.buttons["planDayForm.cancel"].firstMatch, in: app, "sheet of the first workout") else { return }
        app.buttons["planDayForm.cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["planDayForm.cancel"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.probe()["planDays"], "4", "Cancel adds nothing")

        // The example as a start.
        guard tap("plan.addExample", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "8"), "probe: \(app.probe())")
        expectLabel(of: "plan.day.0", contains: ["Upper A", "Sunday", "7 exercises"], in: app)
        expectLabel(of: "plan.day.3", contains: ["Lower B"], in: app)
        XCTAssertFalse(app.element("plan.empty").exists)

        // Name it, make it the active plan.
        let nameField = app.textFields["plan.name"].firstMatch
        guard reveal(nameField, in: app, "name of the plan") else { return }
        append(" B", to: nameField)
        let newName = value(of: nameField)
        XCTAssertNotEqual(newName, "New plan")
        XCTAssertTrue(newName.contains("B"), "The typed letter is in the name: \(newName)")
        XCTAssertTrue(app.navigationBars[newName].firstMatch.waitForExistence(timeout: 5), "The title follows the name")
        guard tap("plan.setActive", in: app) else { return }
        guard require(app.element("plan.status"), in: app, "active mark") else { return }
        XCTAssertEqual(app.probe()["activePlans"], "1", "Only one plan is active")

        // A copy of the plan opens; deleting it can be taken back.
        guard tap("plan.duplicate", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("plans", "3"), "probe: \(app.probe())")
        XCTAssertTrue(app.navigationBars["\(newName) copy"].firstMatch.waitForExistence(timeout: 8), "The copy opens")
        XCTAssertTrue(app.waitForProbe("planDays", "12"), "probe: \(app.probe())")
        XCTAssertTrue(app.buttons["plan.setActive"].firstMatch.waitForExistence(timeout: 5), "A copy is not active")
        guard tap("plan.delete", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("plans", "2"), "probe: \(app.probe())")
        XCTAssertTrue(app.navigationBars[newName].firstMatch.waitForExistence(timeout: 8), "Back on the plan it was copied from")
        guard require(app.element("undoToast.message"), in: app, "undo toast") else { return }
        XCTAssertEqual(app.element("undoToast.message").label, "Plan deleted")
        app.buttons["undoToast.undo"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("plans", "3"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["activePlans"], "1")

        // The list marks the active plan with words and a symbol.
        goBack(in: app)
        guard require(app.element("screen.plan.plans"), in: app, "list of plans again") else { return }
        expectLabel(of: "plans.row.1", contains: [newName, "Active plan", "4 workouts"], in: app)
        XCTAssertFalse(app.element("plans.row.0").label.contains("Active plan"), "label: \(app.element("plans.row.0").label)")
        expectLabel(of: "plans.row.2", contains: ["\(newName) copy"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-plans")

        // The root shows the active plan.
        goBack(in: app)
        guard require(app.element("screen.more.plan"), in: app, "plan root") else { return }
        // The list was scrolled to its end to reach "All plans": the name is at its start.
        let rootName = app.textFields["plan.name"].firstMatch
        guard see(rootName, in: app, "name of the active plan") else { return }
        XCTAssertTrue(waitUntil { self.value(of: rootName) == newName },
                      "The root shows the active plan: \(value(of: rootName))")
        XCTAssertEqual(app.probe()["workouts"], "0")
    }

    // MARK: Hebrew

    /// The editor in Hebrew, dark: titles and labels are Hebrew, exercise names stay as typed.
    @MainActor
    func testPlanEditorInHebrewDark() throws {
        let launch = UITestLaunch(language: .hebrew, appearance: .dark, now: Self.frozenNow)
        guard let app = openPlan(launch) else { return }
        XCTAssertTrue(app.navigationBars["תוכנית"].firstMatch.exists)
        expectLabel(of: "plan.day.0", contains: ["Upper A", "יום ראשון", "7 תרגילים"], in: app)
        XCTAssertEqual(app.element("plan.status").label, "התוכנית הפעילה")
        XCTAssertEqual(app.buttons["plan.addWorkout"].firstMatch.label, "הוספת אימון")
        attachReducedScreenshot(named: "plan-\(launch.tag)-root")
        _ = reveal(app.element("plan.allPlans"), in: app, "all plans row")
        attachReducedScreenshot(named: "plan-\(launch.tag)-root-end")

        // The sheet of a new workout.
        guard tap("plan.addWorkout", opening: app.buttons["planDayForm.cancel"].firstMatch, in: app, "sheet of a new workout") else { return }
        XCTAssertEqual(app.buttons["planDayForm.cancel"].firstMatch.label, "ביטול")
        XCTAssertEqual(app.buttons["planDayForm.add"].firstMatch.label, "הוסף")
        attachReducedScreenshot(named: "plan-\(launch.tag)-add-workout")
        app.buttons["planDayForm.cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["planDayForm.cancel"].firstMatch.waitForNonExistence(timeout: 5))

        // A workout.
        guard tap("plan.day.0", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
        expectLabel(of: "planDay.item.0", contains: ["Chest Press Machine", "3 סטים"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-day")
        guard tap("planDay.color", in: app) else { return }
        guard require(app.buttons["plateColor.red"].firstMatch, in: app, "colour picker") else { return }
        XCTAssertTrue(app.buttons["plateColor.red"].firstMatch.label.contains("אדום"), "label: \(app.buttons["plateColor.red"].firstMatch.label)")
        XCTAssertTrue(app.buttons["plateColor.red"].firstMatch.isSelected)
        attachReducedScreenshot(named: "plan-\(launch.tag)-colour-picker")
        app.buttons["plateColor.cancel"].firstMatch.tap()
        XCTAssertTrue(app.buttons["plateColor.cancel"].firstMatch.waitForNonExistence(timeout: 5))
        guard tap("planDay.reorder", in: app) else { return }
        guard require(app.buttons["planDay.item.0.down"].firstMatch, in: app, "move buttons") else { return }
        XCTAssertEqual(plain(app.buttons["planDay.item.0.down"].firstMatch.label), "הזז את Chest Press Machine למטה")
        attachReducedScreenshot(named: "plan-\(launch.tag)-day-reorder")
        guard tap("planDay.reorder", in: app) else { return }
        _ = reveal(app.element("planDay.delete"), in: app, "end of the workout")
        attachReducedScreenshot(named: "plan-\(launch.tag)-day-end")

        // An exercise of the workout.
        guard tap("planDay.item.0", in: app) else { return }
        guard require(app.element("screen.plan.item"), in: app, "exercise editor") else { return }
        XCTAssertEqual(app.element("planItem.name").label, "Chest Press Machine", "An exercise name is data")
        XCTAssertEqual(app.element("planItem.sets.value").label, "סטים")
        guard tap("planItem.repMax.increment", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.repMax.value")) == "13" })
        guard require(app.element("planItem.reps.reset"), in: app, "reset of the rep range") else { return }
        XCTAssertEqual(app.element("planItem.reps.reset").label, "חזור לברירת המחדל של התרגיל")
        attachReducedScreenshot(named: "plan-\(launch.tag)-item")
        _ = reveal(app.element("planItem.remove"), in: app, "end of the exercise editor")
        attachReducedScreenshot(named: "plan-\(launch.tag)-item-end")
        goBack(in: app)
        guard require(app.element("screen.plan.day"), in: app, "workout after the exercise") else { return }
        goBack(in: app)
        guard require(app.element("screen.more.plan"), in: app, "plan after the workout") else { return }

        // All plans.
        guard tap("plan.allPlans", in: app) else { return }
        guard require(app.element("screen.plan.plans"), in: app, "list of plans") else { return }
        XCTAssertTrue(app.navigationBars["כל התוכניות"].firstMatch.exists)
        expectLabel(of: "plans.row.0", contains: ["Upper/Lower", "התוכנית הפעילה", "4 אימונים"], in: app)
        attachReducedScreenshot(named: "plan-\(launch.tag)-plans")

        // No plan, then a new, empty one.
        goBack(in: app)
        guard require(app.element("screen.more.plan"), in: app, "plan after the list of plans") else { return }
        guard tap("plan.delete", in: app) else { return }
        guard require(app.element("plan.noActivePlan"), in: app, "no active plan") else { return }
        attachReducedScreenshot(named: "plan-\(launch.tag)-no-plan")
        guard tap("plan.create", in: app) else { return }
        guard require(app.element("plan.empty"), in: app, "empty plan") else { return }
        attachReducedScreenshot(named: "plan-\(launch.tag)-empty-plan")
    }

    // MARK: Large text

    /// At the largest text size every screen of the editor still works: the controls are reachable
    /// and big enough, and a stepper changes its value.
    @MainActor
    func testPlanEditorAtAccessibilitySizes() throws {
        let launches = [
            UITestLaunch(language: .english, appearance: .light, textSize: .accessibilityXXXL, now: Self.frozenNow),
            UITestLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL, now: Self.frozenNow),
        ]
        for launch in launches {
            guard let app = openPlan(launch) else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-root")
            guard see(app.element("plan.day.0"), in: app, "first workout") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-root-workouts")
            XCTAssertTrue(reveal(app.element("plan.addWorkout"), in: app, "Add workout"), "Add workout can be reached")
            attachReducedScreenshot(named: "plan-\(launch.tag)-root-actions")

            guard tap("plan.day.0", in: app) else { return }
            guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-day")
            guard see(app.element("planDay.item.0"), in: app, "first exercise") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-day-exercises")
            guard tap("planDay.reorder", in: app) else { return }
            guard reveal(app.buttons["planDay.item.0.down"].firstMatch, in: app, "move buttons") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-day-reorder")
            guard tap("planDay.reorder", in: app) else { return }

            guard tap("planDay.item.0", opening: app.element("screen.plan.item"), in: app, "exercise editor") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-item")
            let increment = app.buttons["planItem.sets.increment"].firstMatch
            guard reveal(increment, in: app, "plus of the sets") else { return }
            XCTAssertGreaterThanOrEqual(increment.frame.height, 44)
            XCTAssertGreaterThanOrEqual(increment.frame.width, 44)
            increment.tap()
            XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.sets.value")) == "4" },
                          "Upper A plans 3 sets of the first exercise: \(value(of: app.element("planItem.sets.value")))")
            attachReducedScreenshot(named: "plan-\(launch.tag)-item-sets")
            guard see(app.element("planItem.rest.value"), in: app, "rest") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-item-rest")
            guard see(app.element("planItem.step.value"), in: app, "weight step") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-item-step")
            XCTAssertTrue(reveal(app.element("planItem.remove"), in: app, "Remove from workout"), "Remove can be reached")
            attachReducedScreenshot(named: "plan-\(launch.tag)-item-end")
        }
    }
}
