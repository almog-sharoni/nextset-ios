import XCTest

/// All exercises (drawing 53), the picker sheet, exercise settings (54), your own exercise (55) and the movement
/// picker (56). The sample data is the example plan, with history where a test says so.
final class LibraryUITests: XCTestCase {
    /// A fixed "now": Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Search and filters

    @MainActor
    func testSearchAndFilters() throws {
        guard let app = openLibrary(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.frozenNow)) else { return }
        XCTAssertTrue(app.staticTexts["All exercises"].firstMatch.exists)
        attachScreenshot(named: "library-en-light")

        let chest = app.buttons["library.filter.muscle.chest"].firstMatch
        guard require(chest, in: app, "Chest chip") else { return }
        chest.tap()
        XCTAssertTrue(chest.isSelected)
        XCTAssertTrue(row("Chest Press Machine", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(row("Chest Press Machine", in: app).label.contains("Last "), row("Chest Press Machine", in: app).label)
        attachScreenshot(named: "library-en-light-chest")
        app.buttons["library.filter.muscle.all"].firstMatch.tap()

        guard search("incline chest", in: app) else { return }
        XCTAssertTrue(row("Incline Chest Press Machine", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(row("Lat Pulldown", in: app).exists)
        app.buttons["library.search.clear"].firstMatch.tap()

        guard require(app.element("library.filter.equipment"), in: app, "filter menu") else { return }
        chest.tap()
        // The menu stands at the end of the chips. It cannot be asked whether it is hittable while it is off screen.
        let window = app.windows.firstMatch
        let origin = window.coordinate(withNormalizedOffset: .zero)
        let chipRow = chest.frame.midY
        for _ in 0..<5 where app.element("library.filter.equipment").frame.maxX > window.frame.width {
            origin.withOffset(CGVector(dx: window.frame.width - 24, dy: chipRow))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 24, dy: chipRow)))
        }
        app.element("library.filter.equipment").tap()
        guard require(app.buttons["Dumbbell"].firstMatch, in: app, "equipment") else { return }
        app.buttons["Dumbbell"].firstMatch.tap()
        XCTAssertTrue(waitUntil { app.element("library.filter.equipment").value as? String == "Dumbbell" })
        XCTAssertFalse(row("Chest Press Machine", in: app).exists, "Only dumbbell exercises")

        guard search("zzqq", in: app) else { return }
        guard require(app.element("library.empty"), in: app, "nothing found") else { return }
        XCTAssertEqual(app.element("library.empty").label, "Nothing found. Add it as your own?")
        XCTAssertEqual(app.element("library.empty.add").label, "Add \"zzqq\"")
        attachScreenshot(named: "library-en-light-nothing")
        app.element("library.empty.clear").tap()
        XCTAssertTrue(app.buttons["library.filter.muscle.all"].firstMatch.isSelected)
    }

    // MARK: Your own exercise

    @MainActor
    func testCreateAnOwnExerciseAndFindItInThePicker() throws {
        guard let app = openLibrary(UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)) else { return }
        let before = Int(app.probe()["exercises"] ?? "") ?? 0
        app.element("library.add").tap()
        guard require(app.element("exerciseEditor.name"), in: app, "the form") else { return }
        XCTAssertFalse(app.element("exerciseEditor.add").isEnabled, "A name is needed")
        type("Chest Press Machine", into: app.element("exerciseEditor.name"))
        guard require(app.element("exerciseEditor.problem.duplicate"), in: app, "the name is taken") else { return }
        XCTAssertEqual(app.element("exerciseEditor.problem.duplicate").label, "You already have this one. Add a seat or pin to keep two apart.")

