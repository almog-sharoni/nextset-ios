import XCTest

/// The workout logging screen, driven the way a lifter uses it: one tap per set, the set editor, the
/// sheets, the finish summary, and a force-quit in the middle of a workout.
///
/// Every test starts from a fresh temporary store (`-uiTesting`) with the example plan and an open
/// "Upper A" workout (`-uiTestingOpenWorkout`). With `-uiTestingSeedHistory` the sets of that workout
/// are prefilled from the synthetic history, so one tap logs a set; without it weight and reps are
/// blank and the first tap opens the set editor. The clock is frozen (`-uiTestingNow`), so dates and
/// the workout clock are the same on every run and a rest timer never runs out by itself.
///
/// A set row is one accessibility element (VoiceOver reads it as one line), so the tests tap inside it
/// by position: the done button sits at the trailing edge, the values in the middle open the editor.
final class WorkoutUITests: XCTestCase {
    /// The frozen clock of every launch.
    private static let now = "2026-03-15T09:30:00Z"
    /// The planned sets of "Upper A", the first day of the example plan, exercise by exercise.
    private static let plannedSets = [3, 3, 3, 2, 2, 2, 2]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: One tap per set, then finish

    @MainActor
    func testLogsAFullWorkoutWithOneTapPerSetAndFinishes() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        let workoutsBefore = Int(app.probe()["workouts"] ?? "") ?? -1
        XCTAssertEqual(app.probe()["openWorkouts"], "1", "probe: \(app.probe())")
        attachReducedScreenshot(named: "workout-en-light-start")

