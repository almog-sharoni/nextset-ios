import XCTest

/// The exercise library (More tab) and the shared exercise picker: search and filters, creating a
/// custom exercise and finding it in the picker, editing weight step and rest, the checks of the
/// editor, archive, restore and delete, and screenshots in both languages, both appearances and at
/// the largest text size.
///
/// The picker is opened through the seam gallery (`-uiTestingGallery`), where it reports its choice.
final class LibraryUITests: XCTestCase {
    /// A fixed "now" for the launches with seeded history: Sunday 15 March 2026, 09:30 UTC.
    private static let frozenNow = "2026-03-15T09:30:00Z"

    /// Seeded exercises (`SeedData.ExerciseID`).
    private enum Seeded {
        static let chestPressMachine = "4E585453-4554-4001-8000-000000000001"
        static let seatedCableRow = "4E585453-4554-4001-8000-000000000005"
        static let oneArmDBRow = "4E585453-4554-4001-8000-000000000006"
        static let legPress = "4E585453-4554-4001-8000-000000000014"
        static let chestSupportedDBRow = "4E585453-4554-4001-8000-000000000024"
        static let hackSquat = "4E585453-4554-4001-8000-000000000030"
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: Helpers

    /// Launches the app and opens the More tab.
    @MainActor
    private func openMore(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return nil }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        return app
    }

    /// Opens the library from the More tab.
    @MainActor
    private func openLibrary(in app: XCUIApplication) -> Bool {
        let row = app.element("more.library")
        guard require(row, in: app, "library row of the More tab") else { return false }
        row.tap()
        if !app.element("screen.more.library").waitForExistence(timeout: 8), row.exists, row.isHittable {
            row.tap()
        }
        return require(app.element("screen.more.library"), in: app, "exercise library")
    }

    /// Launches the app and opens the library.
    @MainActor
    private func openLibrary(_ launch: UITestLaunch) -> XCUIApplication? {
        guard let app = openMore(launch), openLibrary(in: app) else { return nil }
        return app
    }

    /// Opens the exercise picker of the seam gallery from the More tab.
    @MainActor
    private func openPicker(in app: XCUIApplication) -> Bool {
        let row = app.element("more.seams")
        guard reveal(row, in: app, "Seams row") else { return false }
        row.tap()
        if !app.element("screen.seams").waitForExistence(timeout: 8), row.exists, row.isHittable {
            row.tap()
        }
        guard require(app.element("screen.seams"), in: app, "seam gallery") else { return false }
        let open = app.element("seams.picker.open")
        guard reveal(open, in: app, "button that opens the picker") else { return false }
        open.tap()
        return require(app.element("exercisePicker"), in: app, "exercise picker")
    }

