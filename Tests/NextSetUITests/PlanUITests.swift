import XCTest

/// The Plan tab: your week (drawings 50, 57, 58), one workout and one exercise in it (51, 51b, 51c, 52) and all
/// plans (59). The sample data is the example plan.
final class PlanUITests: XCTestCase {
    /// A fixed "now": Sunday 15 March 2026, 09:30 UTC. The Undo message still leaves after its 6 real seconds.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Week, a new workout

    @MainActor
    func testAddAWorkoutWithExercises() throws {
        guard let app = openPlan(UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)) else { return }
        XCTAssertEqual(app.element("plan.title").label, "Your week")
        let sentence = plain(app.element("plan.sentence").label)
        XCTAssertTrue(sentence.hasSuffix("Four workouts, three days off."), "sentence: \(sentence)")
        XCTAssertTrue(app.element("plan.day.0").label.hasPrefix("Upper A"), "label: \(app.element("plan.day.0").label)")
        attachScreenshot(named: "plan-en-light-week")

        guard require(app.element("plan.menu"), in: app, "menu of the plan") else { return }
        app.element("plan.menu").tap()
        guard require(app.buttons["Rename plan"].firstMatch, in: app, "menu") else { return }
        for item in ["Change the order", "Copy this plan", "My other plans", "Delete plan"] {
            XCTAssertTrue(app.buttons[item].firstMatch.exists, "\(item) is in the menu")
        }
        attachScreenshot(named: "plan-en-light-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)).tap()

        // A new workout opens at once, with the next colour.
        guard tap("plan.addWorkout", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "the new workout") else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "5"), "probe: \(app.probe())")
        XCTAssertTrue(app.element("planDay.name").label.hasPrefix("Workout 1"), "name: \(app.element("planDay.name").label)")

        app.element("planDay.name").tap()
        guard type("Arms day", replacing: "Workout 1", in: app) else { return }
        XCTAssertTrue(waitUntil { app.element("planDay.name").label == "Arms day" })

        app.element("planDay.weekday").tap()
        guard require(app.buttons["Wednesday"].firstMatch, in: app, "weekdays") else { return }
        app.buttons["Wednesday"].firstMatch.tap()
        XCTAssertTrue(waitUntil { self.plain(app.element("planDay.weekday").label).contains("Every Wednesday") })

        guard menu("planDay.menu", choose: "Colour", in: app) else { return }
        guard require(app.buttons["plateColor.purple"].firstMatch, in: app, "colours") else { return }
        XCTAssertTrue(app.buttons["plateColor.purple"].firstMatch.isSelected, "A new workout takes the next colour")
        XCTAssertEqual(app.buttons["plateColor.red"].firstMatch.label, "Red, Upper A")
        attachScreenshot(named: "plan-en-light-colours")
        app.buttons["plateColor.teal"].firstMatch.tap()
        XCTAssertTrue(app.buttons["plateColor.teal"].firstMatch.waitForNonExistence(timeout: 5))

        for name in ["Cable Curl", "Triceps Pushdown", "Hammer Curl"] {
            guard add(name, in: app) else { return }
        }
        XCTAssertTrue(app.element("planDay.item.2").waitForExistence(timeout: 5))
        XCTAssertTrue(app.element("planDay.item.0").label.contains("Cable Curl"), "label: \(app.element("planDay.item.0").label)")
        XCTAssertTrue(plain(app.element("planDay.summary").label).contains("sets, about"))

        goBack(in: app)
        guard require(app.element("screen.plan"), in: app, "the week") else { return }
        guard see(app.element("plan.day.4"), in: app, "the new workout in the week") else { return }
        XCTAssertTrue(app.element("plan.day.4").label.hasPrefix("Arms day"), "label: \(app.element("plan.day.4").label)")
    }

    // MARK: One workout

    @MainActor
    func testEditAnExerciseInPlace() throws {
        guard let app = openPlan(UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)) else { return }
        guard tap("plan.day.0", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
        XCTAssertTrue(app.element("planDay.item.0").label.contains("3 sets of"), "label: \(app.element("planDay.item.0").label)")
        attachScreenshot(named: "plan-en-light-day")

        guard tap("planDay.item.0", in: app) else { return }
        guard require(app.element("planItem.sets"), in: app, "the numbers of the exercise") else { return }
        attachScreenshot(named: "plan-en-light-item")
        XCTAssertTrue(app.element("planItem.rule").exists, "When the weight goes up")
        // The picture opens how to do it.
        guard tap("planItem.picture", in: app) else { return }
        guard require(app.element("screen.exerciseDetail"), in: app, "how to do it") else { return }
        goBack(in: app)
        guard require(app.element("planItem.sets"), in: app, "the card is still open") else { return }
        step("planItem.sets", up: true, in: app)
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.sets")) == "4" }, value(of: app.element("planItem.sets")))

        // Most reps goes up, then fewest passes it and pushes it along.
        step("planItem.repMax", up: true, in: app)
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.repMax")) == "13" })
        guard require(app.element("planItem.reps.reset"), in: app, "the way back") else { return }
        XCTAssertTrue(plain(app.element("planItem.reps.reset").label).hasPrefix("Only in this workout. Back to 10"))
        app.element("planItem.reps.reset").tap()
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.repMax")) == "12" })

        guard see(app.element("planItem.rest"), in: app, "rest") else { return }
        let rest = value(of: app.element("planItem.rest"))
        step("planItem.rest", up: true, in: app)
        XCTAssertTrue(waitUntil { self.value(of: app.element("planItem.rest")) != rest })
        guard see(app.element("planItem.step"), in: app, "step") else { return }
        step("planItem.step", up: true, in: app)
        guard require(app.element("planItem.step.reset"), in: app, "the way back of the step") else { return }

        // Swap keeps the sets.
        guard tap("planItem.replace", in: app) else { return }
        guard require(app.element("exercisePicker"), in: app, "the swap") else { return }
        XCTAssertTrue(app.buttons["exercisePicker.filter.muscle.chest"].firstMatch.isSelected, "The part of the exercise that goes")
        attachScreenshot(named: "plan-en-light-swap")
        guard pick("Incline Chest Press Machine", in: app) else { return }
        XCTAssertTrue(waitUntil { app.element("planItem.name").label == "Incline Chest Press Machine" })
        guard tap("planItem.header", in: app) else { return }
        XCTAssertTrue(waitUntil { app.element("planDay.item.0").label.contains("4 sets") }, app.element("planDay.item.0").label)

        // Take out, and Undo.
        guard tap("planDay.item.0", in: app) else { return }
        guard tap("planItem.remove", in: app) else { return }
        XCTAssertTrue(waitUntil { !app.element("planDay.item.0").label.contains("Incline Chest Press Machine") })
        guard undo(containing: "taken out of the plan", in: app) else { return }
        XCTAssertTrue(waitUntil { app.element("planDay.item.0").label.contains("Incline Chest Press Machine") })

        // A swipe takes out too.
        app.element("planDay.item.1").swipeLeft()
        guard require(app.buttons["Take out"].firstMatch, in: app, "swipe action") else { return }
        app.buttons["Take out"].firstMatch.tap()
        guard undo(containing: "taken out of the plan", in: app) else { return }

        // The order.
        guard menu("planDay.menu", choose: "Change the order", in: app) else { return }
        guard require(app.buttons["planDay.reorderDone"].firstMatch, in: app, "Done") else { return }
        attachScreenshot(named: "plan-en-light-order")
        app.buttons["planDay.reorderDone"].firstMatch.tap()

        // A copy of the workout stands after it, for any day.
        guard menu("planDay.menu", choose: "Copy this workout", in: app) else { return }
        guard require(app.element("screen.plan"), in: app, "the week after the copy") else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "5"), "probe: \(app.probe())")
        guard see(app.element("plan.day.1"), in: app, "the copy") else { return }
        let copy = app.element("plan.day.1").label
        XCTAssertTrue(copy.hasPrefix("Upper A copy, ") && copy.hasSuffix(", Any day"), "label: \(copy)")

        // Delete, and Undo.
        guard tap("plan.day.1", in: app) else { return }
        guard menu("planDay.menu", choose: "Delete this workout", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "4"), "probe: \(app.probe())")
        guard undo(containing: "Upper A copy", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "5"), "probe: \(app.probe())")

        // Start this workout.
        guard tap("plan.day.0", in: app) else { return }
        guard menu("planDay.menu", choose: "Start this workout", in: app) else { return }
        XCTAssertTrue(app.element("screen.workout").waitForExistence(timeout: 8), "The workout covers the plan")
    }

    // MARK: An empty workout, several at once

    /// A workout without exercises says so in the week; its button marks three exercises, in order, and adds them.
    @MainActor
    func testAnEmptyWorkoutAndAddingSeveral() throws {
        for launch in [
            UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow),
            UITestLaunch(language: .hebrew, appearance: .dark, now: Self.frozenNow),
            UITestLaunch(language: .english, textSize: .accessibilityXXXL, now: Self.frozenNow),
            UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL, now: Self.frozenNow),
        ] {
            guard let app = openPlan(launch) else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-week-top")
            guard tap("plan.addWorkout", in: app) else { return }
            guard require(app.element("screen.plan.day"), in: app, "the new workout") else { return }
            goBack(in: app)
            guard require(app.element("screen.plan"), in: app, "the week") else { return }
            guard see(app.element("plan.addExercises"), in: app, "the button of the empty workout") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-week-empty")
            app.element("plan.addExercises").tap()
            guard require(app.element("exercisePicker"), in: app, "the library") else { return }

            let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.'"))
            guard require(tiles.element(boundBy: 0), in: app, "an exercise") else { return }
            XCTAssertFalse(app.element("exercisePicker.addSelected").exists, "Nothing is marked yet")
            let count = launch.textSize == nil ? 3 : 1
            for index in 0..<count {
                tiles.element(boundBy: index).tap()
                XCTAssertTrue(tiles.element(boundBy: index).isSelected)
                XCTAssertEqual(tiles.element(boundBy: index).value as? String, String(index + 1))
            }
            attachReducedScreenshot(named: "plan-\(launch.tag)-picker-marked")
            if count == 3 {
                // Taking a mark away closes the numbers up.
                tiles.element(boundBy: 0).tap()
                XCTAssertEqual(tiles.element(boundBy: 1).value as? String, "1")
                XCTAssertEqual(tiles.element(boundBy: 2).value as? String, "2")
                tiles.element(boundBy: 0).tap()
                XCTAssertEqual(tiles.element(boundBy: 0).value as? String, "3")
            }
            app.element("exercisePicker.addSelected").tap()
            XCTAssertTrue(app.element("exercisePicker").waitForNonExistence(timeout: 8))
            XCTAssertTrue(app.element("planDay.item.\(count - 1)").waitForExistence(timeout: 5))

            guard tap("planDay.item.0", in: app) else { return }
            guard see(app.element("planItem.sets"), in: app, "the numbers") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-card")
            guard see(app.element("planItem.replace"), in: app, "Swap") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-card-end")
            app.element("planItem.replace").tap()
            guard require(app.element("exercisePicker"), in: app, "the swap") else { return }
            attachReducedScreenshot(named: "plan-\(launch.tag)-swap")
            app.terminate()
        }
    }

    // MARK: Building a plan, several plans

    @MainActor
    func testBuildAPlanAndSeveralPlans() throws {
        guard let app = openPlan(UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)) else { return }

        guard menu("plan.menu", choose: "Delete plan", in: app) else { return }
        // The message stays for 6 seconds: Undo first. That the plan can be deleted shows right below.
        guard undo(containing: "Plan deleted", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("activePlans", "1"), "probe: \(app.probe())")
        guard menu("plan.menu", choose: "Delete plan", in: app) else { return }

        // Days are chosen; a workout appears for each.
        guard require(app.element("plan.weekday.1"), in: app, "days") else { return }
        XCTAssertTrue(app.waitForProbe("plans", "0"), "probe: \(app.probe())")
        attachScreenshot(named: "plan-en-light-build-empty")
        app.element("plan.weekday.4").tap()
        guard require(app.element("plan.workout.0"), in: app, "first workout") else { return }
        app.element("plan.weekday.1").tap()
        XCTAssertTrue(app.waitForProbe("planDays", "2"), "probe: \(app.probe())")
        XCTAssertEqual(plain(app.element("plan.workout.0").label), "Workout 1, Sunday, no exercises yet")
        attachScreenshot(named: "plan-en-light-build")

        guard tap("plan.addExercises", in: app) else { return }
        guard require(app.element("exercisePicker"), in: app, "the library opens at once") else { return }
        app.buttons["exercisePicker.cancel"].firstMatch.tap()
        goBack(in: app)

        guard tap("plan.addExample", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("planDays", "4"), "probe: \(app.probe())")

        // Rename, copy (not in use).
        guard menu("plan.menu", choose: "Rename plan", in: app) else { return }
        guard type("Spring", replacing: "My plan", in: app) else { return }
        XCTAssertTrue(waitUntil { self.plain(app.element("plan.sentence").label).hasPrefix("Spring.") })
        guard menu("plan.menu", choose: "Copy this plan", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("plans", "2"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["activePlans"], "1")
        guard require(app.element("plan.setActive"), in: app, "the copy is open and not in use") else { return }
        goBack(in: app)

        // All plans.
        guard menu("plan.menu", choose: "My other plans", in: app) else { return }
        guard require(app.element("plans.row.1"), in: app, "both plans") else { return }
        XCTAssertTrue(app.element("plans.row.0").label.contains("the one you train with"), app.element("plans.row.0").label)
        attachScreenshot(named: "plan-en-light-plans")
        app.element("plans.use.1").tap()
        XCTAssertTrue(waitUntil { app.element("plans.row.1").label.contains("the one you train with") })

        guard tap("plans.new", in: app) else { return }
        guard require(app.buttons["Empty"].firstMatch, in: app, "what the new plan starts with") else { return }
        XCTAssertTrue(app.buttons["Copy of the example"].firstMatch.exists)
        app.buttons["Empty"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("plans", "3"), "probe: \(app.probe())")
        goBack(in: app)

        app.element("plans.row.2").swipeLeft()
        guard require(app.buttons["Delete"].firstMatch, in: app, "swipe to delete") else { return }
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("plans", "2"), "probe: \(app.probe())")
        guard undo(containing: "Plan deleted", in: app) else { return }
        XCTAssertTrue(app.waitForProbe("plans", "3"), "probe: \(app.probe())")
    }

    @MainActor
    func testOrderOfTheWorkouts() throws {
        guard let app = openPlan(UITestLaunch(language: .english, appearance: .light, textSize: .accessibilityXXXL, now: Self.frozenNow)) else { return }
        attachReducedScreenshot(named: "plan-en-light-ax-week")
        guard menu("plan.menu", choose: "Change the order", in: app) else { return }
        guard require(app.element("plan.order.0.down"), in: app, "move buttons") else { return }
        XCTAssertGreaterThanOrEqual(app.element("plan.order.0.down").frame.height, 44)
        app.element("plan.order.0.down").tap()
        attachReducedScreenshot(named: "plan-en-light-ax-order")
        guard tap("plan.sortByWeekday", in: app) else { return }
        XCTAssertTrue(app.element("plan.sortByWeekday").waitForNonExistence(timeout: 5), "Sorted by day again")
        app.buttons["plan.reorderDone"].firstMatch.tap()

        guard tap("plan.day.0", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
        attachReducedScreenshot(named: "plan-en-light-ax-day")
        guard menu("planDay.menu", choose: "Change the order", in: app) else { return }
        guard require(app.element("planDay.item.0.down"), in: app, "move buttons") else { return }
        let first = app.element("planDay.item.0").label
        app.element("planDay.item.0.down").tap()
        XCTAssertTrue(waitUntil { app.element("planDay.item.1").label == first })
        app.buttons["planDay.reorderDone"].firstMatch.tap()
        guard tap("planDay.item.0", in: app) else { return }
        guard see(app.element("planItem.sets"), in: app, "sets") else { return }
        attachReducedScreenshot(named: "plan-en-light-ax-item")
        guard see(app.element("planItem.remove"), in: app, "Take out") else { return }
        attachReducedScreenshot(named: "plan-en-light-ax-item-end")
    }

    // MARK: Hebrew

    @MainActor
    func testPlanInHebrew() throws {
        let launches = [
            UITestLaunch(language: .hebrew, appearance: .dark, now: Self.frozenNow),
            UITestLaunch(language: .hebrew, appearance: .light, now: Self.frozenNow),
        ]
        for launch in launches {
            guard let app = openPlan(launch) else { return }
            XCTAssertEqual(app.element("plan.title").label, "השבוע שלך")
            XCTAssertTrue(app.element("plan.sentence").label.contains("ארבעה אימונים"), app.element("plan.sentence").label)
            attachScreenshot(named: "plan-\(launch.tag)-week")

            guard tap("plan.day.0", in: app) else { return }
            guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
            XCTAssertTrue(app.element("planDay.item.0").label.contains("3 סטים"), app.element("planDay.item.0").label)
            attachScreenshot(named: "plan-\(launch.tag)-day")
            guard tap("planDay.item.0", in: app) else { return }
            guard require(app.element("planItem.sets"), in: app, "the numbers") else { return }
            XCTAssertEqual(app.element("planItem.sets").label, "סטים")
            attachScreenshot(named: "plan-\(launch.tag)-item")
            app.element("planDay.menu").tap()
            guard require(app.buttons["להתחיל את האימון הזה"].firstMatch, in: app, "menu") else { return }
            XCTAssertTrue(app.buttons["מחיקת האימון מהתוכנית"].firstMatch.exists)
            app.buttons["צבע"].firstMatch.tap()
            guard require(app.buttons["plateColor.red"].firstMatch, in: app, "colours") else { return }
            XCTAssertTrue(app.buttons["plateColor.red"].firstMatch.label.contains("אדום"))
            attachScreenshot(named: "plan-\(launch.tag)-colours")
        }
    }

    @MainActor
    func testPlanAtTheLargestTextInHebrew() throws {
        guard let app = openPlan(UITestLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL, now: Self.frozenNow)) else { return }
        attachReducedScreenshot(named: "plan-he-dark-ax-week")
        guard tap("plan.day.0", in: app) else { return }
        guard require(app.element("screen.plan.day"), in: app, "Upper A") else { return }
        attachReducedScreenshot(named: "plan-he-dark-ax-day")
        guard tap("planDay.item.0", in: app) else { return }
        guard see(app.element("planItem.sets"), in: app, "sets") else { return }
        attachReducedScreenshot(named: "plan-he-dark-ax-item")
    }

    // MARK: Helpers

    @MainActor
    private func openPlan(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openTab(.plan), "The Plan tab opens")
        guard require(app.element("screen.plan"), in: app, "plan screen") else { return nil }
        return app
    }

    /// Scrolls until `element` can be tapped: down first, then back up.
    @MainActor
    private func see(_ element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        if element.waitForExistence(timeout: 3), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: 8) { return true }
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 10 {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        return require(element, in: app, what) && element.isHittable
    }

    @MainActor
    private func tap(_ identifier: String, in app: XCUIApplication) -> Bool {
        let control = app.element(identifier)
        guard see(control, in: app, identifier) else { return false }
        control.tap()
        return true
    }

    /// Opens a menu and chooses an item by its words.
    @MainActor
    private func menu(_ identifier: String, choose title: String, in app: XCUIApplication) -> Bool {
        let button = app.element(identifier)
        guard require(button, in: app, identifier) else { return false }
        button.tap()
        let item = app.buttons[title].firstMatch
        if !item.waitForExistence(timeout: 5) { button.tap() }
        guard require(item, in: app, "\(title) in the menu") else { return false }
        item.tap()
        return true
    }

    /// The minus or plus of a stepper row, which is one adjustable element: they stand at its trailing end.
    @MainActor
    private func step(_ identifier: String, up: Bool, in app: XCUIApplication) {
        let row = app.element(identifier)
        guard see(row, in: app, identifier) else { return }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: row.frame.width - (up ? 23 : 141), dy: 0))
            .tap()
    }

    /// Replaces the text of the alert that asks for one.
    @MainActor
    private func type(_ text: String, replacing old: String, in app: XCUIApplication) -> Bool {
        let field = app.alerts.textFields.firstMatch
        guard require(field, in: app, "the field of the alert") else { return false }
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2))
        field.typeText(text)
        app.alerts.buttons["Save"].firstMatch.tap()
        return true
    }

    /// Chooses an exercise in the open picker.
    @MainActor
    private func pick(_ name: String, adding: Bool = false, in app: XCUIApplication) -> Bool {
        let field = app.element("exercisePicker.search")
        guard require(field, in: app, "search of the picker") else { return false }
        field.tap()
        field.typeText(name)
        let row = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.' AND label BEGINSWITH %@", name))
            .firstMatch
        guard require(row, in: app, "\(name) in the picker") else { return false }
        row.tap()
        // Adding marks and then adds; swapping is one tap.
        if adding {
            let button = app.element("exercisePicker.addSelected")
            guard require(button, in: app, "the button that adds") else { return false }
            button.tap()
        }
        return app.element("exercisePicker").waitForNonExistence(timeout: 8)
    }

    @MainActor
    private func add(_ name: String, in app: XCUIApplication) -> Bool {
        guard tap("planDay.addExercise", in: app) else { return false }
        return pick(name, adding: true, in: app)
    }

    /// The Undo message: what it says, then its button.
    @MainActor
    private func undo(containing words: String, in app: XCUIApplication) -> Bool {
        let message = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        guard require(message, in: app, "message with \(words)") else { return false }
        let button = app.buttons["Undo"].firstMatch
        guard require(button, in: app, "Undo") else { return false }
        button.tap()
        return true
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func value(of element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    /// `text` without invisible direction marks: a formatter may wrap a name or a number in them.
    private func plain(_ text: String) -> String {
        let marks: Set<UInt32> = [0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x2066, 0x2067, 0x2068, 0x2069]
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !marks.contains($0.value) }))
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 8, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return condition()
    }
}