        var logged = 0
        for (exerciseIndex, sets) in Self.plannedSets.enumerated() {
            for setIndex in 0..<sets {
                let row = setRow(exerciseIndex, setIndex, in: app)
                guard bringIntoView(row, in: app) else {
                    require(row, in: app, "set \(exerciseIndex).\(setIndex)", timeout: 1)
                    return
                }
                XCTAssertEqual(row.value as? String, "not done", "set \(exerciseIndex).\(setIndex) starts open")
                tapDone(row)
                XCTAssertTrue(
                    waitForValue("done", of: row),
                    "One tap marks set \(exerciseIndex).\(setIndex) done; value: \(String(describing: row.value))"
                )
                logged += 1
                if logged == 1 {
                    // The first set: the rest timer starts from the store's decision and, because the
                    // set has no RIR yet, the quick question is offered.
                    XCTAssertTrue(app.element("restTimer.bar").waitForExistence(timeout: 5), "A rest timer starts")
                    XCTAssertTrue(app.element("workout.rirPrompt").waitForExistence(timeout: 5), "The RIR question is offered")
                    attachReducedScreenshot(named: "workout-en-light-first-set-done")
                    app.buttons["workout.rirPrompt.2"].firstMatch.tap()
                    XCTAssertTrue(waitForDisappearance(of: app.element("workout.rirPrompt")), "An answer closes the question")
                    XCTAssertTrue(row.label.contains("2"), "The answer is on the row: \(row.label)")
                    XCTAssertEqual(app.element("workout.exercise.0.progress").label, "1 of 3 sets done")
                }
            }
        }
        XCTAssertEqual(logged, 17)

        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.buttons["finish.confirm"].firstMatch, in: app, "finish summary") else { return }
        XCTAssertEqual(app.element("finish.sets").value as? String, "17")
        let volume = app.element("finish.volume").value as? String ?? ""
        XCTAssertTrue(volume.hasSuffix(" kg"), "The volume is shown in kg: \(volume)")
        XCTAssertGreaterThan(Int(volume.dropLast(3)) ?? 0, 1000, "17 logged sets move more than a tonne: \(volume)")
        XCTAssertTrue(app.element("finish.duration").exists)
        XCTAssertTrue(app.element("finish.records").exists)
        XCTAssertFalse(app.element("finish.warning").exists, "Every set is done: nothing to warn about")
        attachReducedScreenshot(named: "workout-en-light-finish")

        app.buttons["finish.confirm"].firstMatch.tap()
        guard require(app.element("finish.success"), in: app, "success state of the finish") else { return }
        XCTAssertEqual(app.element("finish.sets").value as? String, "17")
        XCTAssertEqual(app.element("finish.volume").value as? String, volume)
        attachReducedScreenshot(named: "workout-en-light-finished")

        app.buttons["finish.close"].firstMatch.tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the workout was finished") else { return }
        XCTAssertTrue(waitForDisappearance(of: app.element("screen.workout")), "The workout screen closes")
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        XCTAssertEqual(Int(app.probe()["workouts"] ?? ""), workoutsBefore, "The finished workout is kept: \(app.probe())")
        XCTAssertFalse(app.buttons["workout.miniBar"].firstMatch.exists, "No mini bar without an open workout")
    }

    @MainActor
    func testTappingADoneSetAgainMarksItNotDone() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set") else { return }
        tapDone(row)
        XCTAssertTrue(waitForValue("done", of: row))
        // Not now: the question goes away without an answer and the set stays done.
        guard require(app.buttons["workout.rirPrompt.dismiss"].firstMatch, in: app, "RIR question") else { return }
        app.buttons["workout.rirPrompt.dismiss"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.rirPrompt")))
        XCTAssertEqual(row.value as? String, "done")
        // A second tap right away is ignored (a double tap must not log and un-log); a later tap un-does.
        Thread.sleep(forTimeInterval: 1.2)
        tapDone(row)
        XCTAssertTrue(waitForValue("not done", of: row), "A second tap marks the set not done: \(String(describing: row.value))")
        XCTAssertEqual(app.element("workout.exercise.0.progress").label, "0 of 3 sets done")
    }

    // MARK: Set editor

    @MainActor
    func testEditsWeightRepsAndRIRInTheSetEditor() throws {
        guard let app = openWorkout(prefilled: false) else { return }
        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set") else { return }

        // Weight and reps are blank: the done button cannot log the set, it opens the editor.
        tapDone(row)
        guard require(app.element("setEditor.title"), in: app, "set editor") else { return }
        XCTAssertEqual(row.value as? String, "not done", "A set with blank values is not logged by a tap")
        XCTAssertTrue(app.element("setEditor.title").label.contains("Chest Press Machine"), app.element("setEditor.title").label)

        let weight = app.textFields["setEditor.weight"].firstMatch
        let reps = app.textFields["setEditor.reps"].firstMatch
        weight.tap()
        weight.typeText("40")
        XCTAssertTrue(waitForValue("40", of: weight), "typed weight: \(String(describing: weight.value))")
        // The step of the Chest Press Machine is 2.5 kg.
        app.buttons["setEditor.weight.plus"].firstMatch.tap()
        XCTAssertTrue(waitForValue("42.5", of: weight), "weight after +: \(String(describing: weight.value))")
        app.buttons["setEditor.weight.plus"].firstMatch.tap()
        XCTAssertTrue(waitForValue("45", of: weight), "weight after + +: \(String(describing: weight.value))")
        app.buttons["setEditor.weight.minus"].firstMatch.tap()
        XCTAssertTrue(waitForValue("42.5", of: weight), "weight after + + −: \(String(describing: weight.value))")

        reps.tap()
        reps.typeText("9")
        XCTAssertTrue(waitForValue("9", of: reps), "typed reps: \(String(describing: reps.value))")
        app.buttons["setEditor.reps.plus"].firstMatch.tap()
        XCTAssertTrue(waitForValue("10", of: reps), "reps after +: \(String(describing: reps.value))")
        hideKeyboard(in: app)

        let rir = app.buttons["setEditor.rir.1.5"].firstMatch
        reveal(rir, inSheetOf: app)
        rir.tap()
        XCTAssertTrue(waitForSelection(of: rir), "The chosen RIR chip is selected")
        XCTAssertFalse(app.buttons["setEditor.rir.none"].firstMatch.isSelected)
        attachReducedScreenshot(named: "workout-en-light-set-editor")

        app.buttons["setEditor.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")), "Done closes the editor")
        XCTAssertTrue(waitForValue("done", of: row), "Done of the editor marks the set done")
        XCTAssertTrue(row.label.contains("42.5"), row.label)
        XCTAssertTrue(row.label.contains("10"), row.label)
        XCTAssertFalse(app.element("workout.rirPrompt").exists, "No question when the RIR is already recorded")

        // The middle of the row opens the editor again; it shows what was saved, and a change made
        // there is saved without another Done.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard require(app.element("setEditor.title"), in: app, "set editor of a done set") else { return }
        XCTAssertEqual(weight.value as? String, "42.5")
        XCTAssertEqual(reps.value as? String, "10")
        XCTAssertTrue(app.buttons["setEditor.rir.1.5"].firstMatch.isSelected)
        app.buttons["setEditor.reps.minus"].firstMatch.tap()
        XCTAssertTrue(waitForValue("9", of: reps))
        let failure = app.buttons["setEditor.type.failure"].firstMatch
        reveal(failure, inSheetOf: app)
        failure.tap()
        XCTAssertTrue(waitForSelection(of: failure), "The chosen set type is selected")
        app.buttons["setEditor.close"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))
        XCTAssertEqual(row.value as? String, "done", "Closing the editor keeps the set done")
        XCTAssertTrue(row.label.contains("42.5"), row.label)
        XCTAssertTrue(row.label.contains("9"), row.label)
        attachReducedScreenshot(named: "workout-en-light-edited-set")
    }

    // MARK: Finish with sets that are not done

    @MainActor
    func testFinishWarnsAboutSetsThatAreNotDone() throws {
        guard let app = openWorkout(prefilled: false) else { return }
        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set") else { return }

        // Nothing is logged yet: there is nothing to save, only to discard or to keep logging.
        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.element("finish.nothingToSave"), in: app, "finish sheet without a done set") else { return }
        XCTAssertFalse(app.buttons["finish.confirm"].firstMatch.exists)
        XCTAssertTrue(app.buttons["finish.discard"].firstMatch.exists)
        app.buttons["finish.keepLogging"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("finish.nothingToSave")))

        // One set of 40 kg × 10.
        tapDone(row)
        guard require(app.element("setEditor.title"), in: app, "set editor") else { return }
        let weight = app.textFields["setEditor.weight"].firstMatch
        let reps = app.textFields["setEditor.reps"].firstMatch
        weight.tap()
        weight.typeText("40")
        reps.tap()
        reps.typeText("10")
        XCTAssertTrue(waitForValue("10", of: reps))
        hideKeyboard(in: app)
        app.buttons["setEditor.done"].firstMatch.tap()
        XCTAssertTrue(waitForValue("done", of: row))

        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.element("finish.warning"), in: app, "warning about sets that are not done") else { return }
        let warning = app.element("finish.warning").label
        XCTAssertTrue(warning.contains("16"), "The warning names the number of sets: \(warning)")
        XCTAssertTrue(warning.contains("will not be saved"), warning)
        XCTAssertEqual(app.element("finish.sets").value as? String, "1")
        XCTAssertEqual(app.element("finish.volume").value as? String, "400 kg")
        attachReducedScreenshot(named: "workout-en-light-finish-warning")

        // Keep logging: nothing is finished.
        app.buttons["finish.keepLogging"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("finish.warning")))
        XCTAssertEqual(app.probe()["openWorkouts"], "1", "probe: \(app.probe())")
        XCTAssertEqual(row.value as? String, "done")

        // Finish: the one done set is saved.
        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.buttons["finish.confirm"].firstMatch, in: app, "finish summary") else { return }
        app.buttons["finish.confirm"].firstMatch.tap()
        guard require(app.element("finish.success"), in: app, "success state of the finish") else { return }
        XCTAssertEqual(app.element("finish.sets").value as? String, "1")
        XCTAssertEqual(app.element("finish.volume").value as? String, "400 kg")
        app.buttons["finish.close"].firstMatch.tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the workout was finished") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["workouts"], "1", "probe: \(app.probe())")
    }

    // MARK: Sets

    @MainActor
    func testAddsAndDeletesASetWithUndo() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        guard require(setRow(0, 2, in: app), in: app, "third set of the first exercise") else { return }
        XCTAssertFalse(setRow(0, 3, in: app).exists, "The plan has three sets")
        XCTAssertEqual(app.element("workout.exercise.0.progress").label, "0 of 3 sets done")

        // Add: the new set copies the one before it.
        let addSet = app.buttons["workout.exercise.0.addSet"].firstMatch
        guard bringIntoView(addSet, in: app) else {
            require(addSet, in: app, "Add set", timeout: 1)
            return
        }
        addSet.tap()
        let added = setRow(0, 3, in: app)
        guard require(added, in: app, "added set") else { return }
        XCTAssertEqual(app.element("workout.exercise.0.progress").label, "0 of 4 sets done")
        XCTAssertEqual(
            added.label.replacingOccurrences(of: "Set 4", with: "Set 3"),
            setRow(0, 2, in: app).label,
            "The added set copies the set before it"
        )

        // Delete by swiping; the toast brings the set back.
        guard bringIntoView(added, in: app) else { return }
        added.swipeLeft()
        // A long swipe deletes at once; a short one shows the button.
        let delete = app.buttons["workout.set.delete"].firstMatch
        if !app.buttons["undoToast.undo"].firstMatch.waitForExistence(timeout: 1) {
            if delete.exists {
                delete.tap()
            } else if app.buttons["Delete"].firstMatch.exists {
                app.buttons["Delete"].firstMatch.tap()
            }
        }
        // The toast stays for 6 seconds and every query costs one or two on CI: Undo comes first. That
        // the set is really gone after a delete is checked with the context menu below.
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo after deleting a set") else { return }
        undo.tap()
        guard require(added, in: app, "set after Undo") else { return }
        XCTAssertEqual(app.element("workout.exercise.0.progress").label, "0 of 4 sets done")

        // Delete from the context menu, without Undo: the set stays deleted.
        // When the simulator stalls during the press, its end arrives as a tap and opens the set editor
        // (seen on CI): close it and press again. The toast has to be gone, its animation moves the bar.
        XCTAssertTrue(waitForDisappearance(of: undo))
        let contextDelete = app.buttons["workout.set.contextDelete"].firstMatch
        for _ in 0..<3 where !contextDelete.exists {
            added.press(forDuration: 2.0)
            if !contextDelete.waitForExistence(timeout: 5), app.buttons["setEditor.close"].firstMatch.exists {
                app.buttons["setEditor.close"].firstMatch.tap()
                XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))
            }
        }
        guard require(contextDelete, in: app, "Delete set in the context menu") else { return }
        contextDelete.tap()
        if undo.waitForExistence(timeout: 5) {
            attachReducedScreenshot(named: "workout-en-light-set-deleted")
        }
        XCTAssertTrue(waitForDisappearance(of: added), "The set is deleted from the context menu")
        XCTAssertEqual(app.element("workout.exercise.0.progress").label, "0 of 3 sets done")
    }

    // MARK: Exercises

    @MainActor
    func testSwapsAnExercise() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        let name = app.element("workout.exercise.0.name")
        guard require(name, in: app, "first exercise") else { return }
        XCTAssertEqual(name.label, "Chest Press Machine")

        app.buttons["workout.exercise.0.menu"].firstMatch.tap()
        guard require(app.buttons["workout.exercise.menu.swap"].firstMatch, in: app, "Swap in the exercise menu") else { return }
        app.buttons["workout.exercise.menu.swap"].firstMatch.tap()
        let candidates = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'swap.row.'"))
        let first = candidates.firstMatch
        guard require(first, in: app, "swap candidates") else { return }
        attachReducedScreenshot(named: "workout-en-light-swap")

        // The search narrows the list by name.
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("incline chest")
        let incline = candidates.matching(NSPredicate(format: "label CONTAINS[c] 'Incline Chest Press Machine'")).firstMatch
        guard require(incline, in: app, "Incline Chest Press Machine among the candidates") else { return }
        incline.tap()

        XCTAssertTrue(waitForDisappearance(of: app.buttons["swap.cancel"].firstMatch), "Picking a candidate closes the sheet")
        XCTAssertTrue(waitForLabel("Incline Chest Press Machine", of: name), "The exercise is replaced: \(name.label)")
        XCTAssertTrue(setRow(0, 0, in: app).exists, "The replacement has sets")
        XCTAssertEqual(app.element("workout.exercise.1.name").label, "Wide Grip Lat Pulldown", "The other exercises keep their place")
        attachReducedScreenshot(named: "workout-en-light-swapped")
    }

    @MainActor
    func testAddsAnExerciseThatIsNotInThePlanAndCardio() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        guard require(app.buttons["workout.menu"].firstMatch, in: app, "workout menu") else { return }
        let before = app.probe()

        guard chooseInWorkoutMenu("addExercise", in: app) else { return }
        guard require(app.element("exercisePicker"), in: app, "exercise picker") else { return }
        let search = app.searchFields.firstMatch
        if search.waitForExistence(timeout: 3) {
            search.tap()
            search.typeText("Goblet")
        }
        let goblet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'exercisePicker.row.' AND label CONTAINS[c] 'Goblet Squat'"))
            .firstMatch
        guard require(goblet, in: app, "Goblet Squat in the picker") else { return }
        goblet.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("exercisePicker")), "Picking an exercise closes the picker")

        // The exercise is added at the end of the workout, with sets of its own.
        let added = app.element("workout.exercise.7.name")
        guard bringIntoView(added, in: app, maxDrags: 30) else {
            require(added, in: app, "added exercise", timeout: 1)
            return
        }
        XCTAssertEqual(added.label, "Goblet Squat")
        XCTAssertTrue(setRow(7, 0, in: app).waitForExistence(timeout: 5), "The added exercise has a set")
        attachReducedScreenshot(named: "workout-en-light-added-exercise")
        // The plan is not changed by it.
        XCTAssertEqual(app.probe()["planDays"], before["planDays"])
        XCTAssertEqual(app.probe()["plans"], before["plans"])

        // Cardio: twenty minutes on the treadmill.
        app.buttons["workout.menu"].firstMatch.tap()
        guard require(app.buttons["workout.menu.addCardio"].firstMatch, in: app, "Add cardio in the menu") else { return }
        app.buttons["workout.menu.addCardio"].firstMatch.tap()
        let minutes = app.textFields["cardio.minutes"].firstMatch
        guard require(minutes, in: app, "cardio sheet") else { return }
        minutes.tap()
        minutes.typeText("20")
        app.buttons["cardio.save"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: minutes), "Save closes the cardio sheet")
        let cardio = app.element("workout.cardio.0")
        guard bringIntoView(cardio, in: app, maxDrags: 30) else {
            require(cardio, in: app, "cardio entry", timeout: 1)
            return
        }
        XCTAssertTrue(cardio.label.contains("20"), cardio.label)
        attachReducedScreenshot(named: "workout-en-light-cardio")
    }

    /// The menu of an exercise card: machine or seat setting, notes, move down and up, history and
    /// remove with Undo; and "Not feeling well" in the menu of the workout.
    @MainActor
    func testExerciseMenuMachineNotesMoveHistoryAndRemove() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        let first = app.element("workout.exercise.0.name")
        guard require(first, in: app, "first exercise") else { return }
        XCTAssertEqual(first.label, "Chest Press Machine")
        let planDays = app.probe()["planDays"]

        // Machine or seat setting: saved while typing, shown on the card.
        guard chooseInExerciseMenu("machine", ofExercise: 0, in: app) else { return }
        let field = app.element("note.field")
        guard require(field, in: app, "field of the machine setting") else { return }
        field.tap()
        field.typeText("Seat 4")
        app.buttons["note.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: field), "Done closes the sheet")
        let machine = app.element("workout.exercise.0.machine")
        guard require(machine, in: app, "machine setting on the card") else { return }
        XCTAssertEqual(machine.value as? String, "Seat 4")

        // Notes of the exercise.
        guard chooseInExerciseMenu("notes", ofExercise: 0, in: app) else { return }
        guard require(field, in: app, "field of the exercise notes") else { return }
        field.tap()
        field.typeText("Elbows in")
        app.buttons["note.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: field), "Done closes the sheet")
        let notes = app.element("workout.exercise.0.notes")
        guard require(notes, in: app, "notes on the card") else { return }
        XCTAssertEqual(notes.value as? String, "Elbows in")
        attachReducedScreenshot(named: "workout-en-light-machine-and-notes")

        // Move down and back up: the card takes its settings with it.
        guard chooseInExerciseMenu("moveDown", ofExercise: 0, in: app) else { return }
        XCTAssertTrue(waitForLabel("Wide Grip Lat Pulldown", of: first), "first: \(first.label)")
        XCTAssertFalse(app.element("workout.exercise.0.machine").exists, "The setting moved with its exercise")
        guard chooseInExerciseMenu("moveUp", ofExercise: 1, in: app) else { return }
        XCTAssertTrue(waitForLabel("Chest Press Machine", of: first), "first: \(first.label)")

        // History of the exercise opens its detail screen; back returns to the workout.
        guard chooseInExerciseMenu("history", ofExercise: 0, in: app) else { return }
        guard require(app.element("screen.exerciseDetail"), in: app, "exercise detail") else { return }
        attachReducedScreenshot(named: "workout-en-light-exercise-history")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        guard require(app.buttons["workout.finish"].firstMatch, in: app, "workout screen after the history") else { return }

        // Remove with Undo.
        guard chooseInExerciseMenu("remove", ofExercise: 0, in: app) else { return }
        XCTAssertTrue(waitForLabel("Wide Grip Lat Pulldown", of: first), "first: \(first.label)")
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo after removing the exercise") else { return }
        attachReducedScreenshot(named: "workout-en-light-exercise-removed")
        undo.tap()
        XCTAssertTrue(waitForLabel("Chest Press Machine", of: first), "first: \(first.label)")
        XCTAssertEqual(app.probe()["planDays"], planDays, "The plan is not touched: \(app.probe())")

        // Not feeling well: a switch in the menu of the workout, with a notice at the top of the list.
        app.buttons["workout.menu"].firstMatch.tap()
        let toggle = app.element("workout.menu.notFeelingWell")
        guard require(toggle, in: app, "Not feeling well in the menu") else { return }
        toggle.tap()
        guard require(app.element("workout.notFeelingWell"), in: app, "notice that the user is not feeling well") else { return }
        attachReducedScreenshot(named: "workout-en-light-not-feeling-well")
    }

    /// The drag list: the first exercise goes below the second one, on the sheet and in the workout.
    @MainActor
    func testReordersExercisesByDragging() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        guard chooseInWorkoutMenu("reorder", in: app) else { return }
        let firstRow = app.element("reorder.row.0")
        let secondRow = app.element("reorder.row.1")
        guard require(firstRow, in: app, "first row of the drag list"), secondRow.exists else { return }
        XCTAssertTrue(firstRow.label.contains("Chest Press Machine"), firstRow.label)
        let height = secondRow.frame.midY - firstRow.frame.midY
        let window = app.windows.firstMatch
        let handle = window.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: window.frame.width - 38, dy: firstRow.frame.midY))
        // A drag is lost now and then on a busy simulator (the row is not picked up): more tries.
        // The hold at the end gives the list time to open the gap before the row is dropped.
        var moved = false
        for _ in 0..<3 where !moved {
            handle.press(
                forDuration: 1.0,
                thenDragTo: handle.withOffset(CGVector(dx: 0, dy: height * 1.3)),
                withVelocity: .slow,
                thenHoldForDuration: 1.5
            )
            moved = wait(for: firstRow, timeout: 6, NSPredicate(format: "label CONTAINS %@", "Wide Grip Lat Pulldown"))
        }
        XCTAssertTrue(moved, "first after the drag: \(firstRow.label)")
        app.buttons["reorder.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["reorder.done"].firstMatch))
        XCTAssertTrue(waitForLabel("Wide Grip Lat Pulldown", of: app.element("workout.exercise.0.name")))
        XCTAssertTrue(waitForLabel("Chest Press Machine", of: app.element("workout.exercise.1.name")))
    }

    // MARK: Force-quit

    @MainActor
    func testEverySetSurvivesAForceQuit() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        // Log the first exercise, answer one RIR question, and change one weight in the editor.
        for setIndex in 0..<3 {
            let row = setRow(0, setIndex, in: app)
            guard bringIntoView(row, in: app) else { return }
            tapDone(row)
            XCTAssertTrue(waitForValue("done", of: row))
        }
        guard require(app.buttons["workout.rirPrompt.3"].firstMatch, in: app, "RIR question") else { return }
        app.buttons["workout.rirPrompt.3"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.rirPrompt")))

        let edited = setRow(1, 0, in: app)
        guard bringIntoView(edited, in: app) else { return }
        edited.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard require(app.element("setEditor.title"), in: app, "set editor") else { return }
        let weight = app.textFields["setEditor.weight"].firstMatch
        let before = Double(weight.value as? String ?? "") ?? -1
        app.buttons["setEditor.weight.plus"].firstMatch.tap()
        // The step of the Wide Grip Lat Pulldown is 5 kg.
        XCTAssertTrue(waitForValue(number(before + 5), of: weight), "weight after +: \(String(describing: weight.value))")
        app.buttons["setEditor.close"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))

        // What is on screen now, top to bottom.
        let expected = snapshotOfAllSets(in: app)
        XCTAssertEqual(expected.count, 17, "All sets of the workout were read: \(expected)")
        XCTAssertEqual(expected.filter { $0.hasSuffix("| done") }.count, 3)

        // Force-quit and open the app again on the same store.
        app.terminate()
        let relaunched = launchApp(UITestLaunch(keepsData: true, now: Self.now))
        guard require(
            relaunched.element("screen.workout"),
            in: relaunched,
            "workout screen after a force-quit",
            timeout: Self.launchTimeout
        ) else { return }
        XCTAssertEqual(relaunched.probe()["openWorkouts"], "1", "probe: \(relaunched.probe())")
        XCTAssertEqual(relaunched.element("workout.exercise.0.progress").label, "3 of 3 sets done")
        attachReducedScreenshot(named: "workout-en-light-after-force-quit")
        let restored = snapshotOfAllSets(in: relaunched)
        XCTAssertEqual(restored, expected, "Every set is back exactly as it was logged")
    }

    // MARK: Discard

    @MainActor
    func testDiscardsTheWorkoutAndBringsItBackWithUndo() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set") else { return }
        tapDone(row)
        XCTAssertTrue(waitForValue("done", of: row))

        app.buttons["workout.menu"].firstMatch.tap()
        guard require(app.buttons["workout.menu.discard"].firstMatch, in: app, "Discard in the menu") else { return }
        app.buttons["workout.menu.discard"].firstMatch.tap()
        guard require(app.buttons["workout.discard.confirm"].firstMatch, in: app, "confirmation of the discard") else { return }
        attachReducedScreenshot(named: "workout-en-light-discard-question")
        app.buttons["workout.discard.confirm"].firstMatch.tap()

        guard require(app.tabBars.firstMatch, in: app, "tabs after the discard") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(undo, in: app, "Undo after the discard") else { return }
        undo.tap()

        // The workout is open again with the set that was logged.
        guard require(app.element("screen.workout"), in: app, "workout screen after Undo") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "1"), "probe: \(app.probe())")
        guard require(row, in: app, "first set after Undo") else { return }
        XCTAssertEqual(row.value as? String, "done")
    }

    // MARK: Pounds

    @MainActor
    func testShowsAndStepsWeightsInPounds() throws {
        guard let app = openWorkout(prefilled: true) else { return }
        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set") else { return }
        XCTAssertTrue(row.label.contains("kilograms"), row.label)
        tapDone(row)
        XCTAssertTrue(waitForValue("done", of: row))

        // Minimise, switch the unit in the settings, and come back through the mini bar.
        app.buttons["workout.minimise"].firstMatch.tap()
        let miniBar = app.buttons["workout.miniBar"].firstMatch
        guard require(miniBar, in: app, "mini bar") else { return }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        app.element("more.settings").tap()
        guard require(app.buttons["settings.unit.lb"].firstMatch, in: app, "unit setting") else { return }
        app.buttons["settings.unit.lb"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("unit", "lb"), "probe: \(app.probe())")
        XCTAssertTrue((miniBar.value as? String ?? "").contains("1"), "The mini bar tells the sets done: \(String(describing: miniBar.value))")
        attachReducedScreenshot(named: "workout-en-light-mini-bar")
        miniBar.tap()
        guard require(app.element("screen.workout"), in: app, "workout screen from the mini bar") else { return }

        guard require(row, in: app, "first set in pounds") else { return }
        XCTAssertTrue(row.label.contains("pounds"), row.label)
        XCTAssertFalse(row.label.contains("kilograms"), row.label)
        XCTAssertEqual(row.value as? String, "done")
        attachReducedScreenshot(named: "workout-en-light-lb")

        // The editor types and steps in pounds: the Chest Press Machine moves by 5 lb (2.5 kg plates
        // are 5 lb plates), and the number on screen moves by exactly that.
        let second = setRow(0, 1, in: app)
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard require(app.element("setEditor.title"), in: app, "set editor") else { return }
        let weight = app.textFields["setEditor.weight"].firstMatch
        let before = Double(weight.value as? String ?? "") ?? -1
        XCTAssertGreaterThan(before, 0, "The stored weight is shown in lb: \(String(describing: weight.value))")
        app.buttons["setEditor.weight.plus"].firstMatch.tap()
        XCTAssertTrue(waitForValue(number(before + 5), of: weight), "weight after +: \(String(describing: weight.value))")
        attachReducedScreenshot(named: "workout-en-light-lb-set-editor")
        app.buttons["setEditor.weight.minus"].firstMatch.tap()
        XCTAssertTrue(waitForValue(number(before), of: weight), "weight after + −: \(String(describing: weight.value))")
        app.buttons["setEditor.close"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))

        // The finish summary counts in pounds as well.
        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.element("finish.volume"), in: app, "finish summary") else { return }
        XCTAssertTrue((app.element("finish.volume").value as? String ?? "").hasSuffix(" lb"))
        attachReducedScreenshot(named: "workout-en-light-lb-finish")
    }

    // MARK: A finished workout

    /// A finished workout opens on the same screen in edit mode: Done instead of minimise and Finish,
    /// no rest timer and no question after a tap; a change is saved at once; Done asks before it drops
    /// a set that is not marked done, and closes without a finish summary.
    @MainActor
    func testEditsAFinishedWorkout() throws {
        var launch = UITestLaunch(data: .history, now: Self.now)
        launch.showsGallery = true
        let app = launchApp(launch)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        guard openFinishedWorkout(in: app) else { return }
        let workoutsBefore = app.probe()["workouts"]

        let done = app.buttons["workout.done"].firstMatch
        guard require(done, in: app, "Done of the edit mode") else { return }
        XCTAssertFalse(app.buttons["workout.finish"].firstMatch.exists, "A finished workout has no Finish")
        XCTAssertFalse(app.buttons["workout.minimise"].firstMatch.exists, "A finished workout cannot be minimised")
        XCTAssertFalse(app.element("workout.nextSet").exists, "No next-set bar in edit mode")
        attachReducedScreenshot(named: "workout-en-light-edit-mode")

        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set of the finished workout") else { return }
        XCTAssertEqual(row.value as? String, "done")
        let progress = app.element("workout.exercise.0.progress").label
        let setCount = Int(progress.prefix { $0.isNumber }) ?? 0
        XCTAssertGreaterThan(setCount, 0, "progress: \(progress)")

        // The editor changes the reps of a set that was logged weeks ago; the change is saved at once.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard require(app.element("setEditor.title"), in: app, "set editor of a finished set") else { return }
        let reps = app.textFields["setEditor.reps"].firstMatch
        let repsBefore = Int(reps.value as? String ?? "") ?? -1
        XCTAssertGreaterThan(repsBefore, 0, "reps: \(String(describing: reps.value))")
        app.buttons["setEditor.reps.plus"].firstMatch.tap()
        XCTAssertTrue(waitForValue("\(repsBefore + 1)", of: reps))
        app.buttons["setEditor.close"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))
        XCTAssertTrue(row.label.contains("\(repsBefore + 1) rep"), row.label)
        XCTAssertEqual(row.value as? String, "done", "An edit keeps the set done")

        // A tap on the done button marks the set not done: no rest timer and no RIR question here.
        tapDone(row)
        XCTAssertTrue(waitForValue("not done", of: row))
        XCTAssertFalse(app.element("workout.rirPrompt").exists)
        XCTAssertFalse(app.element("restTimer.bar").exists, "No rest timer while a finished workout is edited")

        // Done asks before the set that is not done is dropped.
        done.tap()
        let confirm = app.buttons["workout.done.confirm"].firstMatch
        guard require(confirm, in: app, "question about the set that is not done") else { return }
        attachReducedScreenshot(named: "workout-en-light-edit-mode-done-question")
        confirm.tap()
        guard require(app.element("screen.seams"), in: app, "gallery after Done") else { return }
        XCTAssertFalse(app.element("finish.success").exists, "No finish summary after an edit")
        XCTAssertEqual(app.probe()["workouts"], workoutsBefore, "The workout is still there: \(app.probe())")
        XCTAssertEqual(app.probe()["openWorkouts"], "0", "Editing does not reopen the workout: \(app.probe())")

        // Opened again: the dropped set is gone, the rest is as it was left.
        guard setCount > 1 else { return }
        guard openFinishedWorkout(in: app) else { return }
        XCTAssertTrue(
            waitForLabel("\(setCount - 1) of \(setCount - 1) sets done", of: app.element("workout.exercise.0.progress")),
            "progress: \(app.element("workout.exercise.0.progress").label)"
        )
        app.buttons["workout.done"].firstMatch.tap()
        guard require(app.element("screen.seams"), in: app, "gallery after Done without a question") else { return }
    }

    // MARK: Hebrew, dark, large text

    @MainActor
    func testHebrewDarkWorkout() throws {
        var launch = UITestLaunch(language: .hebrew, appearance: .dark, data: .history, now: Self.now)
        launch.extraArguments = ["-uiTestingOpenWorkout"]
        let app = launchApp(launch)
        guard require(app.element("screen.workout"), in: app, "workout screen", timeout: Self.launchTimeout) else { return }
        let row = setRow(0, 0, in: app)
        guard require(row, in: app, "first set") else { return }
        attachReducedScreenshot(named: "workout-he-dark-start")

        // Right to left: the done button is at the left edge of the row.
        let open = row.value as? String
        tapDone(row, rightToLeft: true)
        XCTAssertTrue(app.element("restTimer.bar").waitForExistence(timeout: 5), "One tap logs the set and starts the rest")
        XCTAssertNotEqual(row.value as? String, open, "The row says that the set is done")
        XCTAssertTrue(app.element("workout.rirPrompt").waitForExistence(timeout: 5))
        attachReducedScreenshot(named: "workout-he-dark-first-set-done")
        app.buttons["workout.rirPrompt.dismiss"].firstMatch.tap()

        setRow(0, 1, in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard require(app.element("setEditor.title"), in: app, "set editor") else { return }
        attachReducedScreenshot(named: "workout-he-dark-set-editor")
        app.buttons["setEditor.close"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))

        app.buttons["workout.exercise.0.menu"].firstMatch.tap()
        guard require(app.buttons["workout.exercise.menu.swap"].firstMatch, in: app, "exercise menu") else { return }
        attachReducedScreenshot(named: "workout-he-dark-exercise-menu")
        app.buttons["workout.exercise.menu.swap"].firstMatch.tap()
        guard require(app.buttons["swap.cancel"].firstMatch, in: app, "swap sheet") else { return }
        attachReducedScreenshot(named: "workout-he-dark-swap")
        app.buttons["swap.cancel"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["swap.cancel"].firstMatch))

        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.element("finish.warning"), in: app, "finish summary with a warning") else { return }
        XCTAssertTrue(app.element("finish.warning").label.contains("16"), app.element("finish.warning").label)
        attachReducedScreenshot(named: "workout-he-dark-finish")
        app.buttons["finish.keepLogging"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("finish.warning")))

        app.buttons["workout.minimise"].firstMatch.tap()
        guard require(app.buttons["workout.miniBar"].firstMatch, in: app, "mini bar") else { return }
        attachReducedScreenshot(named: "workout-he-dark-mini-bar")
    }

    /// The sheets the dark Hebrew test does not open, in light mode.
    @MainActor
    func testCardioTypingProbe() throws {
        var launch = UITestLaunch(language: .hebrew, appearance: .light, data: .history, now: Self.now)
        launch.extraArguments = ["-uiTestingOpenWorkout"]
        let app = launchApp(launch)
        guard require(app.element("screen.workout"), in: app, "workout screen", timeout: Self.launchTimeout) else { return }
        var early = 0
        for round in 1...20 {
            guard chooseInWorkoutMenu("addCardio", in: app) else { return }
            guard require(app.buttons["cardio.save"].firstMatch, in: app, "cardio sheet") else { return }
            let speed = app.textFields["cardio.speed"].firstMatch
            speed.tap()
            speed.typeText("5.5")
            let first = String(describing: speed.value)
            if first != "Optional(5.5)" { early += 1 }
            let settled = waitForValue("5.5", of: speed)
            print("PROBE round \(round) first=\(first) settled=\(settled) last=\(String(describing: speed.value))")
            XCTAssertTrue(settled, "round \(round)")
            app.buttons["cardio.cancel"].firstMatch.tap()
            XCTAssertTrue(waitForDisappearance(of: app.buttons["cardio.save"].firstMatch))
        }
        print("PROBE early=\(early) of 20")
    }

    @MainActor
    func testHebrewSheets() throws {
        var launch = UITestLaunch(language: .hebrew, appearance: .light, data: .history, now: Self.now)
        launch.extraArguments = ["-uiTestingOpenWorkout"]
        let app = launchApp(launch)
        guard require(app.element("screen.workout"), in: app, "workout screen", timeout: Self.launchTimeout) else { return }

        guard chooseInWorkoutMenu("reorder", in: app, screenshot: "workout-he-light-menu") else { return }
        guard require(app.element("reorder.row.0"), in: app, "first row of the drag list") else { return }
        attachReducedScreenshot(named: "workout-he-light-reorder")
        app.buttons["reorder.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["reorder.done"].firstMatch))

        guard chooseInWorkoutMenu("notes", in: app) else { return }
        guard require(app.element("note.field"), in: app, "field of the workout notes") else { return }
        attachReducedScreenshot(named: "workout-he-light-notes")
        app.buttons["note.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("note.field")))

        guard chooseInExerciseMenu("machine", ofExercise: 0, in: app) else { return }
        guard require(app.element("note.field"), in: app, "field of the machine setting") else { return }
        attachReducedScreenshot(named: "workout-he-light-machine")
        app.buttons["note.done"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("note.field")))

        guard chooseInWorkoutMenu("addCardio", in: app) else { return }
        guard require(app.buttons["cardio.save"].firstMatch, in: app, "cardio sheet") else { return }
        let speed = app.textFields["cardio.speed"].firstMatch
        speed.tap()
        speed.typeText("5.5")
        // The value can lag behind the typed keys; a decimal that is really lost still fails here.
        XCTAssertTrue(waitForValue("5.5", of: speed), "typed speed: \(String(describing: speed.value))")
        attachReducedScreenshot(named: "workout-he-light-cardio")
        app.buttons["cardio.cancel"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["cardio.save"].firstMatch))

        tapDone(setRow(0, 0, in: app), rightToLeft: true)
        XCTAssertTrue(app.element("restTimer.bar").waitForExistence(timeout: 5), "One tap logs the set")
        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.buttons["finish.confirm"].firstMatch, in: app, "finish summary") else { return }
        app.buttons["finish.confirm"].firstMatch.tap()
        guard require(app.element("finish.success"), in: app, "success state") else { return }
        attachReducedScreenshot(named: "workout-he-light-finished")
    }

    @MainActor
    func testLargestTextSizeKeepsTheWorkoutUsable() throws {
        var launch = UITestLaunch(textSize: .accessibilityXXXL, data: .history, now: Self.now)
        launch.extraArguments = ["-uiTestingOpenWorkout"]
        let app = launchApp(launch)
        guard require(app.element("screen.workout"), in: app, "workout screen", timeout: Self.launchTimeout) else { return }
        let row = setRow(0, 0, in: app)
        guard bringIntoView(row, in: app) else {
            require(row, in: app, "first set", timeout: 1)
            return
        }
        attachReducedScreenshot(named: "workout-en-light-ax-start")
        tapDone(row)
        XCTAssertTrue(waitForValue("done", of: row), "One tap logs the set at the largest text size")
        attachReducedScreenshot(named: "workout-en-light-ax-first-set-done")
        if app.buttons["workout.rirPrompt.dismiss"].firstMatch.waitForExistence(timeout: 3) {
            app.buttons["workout.rirPrompt.dismiss"].firstMatch.tap()
        }

        row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6)).tap()
        guard require(app.element("setEditor.title"), in: app, "set editor") else { return }
        XCTAssertTrue(app.textFields["setEditor.weight"].firstMatch.exists)
        attachReducedScreenshot(named: "workout-en-light-ax-set-editor")
        app.buttons["setEditor.close"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("setEditor.title")))

        app.buttons["workout.finish"].firstMatch.tap()
        guard require(app.element("finish.warning"), in: app, "finish summary") else { return }
        attachReducedScreenshot(named: "workout-en-light-ax-finish")
    }

    // MARK: Helpers

    /// Launches into the open "Upper A" workout. `prefilled`: with the synthetic history, so that the
    /// sets carry last time's weight and reps.
    @MainActor
    private func openWorkout(prefilled: Bool) -> XCUIApplication? {
        var launch = UITestLaunch(appearance: .light, data: prefilled ? .history : .openWorkout, now: Self.now)
        if prefilled {
            launch.extraArguments = ["-uiTestingOpenWorkout"]
        }
        let app = launchApp(launch)
        guard require(app.element("screen.workout"), in: app, "workout screen", timeout: Self.launchTimeout) else { return nil }
        return app
    }

    /// Opens the menu of an exercise card and taps one of its items ("swap", "notes", "machine",
    /// "history", "moveUp", "moveDown", "remove").
    @MainActor
    private func chooseInExerciseMenu(_ item: String, ofExercise index: Int, in app: XCUIApplication) -> Bool {
        let menu = app.buttons["workout.exercise.\(index).menu"].firstMatch
        bringIntoView(menu, in: app)
        guard require(menu, in: app, "menu of exercise \(index)") else { return false }
        menu.tap()
        let entry = app.buttons["workout.exercise.menu.\(item)"].firstMatch
        guard require(entry, in: app, "\(item) in the exercise menu") else { return false }
        entry.tap()
        return true
    }

    /// Opens the menu of the workout and taps one of its items ("notes", "addExercise", "addCardio",
    /// "reorder", "discard", "notFeelingWell").
    @MainActor
    private func chooseInWorkoutMenu(_ item: String, in app: XCUIApplication, screenshot: String? = nil) -> Bool {
        let menu = app.buttons["workout.menu"].firstMatch
        guard require(menu, in: app, "workout menu") else { return false }
        menu.tap()
        let entry = app.element("workout.menu.\(item)")
        // A tap is lost now and then on a busy simulator: one more try before giving up.
        if !entry.waitForExistence(timeout: 6), menu.isHittable {
            menu.tap()
        }
        guard require(entry, in: app, "\(item) in the workout menu") else { return false }
        if let screenshot {
            attachReducedScreenshot(named: screenshot)
        }
        entry.tap()
        return true
    }

    /// Opens the finished workout of the seam gallery in edit mode, from the More tab or from the
    /// gallery itself.
    @MainActor
    private func openFinishedWorkout(in app: XCUIApplication) -> Bool {
        if !app.element("screen.seams").exists {
            let seams = app.element("more.seams")
            guard scroll(to: seams, in: app, "Seams row") else { return false }
            seams.tap()
            // A tap is lost now and then on a busy simulator: one more try before giving up.
            if !app.element("screen.seams").waitForExistence(timeout: 8), seams.exists, seams.isHittable {
                seams.tap()
            }
            guard require(app.element("screen.seams"), in: app, "seam gallery") else { return false }
        }
        let edit = app.element("seams.workoutEdit")
        guard scroll(to: edit, in: app, "Edit the finished workout") else { return false }
        edit.tap()
        return require(app.element("workout.done"), in: app, "finished workout in edit mode")
    }

    /// Scrolls a plain list until `element` can be tapped: down the list first, then back up.
    @MainActor
    private func scroll(to element: XCUIElement, in app: XCUIApplication, _ what: String) -> Bool {
        if element.waitForExistence(timeout: 2), element.isHittable { return true }
        if app.scrollUp(to: element, maxSwipes: 6) { return true }
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 8 {
            app.swipeDown(velocity: .slow)
            swipes += 1
        }
        return require(element, in: app, what) && element.isHittable
    }

    @MainActor
    private func setRow(_ exercise: Int, _ set: Int, in app: XCUIApplication) -> XCUIElement {
        app.element("workout.set.\(exercise).\(set)")
    }

    /// Taps the done button of a set row: the row is one accessibility element, the button is at its
    /// trailing edge.
    @MainActor
    private func tapDone(_ row: XCUIElement, rightToLeft: Bool = false) {
        row.coordinate(withNormalizedOffset: CGVector(dx: rightToLeft ? 0.07 : 0.93, dy: 0.5)).tap()
    }

    /// Scrolls the workout list until `element` is in the part of the screen that no bar covers.
    /// Looks downwards for an element that does not exist yet (lists build their rows lazily).
    @MainActor
    @discardableResult
    private func bringIntoView(_ element: XCUIElement, in app: XCUIApplication, maxDrags: Int = 20) -> Bool {
        let window = app.windows.firstMatch.frame
        let top = window.minY + 150
        let bottom = window.maxY - 310
        for _ in 0..<maxDrags {
            if element.exists {
                let middle = element.frame.midY
                if middle >= top, middle <= bottom {
                    return true
                }
                drag(app, towardsEnd: middle > bottom)
            } else {
                drag(app, towardsEnd: true)
            }
        }
        guard element.exists else { return false }
        let middle = element.frame.midY
        return middle >= top && middle <= bottom
    }

    /// One slow drag of about a quarter of the screen, without the fling of a swipe.
    @MainActor
    private func drag(_ app: XCUIApplication, towardsEnd: Bool) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardsEnd ? 0.55 : 0.32))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: towardsEnd ? 0.32 : 0.55))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Reads every set of the workout from the top of the list to its end: identifier, spoken line and
    /// done state. Scrolls to the top first.
    @MainActor
    private func snapshotOfAllSets(in app: XCUIApplication) -> [String] {
        for _ in 0..<12 where !app.element("workout.exercise.0.name").exists
            || app.element("workout.exercise.0.name").frame.midY < app.windows.firstMatch.frame.minY + 150 {
            drag(app, towardsEnd: false)
        }
        var lines: [String] = []
        for (exerciseIndex, sets) in Self.plannedSets.enumerated() {
            for setIndex in 0..<sets {
                let row = setRow(exerciseIndex, setIndex, in: app)
                guard bringIntoView(row, in: app) else {
                    lines.append("workout.set.\(exerciseIndex).\(setIndex) missing")
                    continue
                }
                lines.append("\(exerciseIndex).\(setIndex) | \(row.label) | \(row.value as? String ?? "")")
            }
        }
        return lines
    }

    /// Puts the keyboard away with the button above it, when a software keyboard is shown.
    @MainActor
    private func hideKeyboard(in app: XCUIApplication) {
        let hide = app.buttons["setEditor.hideKeyboard"].firstMatch
        if hide.exists, hide.isHittable {
            hide.tap()
        }
    }

    /// Scrolls the sheet in front until `element` can be tapped.
    @MainActor
    private func reveal(_ element: XCUIElement, inSheetOf app: XCUIApplication) {
        // XCUITest calls a chip hittable that is under the bar with the Done button: a tap lands on the bar.
        let done = app.buttons["setEditor.done"].firstMatch
        func isFree() -> Bool {
            guard element.exists, element.isHittable else { return false }
            return !done.exists || element.frame.maxY <= done.frame.minY
        }
        var tries = 0
        while !isFree() && tries < 4 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
            let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.52))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
            tries += 1
        }
    }

    /// A number the way a weight field writes it: no trailing zeros ("45", "42.5").
    private func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }

    @MainActor
    private func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval = 6) -> Bool {
        wait(for: element, timeout: timeout, NSPredicate(format: "value == %@", value))
    }

    @MainActor
    private func waitForLabel(_ label: String, of element: XCUIElement, timeout: TimeInterval = 6) -> Bool {
        wait(for: element, timeout: timeout, NSPredicate(format: "label == %@", label))
    }

    @MainActor
    private func waitForSelection(of element: XCUIElement, timeout: TimeInterval = 6) -> Bool {
        wait(for: element, timeout: timeout, NSPredicate(format: "selected == true"))
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = 8) -> Bool {
        wait(for: element, timeout: timeout, NSPredicate(format: "exists == false"))
    }

    @MainActor
    private func wait(for element: XCUIElement, timeout: TimeInterval, _ predicate: NSPredicate) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