    /// Scrolls until `element` can be tapped: down the list first, then back up.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, _ what: String, maxSwipes: Int = 8) -> Bool {
        if element.waitForExistence(timeout: 2), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: maxSwipes) { return true }
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        return require(element, in: app, what) && element.isHittable
    }

    @MainActor
    private func goBack(in app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func libraryRow(_ exerciseID: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons["library.row.\(exerciseID)"].firstMatch
    }

    /// The first row of the library whose exercise name starts with `name`.
    @MainActor
    private func libraryRow(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH 'library.row.' AND label BEGINSWITH %@", name))
            .firstMatch
    }

    @MainActor
    private func pickerRows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.'"))
    }

    /// Types into the search field of the screen, after `deleting` characters of what is there.
    @MainActor
    private func search(_ text: String, deleting: Int = 0, in app: XCUIApplication) -> Bool {
        let field = app.searchFields.firstMatch
        guard require(field, in: app, "search field") else { return false }
        field.tap()
        if deleting > 0 {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: deleting))
        }
        field.typeText(text)
        return true
    }

    private func text(of field: XCUIElement) -> String {
        field.value as? String ?? ""
    }

    /// Puts the cursor at the end of a text field's text, removes `count` characters and types `text`.
    @MainActor
    private func retype(_ field: XCUIElement, deleting count: Int, typing text: String) {
        // A tap in the middle of a field can put the cursor in front of a short text.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        if count > 0 {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count))
        }
        if !text.isEmpty {
            field.typeText(text)
        }
    }

    /// Taps a stepper of the editor. SwiftUI shows its two buttons in more than one way, depending on
    /// the system version.
    @MainActor
    private func step(_ identifier: String, up: Bool, times: Int = 1, in app: XCUIApplication) {
        let name = up ? "Increment" : "Decrement"
        for _ in 0..<times {
            let direct = app.buttons["\(identifier)-\(name)"].firstMatch
            let stepper = app.steppers[identifier].firstMatch
            if direct.exists {
                direct.tap()
            } else if stepper.exists, stepper.buttons[name].firstMatch.exists {
                stepper.buttons[name].firstMatch.tap()
            } else if stepper.exists, stepper.buttons.count == 2 {
                stepper.buttons.element(boundBy: up ? 1 : 0).tap()
            } else {
                let whole = stepper.exists ? stepper : app.element(identifier)
                whole.coordinate(withNormalizedOffset: CGVector(dx: up ? 0.75 : 0.25, dy: 0.5)).tap()
            }
        }
    }

    /// Waits until the label of an element contains `text`; on a timeout saves the accessibility tree.
    @MainActor
    private func expectLabel(
        of identifier: String,
        contains text: String,
        in app: XCUIApplication,
        _ message: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let element = app.element(identifier)
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline, !(element.exists && element.label.contains(text)) {
            Thread.sleep(forTimeInterval: 0.2)
        }
        guard element.exists, element.label.contains(text) else {
            attachHierarchy(of: app, named: "hierarchy-\(identifier)")
            XCTFail("\(message): \"\(element.exists ? element.label : "missing")\" has no \"\(text)\"", file: file, line: line)
            return
        }
    }

    /// Closes the keyboard of the editor with its Done button, when it is up.
    @MainActor
    private func closeKeyboard(in app: XCUIApplication) {
        let done = app.buttons["exerciseEditor.keyboardDone"].firstMatch
        if done.waitForExistence(timeout: 2), done.isHittable {
            done.tap()
        }
    }

    // MARK: Search and filters

    /// The list is grouped by muscle group; chips, the equipment menu and the search narrow it, an
    /// active filter says so, and "Clear filters" brings everything back.
    @MainActor
    func testSearchAndFiltersInEnglish() throws {
        guard let app = openLibrary(UITestLaunch(language: .english)) else { return }
        XCTAssertTrue(app.navigationBars["Exercise library"].firstMatch.exists)
        XCTAssertEqual(app.searchFields.firstMatch.placeholderValue, "Search exercises")

        let chestPress = libraryRow(Seeded.chestPressMachine, in: app)
        guard require(chestPress, in: app, "row of Chest Press Machine") else { return }
        XCTAssertTrue(chestPress.label.hasPrefix("Chest Press Machine"), "label: \(chestPress.label)")
        XCTAssertTrue(chestPress.label.contains("Machine"), "The caption names the equipment: \(chestPress.label)")
        XCTAssertGreaterThanOrEqual(chestPress.frame.height, 44)
        XCTAssertTrue(app.staticTexts["Chest"].firstMatch.exists || app.staticTexts["CHEST"].firstMatch.exists, "Sections by muscle group")
        XCTAssertFalse(app.buttons["library.filter.clear"].firstMatch.exists, "Nothing to clear without a filter")
        attachScreenshot(named: "library-en-light")

        // Muscle group.
        let all = app.buttons["library.filter.muscle.all"].firstMatch
        let back = app.buttons["library.filter.muscle.back"].firstMatch
        guard require(back, in: app, "chip of the back muscles") else { return }
        XCTAssertEqual(all.label, "All muscle groups")
        XCTAssertTrue(all.isSelected, "\"All\" is the choice at first")
        XCTAssertGreaterThanOrEqual(back.frame.height, 44)
        back.tap()
        XCTAssertTrue(chestPress.waitForNonExistence(timeout: 5), "A chest exercise is not a back exercise")
        XCTAssertTrue(libraryRow(Seeded.seatedCableRow, in: app).exists)
        XCTAssertTrue(libraryRow(Seeded.oneArmDBRow, in: app).exists)
        XCTAssertTrue(back.isSelected, "The chosen chip says that it is chosen")
        XCTAssertFalse(all.isSelected)
        let clear = app.buttons["library.filter.clear"].firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "An active filter can be cleared")

        // Equipment.
        let equipment = app.element("library.filter.equipment")
        guard require(equipment, in: app, "equipment filter") else { return }
        XCTAssertEqual(equipment.label, "Equipment")
        XCTAssertEqual(text(of: equipment), "All equipment")
        equipment.tap()
        let dumbbell = app.buttons["Dumbbell"].firstMatch
        guard require(dumbbell, in: app, "Dumbbell in the equipment menu") else { return }
        dumbbell.tap()
        XCTAssertTrue(libraryRow(Seeded.seatedCableRow, in: app).waitForNonExistence(timeout: 5), "A cable exercise is not a dumbbell exercise")
        XCTAssertTrue(libraryRow(Seeded.oneArmDBRow, in: app).exists)
        XCTAssertTrue(libraryRow(Seeded.chestSupportedDBRow, in: app).exists)
        XCTAssertEqual(text(of: app.element("library.filter.equipment")), "Dumbbell", "The filter names its value")
        let oneArm = libraryRow(Seeded.oneArmDBRow, in: app)
        XCTAssertTrue(oneArm.label.contains("per hand"), "The caption says how the weight is counted: \(oneArm.label)")
        attachScreenshot(named: "library-en-light-filtered")

        // Search inside the filtered list: letter case does not matter.
        guard search("CHEST", in: app) else { return }
        XCTAssertTrue(oneArm.waitForNonExistence(timeout: 5), "\"chest\" is not in One-Arm DB Row")
        XCTAssertTrue(libraryRow(Seeded.chestSupportedDBRow, in: app).exists)
        XCTAssertFalse(chestPress.exists, "The filters still hold while searching")

        // Nothing left.
        guard search("zzqq", in: app) else { return }
        guard require(app.element("library.empty"), in: app, "empty result") else { return }
        XCTAssertTrue(app.staticTexts["No exercises found"].firstMatch.exists)
        attachReducedScreenshot(named: "library-en-light-empty")

        // Without the search text and the filters everything is back.
        guard search("", deleting: 9, in: app) else { return }
        guard require(oneArm, in: app, "row of One-Arm DB Row after the search") else { return }
        guard require(clear, in: app, "Clear filters") else { return }
        clear.tap()
        guard require(chestPress, in: app, "row of Chest Press Machine after clearing") else { return }
        XCTAssertTrue(app.buttons["library.filter.muscle.all"].firstMatch.isSelected)
        XCTAssertEqual(text(of: app.element("library.filter.equipment")), "All equipment")
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))

        // Search over everything: by name, and by equipment.
        guard search("incline chest", in: app) else { return }
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'library.row.'"))
        guard require(rows.firstMatch, in: app, "search result") else { return }
        XCTAssertTrue(rows.firstMatch.label.hasPrefix("Incline Chest Press Machine"), "label: \(rows.firstMatch.label)")
        XCTAssertFalse(chestPress.exists)
    }

    // MARK: Create

    /// The form checks the name, a new exercise is marked as custom, the picker offers it after a
    /// relaunch, and an exercise created inside the picker is the choice.
    @MainActor
    func testCreateCustomExerciseAndFindItInThePicker() throws {
        guard let app = openLibrary(UITestLaunch(language: .english)) else { return }
        XCTAssertEqual(app.probe()["exercises"], "36")

        // The chosen muscle group is the one a new exercise starts with.
        let back = app.buttons["library.filter.muscle.back"].firstMatch
        guard require(back, in: app, "chip of the back muscles") else { return }
        back.tap()
        let add = app.buttons["library.add"].firstMatch
        guard require(add, in: app, "New exercise button") else { return }
        XCTAssertEqual(add.label, "New exercise")
        add.tap()
        guard require(app.element("exerciseEditor"), in: app, "new exercise form") else { return }
        XCTAssertTrue(app.navigationBars["New exercise"].firstMatch.exists)
        XCTAssertFalse(app.element("exerciseEditor.problem.name").exists, "An untouched form has no warning")
        attachScreenshot(named: "library-en-light-new")

        // A blank name is not added.
        let confirm = app.buttons["exerciseEditor.add"].firstMatch
        XCTAssertEqual(confirm.label, "Add")
        confirm.tap()
        guard require(app.element("exerciseEditor.problem.name"), in: app, "message for a blank name") else { return }
        XCTAssertTrue(app.element("exerciseEditor").exists, "The form stays open")

        // A name that is taken (same name, same equipment) is not added either.
        let name = app.textFields["exerciseEditor.name"].firstMatch
        guard require(name, in: app, "name field") else { return }
        name.tap()
        name.typeText("Leg Press")
        guard require(app.element("exerciseEditor.problem.duplicate"), in: app, "message for a taken name") else { return }
        XCTAssertFalse(app.element("exerciseEditor.problem.name").exists)
        attachReducedScreenshot(named: "library-en-light-new-duplicate")
        confirm.tap()
        XCTAssertTrue(app.element("exerciseEditor").exists, "A taken name is not added")
        XCTAssertEqual(app.probe()["exercises"] ?? "36", "36")

        // Another name is fine.
        name.typeText(" Deluxe")
        XCTAssertTrue(app.element("exerciseEditor.problem.duplicate").waitForNonExistence(timeout: 5))
        XCTAssertEqual(text(of: name), "Leg Press Deluxe")
        confirm.tap()
        XCTAssertTrue(app.element("exerciseEditor").waitForNonExistence(timeout: 8), "The form closes after Add")

        // It is in the list, under the back muscles, marked as custom.
        let created = libraryRow(named: "Leg Press Deluxe", in: app)
        guard require(created, in: app, "row of the new exercise") else { return }
        XCTAssertTrue(created.label.contains("Custom"), "label: \(created.label)")
        XCTAssertTrue(app.buttons["library.filter.muscle.back"].firstMatch.isSelected, "It was created in the chosen muscle group")
        XCTAssertTrue(app.waitForProbe("exercises", "37"))
        attachReducedScreenshot(named: "library-en-light-custom-row")

        // After a relaunch the picker offers it.
        guard let relaunched = openMore(UITestLaunch(language: .english, keepsData: true, showsGallery: true)) else { return }
        guard openPicker(in: relaunched) else { return }
        guard search("deluxe", in: relaunched) else { return }
        let found = pickerRows(in: relaunched).firstMatch
        guard require(found, in: relaunched, "the new exercise in the picker") else { return }
        XCTAssertTrue(found.label.hasPrefix("Leg Press Deluxe"), "label: \(found.label)")
        XCTAssertTrue(found.label.contains("Custom"), "label: \(found.label)")
        found.tap()
        XCTAssertTrue(relaunched.element("exercisePicker").waitForNonExistence(timeout: 5))
        XCTAssertEqual(relaunched.element("seams.picker.result").label, "Picked: Leg Press Deluxe")

        // An exercise created inside the picker is the choice. A search that found nothing is its name.
        let open = relaunched.element("seams.picker.open")
        guard reveal(open, in: relaunched, "button that opens the picker") else { return }
        open.tap()
        guard require(relaunched.element("exercisePicker"), in: relaunched, "exercise picker") else { return }
        guard search("Sled Push", in: relaunched) else { return }
        guard require(relaunched.element("exercisePicker.empty"), in: relaunched, "empty search result") else { return }
        let createRow = relaunched.buttons["exercisePicker.createRow"].firstMatch
        guard require(createRow, in: relaunched, "Create new exercise row") else { return }
        XCTAssertEqual(createRow.label, "Create new exercise")
        attachReducedScreenshot(named: "library-en-light-picker-create")
        if !createRow.isHittable {
            // Behind the keyboard: the list scrolls it into view.
            relaunched.scrollUp(to: createRow, maxSwipes: 3)
        }
        createRow.tap()
        guard require(relaunched.element("exerciseEditor"), in: relaunched, "new exercise form in the picker") else { return }
        let pickerName = relaunched.textFields["exerciseEditor.name"].firstMatch
        guard require(pickerName, in: relaunched, "name field in the picker") else { return }
        XCTAssertEqual(text(of: pickerName), "Sled Push", "The search text is the name to start with")
        relaunched.buttons["exerciseEditor.add"].firstMatch.tap()
        XCTAssertTrue(relaunched.element("exercisePicker").waitForNonExistence(timeout: 8), "The picker closes with the new exercise")
        XCTAssertEqual(relaunched.element("seams.picker.result").label, "Picked: Sled Push")
        XCTAssertTrue(relaunched.waitForProbe("exercises", "38"))
    }

    // MARK: Edit

    /// Weight step and rest are stored as they are changed; a field that is wrong says so and keeps
    /// its stored value.
    @MainActor
    func testEditStepAndRestWithValidation() throws {
        guard let app = openLibrary(UITestLaunch(language: .english)) else { return }
        guard search("leg press", in: app) else { return }
        let row = libraryRow(Seeded.legPress, in: app)
        guard require(row, in: app, "row of Leg Press") else { return }
        row.tap()
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen") else { return }
        XCTAssertTrue(app.navigationBars["Leg Press"].firstMatch.waitForExistence(timeout: 5))
        let name = app.textFields["exerciseEditor.name"].firstMatch
        XCTAssertEqual(text(of: name), "Leg Press")
        attachScreenshot(named: "library-en-light-exercise")

        // Rep range: 12 to 15. A minimum above the maximum is said, not swapped.
        guard reveal(app.element("exerciseEditor.repMax.value"), in: app, "rep range", maxSwipes: 12) else { return }
        expectLabel(of: "exerciseEditor.repMin.value", contains: "12", in: app, "Minimum reps")
        expectLabel(of: "exerciseEditor.repMax.value", contains: "15", in: app, "Maximum reps")
        step("exerciseEditor.repMin", up: true, times: 4, in: app)
        expectLabel(of: "exerciseEditor.repMin.value", contains: "16", in: app, "Minimum reps after four steps up")
        guard require(app.element("exerciseEditor.problem.reps"), in: app, "message for a minimum above the maximum") else { return }
        attachReducedScreenshot(named: "library-en-light-exercise-reps-problem")
        step("exerciseEditor.repMin", up: false, times: 4, in: app)
        expectLabel(of: "exerciseEditor.repMin.value", contains: "12", in: app, "Minimum reps after four steps down")
        XCTAssertTrue(app.element("exerciseEditor.problem.reps").waitForNonExistence(timeout: 5))

        // Weight step: 5 kg. An empty field is said; 7.5 is stored.
        let stepField = app.textFields["exerciseEditor.step"].firstMatch
        guard reveal(stepField, in: app, "weight step", maxSwipes: 12) else { return }
        XCTAssertEqual(text(of: stepField), "5")
        retype(stepField, deleting: 3, typing: "")
        guard require(app.element("exerciseEditor.problem.step"), in: app, "message for a missing weight step") else { return }
        stepField.typeText("7.5")
        XCTAssertTrue(app.element("exerciseEditor.problem.step").waitForNonExistence(timeout: 5))
        XCTAssertEqual(text(of: stepField), "7.5")
        closeKeyboard(in: app)

        // Rest: 3:00, in steps of 15 seconds.
        guard reveal(app.element("exerciseEditor.rest.value"), in: app, "rest", maxSwipes: 12) else { return }
        expectLabel(of: "exerciseEditor.rest.value", contains: "3:00", in: app, "Rest")
        step("exerciseEditor.rest", up: true, in: app)
        expectLabel(of: "exerciseEditor.rest.value", contains: "3:15", in: app, "Rest after one step up")
        attachReducedScreenshot(named: "library-en-light-exercise-step-rest")

        // Floor exercise explains itself.
        let floor = app.switches["exerciseEditor.floor"].firstMatch
        guard reveal(floor, in: app, "floor exercise switch", maxSwipes: 12) else { return }
        XCTAssertEqual(text(of: floor), "0")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'not feeling well'")).firstMatch.exists,
            "The switch says what it is for"
        )

        // Where the plan uses it, and the way to its progress.
        let use = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'libraryExercise.planUse.'")).firstMatch
        guard reveal(use, in: app, "workout day that uses the exercise", maxSwipes: 14) else { return }
        XCTAssertTrue(use.label.contains("Lower B"), "label: \(use.label)")
        XCTAssertTrue(use.label.contains("3 sets"), "label: \(use.label)")
        attachReducedScreenshot(named: "library-en-light-exercise-plan")
        let progress = app.buttons["libraryExercise.progress"].firstMatch
        guard reveal(progress, in: app, "progress row", maxSwipes: 4) else { return }
        progress.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise progress") else { return }
        goBack(in: app)
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen after the progress") else { return }

        // Stored: the screen shows the same values when it is opened again, also after a relaunch.
        goBack(in: app)
        guard require(row, in: app, "row of Leg Press again") else { return }
        row.tap()
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen again") else { return }
        guard reveal(app.textFields["exerciseEditor.step"].firstMatch, in: app, "weight step again", maxSwipes: 12) else { return }
        XCTAssertEqual(text(of: app.textFields["exerciseEditor.step"].firstMatch), "7.5")

        guard let relaunched = openLibrary(UITestLaunch(language: .english, keepsData: true)) else { return }
        guard search("leg press", in: relaunched) else { return }
        let again = libraryRow(Seeded.legPress, in: relaunched)
        guard require(again, in: relaunched, "row of Leg Press after a relaunch") else { return }
        again.tap()
        guard require(relaunched.element("screen.library.exercise"), in: relaunched, "exercise screen after a relaunch") else { return }
        guard reveal(relaunched.element("exerciseEditor.repMax.value"), in: relaunched, "rep range after a relaunch", maxSwipes: 12) else { return }
        expectLabel(of: "exerciseEditor.repMin.value", contains: "12", in: relaunched, "Minimum reps after a relaunch")
        let storedStep = relaunched.textFields["exerciseEditor.step"].firstMatch
        guard reveal(storedStep, in: relaunched, "weight step after a relaunch", maxSwipes: 12) else { return }
        XCTAssertEqual(text(of: storedStep), "7.5")
        guard reveal(relaunched.element("exerciseEditor.rest.value"), in: relaunched, "rest after a relaunch", maxSwipes: 12) else { return }
        expectLabel(of: "exerciseEditor.rest.value", contains: "3:15", in: relaunched, "Rest after a relaunch")
    }

    // MARK: Archive, restore, delete

    /// An archived exercise leaves the library list and the picker, stays reachable with "Archived",
    /// and comes back with Undo or Restore. An exercise without history can be deleted, with Undo.
    @MainActor
    func testArchiveLeavesThePickerAndDeleteCanBeUndone() throws {
        guard let app = openLibrary(UITestLaunch(language: .english)) else { return }
        guard search("hack", in: app) else { return }
        let row = libraryRow(Seeded.hackSquat, in: app)
        guard require(row, in: app, "row of Hack Squat") else { return }
        row.tap()
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen") else { return }

        // Archive, and take it back with Undo.
        let archive = app.buttons["libraryExercise.archive"].firstMatch
        guard reveal(app.element("libraryExercise.notInPlan"), in: app, "note that no workout day uses Hack Squat", maxSwipes: 16) else { return }
        guard reveal(archive, in: app, "Archive button", maxSwipes: 6) else { return }
        XCTAssertEqual(archive.label, "Archive")
        XCTAssertTrue(app.buttons["libraryExercise.delete"].firstMatch.exists, "An exercise without history can be deleted")
        attachReducedScreenshot(named: "library-en-light-exercise-actions")
        archive.tap()
        let restore = app.buttons["libraryExercise.restore"].firstMatch
        guard require(restore, in: app, "Restore button") else { return }
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo of the archive") else { return }
        attachReducedScreenshot(named: "library-en-light-exercise-archived")
        undo.tap()
        guard require(archive, in: app, "Archive button after Undo") else { return }
        XCTAssertFalse(restore.exists)

        // Archive for good.
        archive.tap()
        guard require(restore, in: app, "Restore button after the second archive") else { return }

        // The picker does not offer it.
        guard let relaunched = openMore(UITestLaunch(language: .english, keepsData: true, showsGallery: true)) else { return }
        guard openPicker(in: relaunched) else { return }
        guard search("hack", in: relaunched) else { return }
        guard require(relaunched.element("exercisePicker.empty"), in: relaunched, "no Hack Squat in the picker") else { return }
        XCTAssertFalse(pickerRows(in: relaunched).firstMatch.exists)

        // The library hides it until "Archived" is on.
        guard let library = openLibrary(UITestLaunch(language: .english, keepsData: true)) else { return }
        guard search("hack", in: library) else { return }
        guard require(library.element("library.empty"), in: library, "no Hack Squat in the library") else { return }
        let archivedChip = library.buttons["library.filter.archived"].firstMatch
        guard require(archivedChip, in: library, "Archived chip") else { return }
        XCTAssertEqual(archivedChip.label, "Show archived exercises")
        XCTAssertFalse(archivedChip.isSelected)
        archivedChip.tap()
        let archivedRow = libraryRow(Seeded.hackSquat, in: library)
        guard require(archivedRow, in: library, "archived Hack Squat") else { return }
        XCTAssertTrue(archivedRow.label.contains("Archived"), "label: \(archivedRow.label)")
        XCTAssertTrue(archivedChip.isSelected)
        attachReducedScreenshot(named: "library-en-light-archived-row")

        // Restore.
        archivedRow.tap()
        guard require(library.element("screen.library.exercise"), in: library, "archived exercise screen") else { return }
        XCTAssertTrue(library.element("libraryExercise.archivedNote").waitForExistence(timeout: 5), "The screen says that it is archived")
        let restoreAgain = library.buttons["libraryExercise.restore"].firstMatch
        guard reveal(restoreAgain, in: library, "Restore button", maxSwipes: 16) else { return }
        XCTAssertEqual(restoreAgain.label, "Restore from archive")
        restoreAgain.tap()
        guard require(library.buttons["libraryExercise.archive"].firstMatch, in: library, "Archive button after Restore") else { return }

        // Delete, and take it back with Undo. Undo is offered for a few seconds only, so it is
        // tapped before anything slow; what the delete removes is checked on a second delete.
        let delete = library.buttons["libraryExercise.delete"].firstMatch
        guard reveal(delete, in: library, "Delete button", maxSwipes: 4) else { return }
        XCTAssertEqual(delete.label, "Delete exercise")
        delete.tap()
        let undoDelete = library.buttons["undoToast.undo"].firstMatch
        guard require(undoDelete, in: library, "Undo of the delete") else { return }
        undoDelete.tap()
        XCTAssertTrue(library.waitForProbe("exercises", "36"), "Undo brings the exercise back")
        let restored = libraryRow(Seeded.hackSquat, in: library)
        guard require(restored, in: library, "Hack Squat after Undo") else { return }

        restored.tap()
        guard reveal(delete, in: library, "Delete button again", maxSwipes: 16) else { return }
        delete.tap()
        attachReducedScreenshot(named: "library-en-light-deleted")
        XCTAssertTrue(library.element("screen.library.exercise").waitForNonExistence(timeout: 8), "The screen closes after a delete")
        XCTAssertTrue(library.waitForProbe("exercises", "35"), "The exercise is gone")
    }

    /// An exercise with history can be archived but not deleted, and the picker lists the exercises
    /// trained most recently first.
    @MainActor
    func testExerciseWithHistoryCannotBeDeletedAndPickerShowsRecent() throws {
        let launch = UITestLaunch(language: .english, data: .history, showsGallery: true, now: Self.frozenNow)
        guard let app = openLibrary(launch) else { return }
        let row = libraryRow(Seeded.chestPressMachine, in: app)
        guard require(row, in: app, "row of Chest Press Machine") else { return }
        row.tap()
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen") else { return }
        let archive = app.buttons["libraryExercise.archive"].firstMatch
        guard reveal(archive, in: app, "Archive button", maxSwipes: 16) else { return }
        XCTAssertFalse(app.buttons["libraryExercise.delete"].firstMatch.exists, "An exercise with history cannot be deleted")
        attachReducedScreenshot(named: "library-en-light-exercise-with-history")

        goBack(in: app)
        guard require(app.element("screen.more.library"), in: app, "library") else { return }
        goBack(in: app)
        guard openPicker(in: app) else { return }
        XCTAssertTrue(
            app.staticTexts["Recent"].firstMatch.exists || app.staticTexts["RECENT"].firstMatch.exists,
            "The exercises trained most recently come first"
        )
        XCTAssertTrue(app.buttons["exercisePicker.filter.all"].firstMatch.isSelected)
        attachScreenshot(named: "library-en-light-picker")

        // One muscle group: no "Recent" section, only that group.
        let back = app.buttons["exercisePicker.filter.back"].firstMatch
        guard require(back, in: app, "chip of the back muscles in the picker") else { return }
        back.tap()
        let cableRow = app.buttons["exercisePicker.row.\(Seeded.seatedCableRow)"].firstMatch
        guard require(cableRow, in: app, "Seated Cable Row in the picker") else { return }
        XCTAssertTrue(back.isSelected)
        XCTAssertFalse(app.buttons["exercisePicker.row.\(Seeded.chestPressMachine)"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["Recent"].firstMatch.exists || app.staticTexts["RECENT"].firstMatch.exists)
        attachReducedScreenshot(named: "library-en-light-picker-back")
        cableRow.tap()
        XCTAssertTrue(app.element("exercisePicker").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.element("seams.picker.result").label, "Picked: Seated Cable Row")
    }

    // MARK: Screenshots

    /// Walks through the library for screenshots: the list, a filtered list, an exercise from top to
    /// bottom, the new-exercise form and the picker.
    @MainActor
    private func tour(_ launch: UITestLaunch) -> XCUIApplication? {
        var launch = launch
        launch.showsGallery = true
        launch.data = .history
        launch.now = Self.frozenNow
        let tag = launch.tag
        guard let app = openLibrary(launch) else { return nil }
        attachReducedScreenshot(named: "library-\(tag)-01-list")

        let chest = app.buttons["library.filter.muscle.chest"].firstMatch
        guard require(chest, in: app, "Chest chip") else { return nil }
        XCTAssertGreaterThanOrEqual(chest.frame.height, 44)
        chest.tap()
        XCTAssertTrue(chest.isSelected)
        attachReducedScreenshot(named: "library-\(tag)-02-chest")

        let row = libraryRow(Seeded.chestPressMachine, in: app)
        guard reveal(row, in: app, "row of Chest Press Machine") else { return nil }
        XCTAssertGreaterThanOrEqual(row.frame.height, 44)
        row.tap()
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen") else { return nil }
        attachReducedScreenshot(named: "library-\(tag)-03-exercise")
        // The form is long at the largest text size: a screenshot at each of these, where they are reached.
        for (index, identifier) in ["exerciseEditor.repMax.value", "exerciseEditor.rest.value", "exerciseEditor.video"].enumerated()
        where app.scrollUp(to: app.element(identifier), maxSwipes: 20) {
            attachReducedScreenshot(named: "library-\(tag)-0\(index + 4)-exercise")
        }
        let archive = app.buttons["libraryExercise.archive"].firstMatch
        guard reveal(archive, in: app, "Archive button", maxSwipes: 30) else { return nil }
        XCTAssertGreaterThanOrEqual(archive.frame.height, 44)
        attachReducedScreenshot(named: "library-\(tag)-07-exercise-end")
        goBack(in: app)
        guard require(app.element("screen.more.library"), in: app, "library after the exercise") else { return nil }

        let add = app.buttons["library.add"].firstMatch
        guard require(add, in: app, "New exercise button") else { return nil }
        add.tap()
        guard require(app.element("exerciseEditor"), in: app, "new exercise form") else { return nil }
        attachReducedScreenshot(named: "library-\(tag)-08-new")
        app.buttons["exerciseEditor.add"].firstMatch.tap()
        guard require(app.element("exerciseEditor.problem.name"), in: app, "message for a blank name") else { return nil }
        attachReducedScreenshot(named: "library-\(tag)-09-new-problem")
        app.buttons["exerciseEditor.cancel"].firstMatch.tap()
        XCTAssertTrue(app.element("exerciseEditor").waitForNonExistence(timeout: 8))

        goBack(in: app)
        guard openPicker(in: app) else { return nil }
        attachReducedScreenshot(named: "library-\(tag)-10-picker")
        return app
    }

    @MainActor
    func testScreensInHebrewDark() throws {
        guard let app = tour(UITestLaunch(language: .hebrew, appearance: .dark)) else { return }
        XCTAssertEqual(app.buttons["exercisePicker.cancel"].firstMatch.label, "ביטול")
        XCTAssertEqual(app.searchFields.firstMatch.placeholderValue, "חיפוש תרגילים")

        // A Hebrew search finds exercises by the Hebrew name of their muscle group.
        guard search("חזה", in: app) else { return }
        let chestPress = app.buttons["exercisePicker.row.\(Seeded.chestPressMachine)"].firstMatch
        guard require(chestPress, in: app, "Chest Press Machine found in Hebrew") else { return }
        XCTAssertFalse(app.buttons["exercisePicker.row.\(Seeded.legPress)"].firstMatch.exists)
        XCTAssertTrue(chestPress.label.hasPrefix("Chest Press Machine"), "An exercise name is shown as stored: \(chestPress.label)")
        attachScreenshot(named: "library-he-dark-picker-search")
    }

    @MainActor
    func testScreensInHebrewLight() throws {
        guard let app = openLibrary(UITestLaunch(language: .hebrew)) else { return }
        XCTAssertTrue(app.navigationBars["מאגר תרגילים"].firstMatch.exists)
        XCTAssertEqual(app.buttons["library.add"].firstMatch.label, "תרגיל חדש")
        attachScreenshot(named: "library-he-light")
        let row = libraryRow(Seeded.oneArmDBRow, in: app)
        guard reveal(row, in: app, "row of One-Arm DB Row") else { return }
        XCTAssertTrue(row.label.hasPrefix("One-Arm DB Row"), "label: \(row.label)")
        row.tap()
        guard require(app.element("screen.library.exercise"), in: app, "exercise screen") else { return }
        attachScreenshot(named: "library-he-light-exercise")
        guard reveal(app.element("exerciseEditor.rest.value"), in: app, "rest", maxSwipes: 14) else { return }
        expectLabel(of: "exerciseEditor.rest.value", contains: "2:00", in: app, "Rest in Hebrew")
        attachReducedScreenshot(named: "library-he-light-exercise-rest")
    }

    @MainActor
    func testScreensInEnglishDark() throws {
        _ = tour(UITestLaunch(language: .english, appearance: .dark))
    }

    @MainActor
    func testScreensAtTheLargestTextSizeInEnglish() throws {
        _ = tour(UITestLaunch(language: .english, textSize: .accessibilityXXXL))
    }

    @MainActor
    func testScreensAtTheLargestTextSizeInHebrew() throws {
        _ = tour(UITestLaunch(language: .hebrew, textSize: .accessibilityXXXL))
    }
}