        type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 24) + "Sled Push", into: app.element("exerciseEditor.name"))
        XCTAssertTrue(app.element("exerciseEditor.problem.duplicate").waitForNonExistence(timeout: 5))
        type("\n", into: app.element("exerciseEditor.name"))
        XCTAssertFalse(app.element("exerciseEditor.add").isEnabled, "A muscle is needed")
        attachScreenshot(named: "library-en-light-own")
        app.element("exerciseEditor.muscleGroup").tap()
        let chest = app.buttons
            .matching(NSPredicate(format: "label == 'Chest' AND NOT identifier BEGINSWITH 'library.'"))
            .firstMatch
        guard require(chest, in: app, "the muscles") else { return }
        chest.tap()
        XCTAssertTrue(waitUntil { app.element("exerciseEditor.add").isEnabled }, "Name and muscle are enough")
        XCTAssertFalse(app.element("exerciseEditor.rest").exists, "The usual numbers are behind one row")
        app.element("exerciseEditor.more").tap()
        guard require(app.element("exerciseEditor.loadType"), in: app, "more settings") else { return }
        attachScreenshot(named: "library-en-light-own-more")
        app.element("exerciseEditor.more").tap()

        app.element("exerciseEditor.picture").tap()
        guard require(app.element("movementPicker.none"), in: app, "movement picker") else { return }
        attachScreenshot(named: "library-en-light-movements")
        app.element("movementPicker.filter.thighs").tap()
        app.element("movementPicker.none").tap()
        XCTAssertTrue(app.element("movementPicker.none").waitForNonExistence(timeout: 5))

        guard see(app.element("exerciseEditor.add"), in: app, "Add exercise") else { return }
        app.element("exerciseEditor.add").tap()
        XCTAssertTrue(app.waitForProbe("exercises", String(before + 1)), "probe: \(app.probe())")

        app.terminate()
        let relaunched = launchApp(UITestLaunch(language: .english, appearance: .light, keepsData: true, showsGallery: true, now: Self.frozenNow))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tab bar", timeout: Self.launchTimeout) else { return }
        guard openPicker(in: relaunched) else { return }
        guard search("Sled", prefix: "exercisePicker", in: relaunched) else { return }
        let found = relaunched.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.' AND label BEGINSWITH 'Sled Push'"))
            .firstMatch
        guard require(found, in: relaunched, "the own exercise in the picker") else { return }
        found.tap()
        XCTAssertTrue(relaunched.element("exercisePicker").waitForNonExistence(timeout: 5))
        XCTAssertEqual(relaunched.element("seams.picker.result").label, "Picked: Sled Push")

        // Searched for and not there: the text becomes the name.
        guard openPicker(in: relaunched) else { return }
        guard search("Zercher carry", prefix: "exercisePicker", in: relaunched) else { return }
        guard require(relaunched.element("exercisePicker.empty"), in: relaunched, "nothing found") else { return }
        relaunched.element("exercisePicker.empty.add").tap()
        guard require(relaunched.element("exerciseEditor.name"), in: relaunched, "the form") else { return }
        XCTAssertEqual(relaunched.element("exerciseEditor.name").value as? String, "Zercher carry")
    }

    // MARK: Settings of an exercise

    @MainActor
    func testEditTheNumbersOfAnExercise() throws {
        let launch = UITestLaunch(language: .english, appearance: .light, now: Self.frozenNow)
        guard let app = openLibrary(launch) else { return }
        guard openSettings(of: "Chest Press Machine", in: app) else { return }
        XCTAssertEqual(app.element("libraryExercise.name").label, "Chest Press Machine")
        attachScreenshot(named: "library-en-light-settings")
        XCTAssertTrue(app.element("libraryExercise.planUse").exists || app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'libraryExercise.planUse.'")).firstMatch.exists, "Its workout is named")

        step("exerciseEditor.repMax", up: true, in: app)
        XCTAssertTrue(waitUntil { self.value("exerciseEditor.repMax", in: app) == "13" })
        step("exerciseEditor.repMin", up: false, in: app)
        XCTAssertTrue(waitUntil { self.value("exerciseEditor.repMin", in: app) == "9" })
        let rest = value("exerciseEditor.rest", in: app)
        step("exerciseEditor.rest", up: true, in: app)
        XCTAssertTrue(waitUntil { self.value("exerciseEditor.rest", in: app) != rest })
        let changedRest = value("exerciseEditor.rest", in: app)

        // A step of nothing is refused; a typed one is kept.
        guard typeValue(of: "exerciseEditor.step", "0", in: app) else { return }
        guard require(app.alerts.staticTexts["Enter a weight step above zero."].firstMatch, in: app, "why") else { return }
        app.alerts.buttons["OK"].firstMatch.tap()
        guard typeValue(of: "exerciseEditor.step", "3", in: app) else { return }
        XCTAssertTrue(waitUntil { self.value("exerciseEditor.step", in: app).hasPrefix("3 ") }, value("exerciseEditor.step", in: app))

        guard tap("exerciseEditor.machine", in: app) else { return }
        guard answer("Seat 4", in: app) else { return }
        XCTAssertTrue(waitUntil { app.element("exerciseEditor.machine").label.contains("Seat 4") })

        guard tap("exerciseEditor.loadType", in: app) else { return }
        guard require(app.element("exerciseEditor.loadType.platesOnly"), in: app, "the choices") else { return }
        attachScreenshot(named: "library-en-light-weight-means")
        app.element("exerciseEditor.loadType.platesOnly").tap()
        XCTAssertTrue(waitUntil { app.element("exerciseEditor.loadType").label.contains("Plates only") })

        guard see(app.element("exerciseEditor.video"), in: app, "video link") else { return }
        app.element("exerciseEditor.video").tap()
        guard answer("not a link", in: app) else { return }
        guard require(app.alerts.buttons["OK"].firstMatch, in: app, "why the link is refused") else { return }
        app.alerts.buttons["OK"].firstMatch.tap()
        guard tap("exerciseEditor.notes", in: app) else { return }
        guard answer("Elbows down", in: app) else { return }

        app.terminate()
        let again = launchApp(UITestLaunch(language: .english, appearance: .light, keepsData: true, now: Self.frozenNow))
        guard require(again.tabBars.firstMatch, in: again, "tab bar", timeout: Self.launchTimeout) else { return }
        guard openLibrary(in: again), openSettings(of: "Chest Press Machine", in: again) else { return }
        XCTAssertEqual(value("exerciseEditor.repMax", in: again), "13")
        XCTAssertEqual(value("exerciseEditor.repMin", in: again), "9")
        XCTAssertEqual(value("exerciseEditor.rest", in: again), changedRest)
        XCTAssertTrue(value("exerciseEditor.step", in: again).hasPrefix("3 "))
        XCTAssertTrue(again.element("exerciseEditor.machine").label.contains("Seat 4"))
        guard see(again.element("exerciseEditor.notes"), in: again, "notes") else { return }
        XCTAssertTrue(again.element("exerciseEditor.notes").label.contains("Elbows down"))
    }

    @MainActor
    func testPutAwayDeleteAndUndo() throws {
        guard let app = openLibrary(UITestLaunch(language: .english, appearance: .light, data: .history, now: Self.frozenNow)) else { return }
        let count = app.probe()["exercises"] ?? ""

        // Done before: it can be put away, not deleted.
        guard openSettings(of: "Chest Press Machine", in: app) else { return }
        guard require(app.element("libraryExercise.menu"), in: app, "menu") else { return }
        app.element("libraryExercise.menu").tap()
        guard require(app.buttons["Put away"].firstMatch, in: app, "Put away") else { return }
        XCTAssertFalse(app.buttons["Delete"].firstMatch.exists, "An exercise with history stays")
        app.buttons["Put away"].firstMatch.tap()

        // The message brings it back. It stays for 6 seconds and every query costs one or two on CI: Undo first,
        // on the screen where the exercise was put away.
        guard require(app.buttons["Undo"].firstMatch, in: app, "Undo") else { return }
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(waitUntil { !app.element("libraryExercise.archived").exists }, "It is back")
        goBack(in: app)
        // The search is still there.
        XCTAssertTrue(row("Chest Press Machine", in: app).waitForExistence(timeout: 5))

        // Put away for good, it is not offered any more.
        app.buttons["library.search.clear"].firstMatch.tap()
        guard openSettings(of: "Chest Press Machine", in: app) else { return }
        app.element("libraryExercise.menu").tap()
        guard require(app.buttons["Put away"].firstMatch, in: app, "Put away") else { return }
        app.buttons["Put away"].firstMatch.tap()
        guard require(app.element("libraryExercise.archived"), in: app, "it says so again") else { return }
        goBack(in: app)
        XCTAssertTrue(waitUntil { !self.row("Chest Press Machine", in: app).exists }, "Put away exercises are not offered")
        app.buttons["library.search.clear"].firstMatch.tap()

        // Never done: it can be deleted, with Undo. Undo first, as above.
        guard openSettings(of: "Hack Squat", in: app) else { return }
        app.element("libraryExercise.menu").tap()
        guard require(app.buttons["Delete"].firstMatch, in: app, "Delete") else { return }
        app.buttons["Delete"].firstMatch.tap()
        guard require(app.buttons["Undo"].firstMatch, in: app, "Undo") else { return }
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("exercises", count), "probe: \(app.probe())")

        // And without Undo it is gone.
        guard require(row("Hack Squat", in: app), in: app, "it is back") else { return }
        app.buttons["library.search.clear"].firstMatch.tap()
        guard openSettings(of: "Hack Squat", in: app) else { return }
        app.element("libraryExercise.menu").tap()
        guard require(app.buttons["Delete"].firstMatch, in: app, "Delete") else { return }
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(waitUntil { app.probe()["exercises"] != count }, "probe: \(app.probe())")
    }

    @MainActor
    func testDetailsOfAnExerciseAndWhatWasDoneRecently() throws {
        let launch = UITestLaunch(language: .english, appearance: .light, data: .history, showsGallery: true, now: Self.frozenNow)
        guard let app = openLibrary(launch) else { return }
        guard search("Chest Press Machine", in: app) else { return }
        guard require(row("Chest Press Machine", in: app), in: app, "the exercise") else { return }
        row("Chest Press Machine", in: app).tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "one exercise") else { return }

        guard openPicker(in: app) else { return }
        XCTAssertTrue(app.staticTexts["Recently done"].firstMatch.waitForExistence(timeout: 5))
        attachScreenshot(named: "library-en-light-picker")
    }

    // MARK: Hebrew and large text

    @MainActor
    func testScreensInHebrew() throws {
        for appearance in [UITestAppearance.dark, .light] {
            let launch = UITestLaunch(language: .hebrew, appearance: appearance, data: .history, now: Self.frozenNow)
            guard let app = openLibrary(launch) else { return }
            XCTAssertTrue(app.staticTexts["כל התרגילים"].firstMatch.exists)
            attachScreenshot(named: "library-\(launch.tag)")
            guard openSettings(of: "Chest Press Machine", in: app) else { return }
            XCTAssertTrue(app.staticTexts["הגדרות התרגיל"].firstMatch.exists)
            attachScreenshot(named: "library-\(launch.tag)-settings")
            goBack(in: app)
            app.element("library.add").tap()
            guard require(app.element("exerciseEditor.name"), in: app, "the form") else { return }
            attachScreenshot(named: "library-\(launch.tag)-own")
            app.element("exerciseEditor.more").tap()
            guard require(app.element("exerciseEditor.loadType"), in: app, "more settings") else { return }
            attachScreenshot(named: "library-\(launch.tag)-own-more")
            app.element("exerciseEditor.more").tap()
            app.element("exerciseEditor.picture").tap()
            guard require(app.element("movementPicker.none"), in: app, "movement picker") else { return }
            XCTAssertEqual(app.element("movementPicker.none").label, "בלי תמונה, רק השריר")
            attachScreenshot(named: "library-\(launch.tag)-movements")
        }
    }

    @MainActor
    func testScreensAtTheLargestText() throws {
        for language in [UITestLanguage.english, .hebrew] {
            let launch = UITestLaunch(language: language, textSize: .accessibilityXXXL, now: Self.frozenNow)
            guard let app = openLibrary(launch) else { return }
            attachReducedScreenshot(named: "library-\(launch.tag)-ax")
            guard openSettings(of: "Chest Press Machine", in: app) else { return }
            attachReducedScreenshot(named: "library-\(launch.tag)-ax-settings")
            guard see(app.element("exerciseEditor.rest"), in: app, "rest") else { return }
            attachReducedScreenshot(named: "library-\(launch.tag)-ax-numbers")
            goBack(in: app)
            app.element("library.add").tap()
            guard require(app.element("exerciseEditor.name"), in: app, "the form") else { return }
            attachReducedScreenshot(named: "library-\(launch.tag)-ax-own")
            guard tap("exerciseEditor.more", in: app) else { return }
            guard see(app.element("exerciseEditor.loadType"), in: app, "more settings") else { return }
            attachReducedScreenshot(named: "library-\(launch.tag)-ax-own-more")
        }
    }

    // MARK: Helpers

    @MainActor
    private func openLibrary(in app: XCUIApplication) -> Bool {
        XCTAssertTrue(app.openScreen(.library), "The library opens")
        return require(app.element("screen.library"), in: app, "exercise library")
    }

    @MainActor
    private func openLibrary(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout), openLibrary(in: app) else { return nil }
        return app
    }

    /// Opens the exercise picker of the seam gallery.
    @MainActor
    private func openPicker(in app: XCUIApplication) -> Bool {
        XCTAssertTrue(app.openScreen(.seams), "The seam gallery opens")
        guard require(app.element("screen.seams"), in: app, "seam gallery") else { return false }
        guard tap("seams.picker.open", in: app) else { return false }
        return require(app.element("exercisePicker"), in: app, "exercise picker")
    }

    /// The picture of the library whose exercise name starts with `name`.
    @MainActor
    private func row(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'library.row.' AND label BEGINSWITH %@", name)).firstMatch
    }

    /// Searches for the exercise and chooses "Exercise settings" in the menu of its picture.
    @MainActor
    private func openSettings(of name: String, in app: XCUIApplication) -> Bool {
        guard search(name, clearing: true, in: app) else { return false }
        let tile = row(name, in: app)
        guard require(tile, in: app, name) else { return false }
        tile.press(forDuration: 1.3)
        let item = app.buttons["library.row.settings"].firstMatch
        if !item.waitForExistence(timeout: 5) {
            // A busy simulator takes a long press for a tap now and then.
            if app.element("screen.exerciseDetail").exists { goBack(in: app) }
            guard require(tile, in: app, name) else { return false }
            tile.press(forDuration: 2)
        }
        guard require(item, in: app, "Exercise settings in the menu") else { return false }
        item.tap()
        return require(app.element("libraryExercise.name"), in: app, "settings of \(name)")
    }

    @MainActor
    private func search(_ text: String, prefix: String = "library", clearing: Bool = false, in app: XCUIApplication) -> Bool {
        if clearing {
            let clear = app.buttons["\(prefix).search.clear"].firstMatch
            if clear.exists { clear.tap() }
        }
        let field = app.element("\(prefix).search")
        guard require(field, in: app, "search field") else { return false }
        field.tap()
        field.typeText(text)
        return true
    }

    @MainActor
    private func type(_ text: String, into field: XCUIElement) {
        // A tap near the end puts the cursor after the text.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(text)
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

    /// The minus or plus of a stepper row, which is one adjustable element: they stand at its trailing end.
    @MainActor
    private func step(_ identifier: String, up: Bool, in app: XCUIApplication) {
        let row = app.element(identifier)
        guard see(row, in: app, identifier) else { return }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: row.frame.width - (up ? 23 : 141), dy: 0))
            .tap()
    }

    /// Taps the number of a stepper row and types another one.
    @MainActor
    private func typeValue(of identifier: String, _ text: String, in app: XCUIApplication) -> Bool {
        let row = app.element(identifier)
        guard see(row, in: app, identifier) else { return false }
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .withOffset(CGVector(dx: row.frame.width - 82, dy: 0))
            .tap()
        return answer(text, in: app)
    }

    /// Replaces the text of the alert that asks for one, and saves.
    @MainActor
    private func answer(_ text: String, in app: XCUIApplication) -> Bool {
        let field = app.alerts.textFields.firstMatch
        guard require(field, in: app, "the field of the alert") else { return false }
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let old = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2) + text)
        app.alerts.buttons["Save"].firstMatch.tap()
        return true
    }

    @MainActor
    private func value(_ identifier: String, in app: XCUIApplication) -> String {
        let element = app.element(identifier)
        guard element.waitForExistence(timeout: 5) else { return "" }
        let marks: Set<UInt32> = [0x200E, 0x200F, 0x2066, 0x2067, 0x2068, 0x2069]
        let text = element.value as? String ?? ""
        return String(String.UnicodeScalarView(text.unicodeScalars.filter { !marks.contains($0.value) }))
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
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
