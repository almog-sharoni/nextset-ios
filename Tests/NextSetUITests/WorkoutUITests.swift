import XCTest

/// The workout, used the way it is used in the gym: one tap per set, the question, undo, the sheets, the end, and the app
/// closed in the middle of it.
///
/// Every test starts from a fresh store with the example plan and an open "Upper A" (17 sets). With the seeded history the
/// numbers stand there; without it the first tap asks for the weight. The clock is frozen, so a rest never runs out by
/// itself; a launch with a later time shows the rest that is over.
final class WorkoutUITests: XCTestCase {
    private static let now = "2026-03-15T09:30:00Z"
    /// The rest that a set at `now` starts has half a minute left.
    private static let shortlyBeforeTheEnd = "2026-03-15T09:32:00Z"
    private static let later = "2026-03-15T09:40:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: From the first set to the end

    @MainActor
    func testOneTapPerSetUntilTheEnd() throws {
        guard let app = openWorkout() else { return }
        attachReducedScreenshot(named: "workout-en-light-01-ready")
        XCTAssertTrue(main(app).label.hasPrefix("Log set 1"))
        XCTAssertTrue(app.element("workout.reason").exists)
        let place = main(app).frame

        // One tap: logged, rest, question. A second tap right behind it does nothing.
        main(app).doubleTap()
        guard require(app.element("workout.question"), in: app, "question") else { return }
        XCTAssertTrue(app.element("workout.rest").exists)
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-en-light-02-question")
        XCTAssertTrue(main(app).label.hasPrefix("Log set 2"), "Two quick taps are one set")

        app.buttons["answer.2"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        XCTAssertTrue(line(app).contains("2 more possible"), line(app))
        attachReducedScreenshot(named: "workout-en-light-03-resting")

        // More rest, then no rest at all.
        app.buttons["workout.rest.add"].firstMatch.tap()
        app.buttons["workout.rest.skip"].firstMatch.tap()
        XCTAssertTrue(app.element("workout.thenRest").waitForExistence(timeout: 5))

        for number in 2...17 {
            // The button is locked until 0.8 s after the next exercise has come in.
            Thread.sleep(forTimeInterval: 1.6)
            let before = main(app).label
            main(app).tap()
            // Every other question is answered; the others wait until the end.
            if number.isMultiple(of: 3) == false, app.buttons["answer.3"].firstMatch.waitForExistence(timeout: 5) {
                Thread.sleep(forTimeInterval: 0.3)
                app.buttons["answer.3"].firstMatch.tap()
            }
            XCTAssertTrue(waitUntil { self.main(app).label != before  }, "set \(number): \(main(app).label)")
            if number == 3 {
                Thread.sleep(forTimeInterval: 1.2)
                attachReducedScreenshot(named: "workout-en-light-04-next-exercise")
            }
            if number == 16 { attachReducedScreenshot(named: "workout-en-light-05-last-set") }
        }
        guard require(app.element("workout.allDone"), in: app, "all sets done") else { return }
        XCTAssertFalse(app.element("workout.rest").exists || app.element("workout.thenRest").exists, "Nothing is left to rest for")
        attachReducedScreenshot(named: "workout-en-light-06-all-done")
        XCTAssertEqual(main(app).label, "Finish")
        XCTAssertEqual(main(app).frame.midX, place.midX, accuracy: 1, "The button has one place in every state")
        XCTAssertEqual(main(app).frame.midY, place.midY, accuracy: 1)
        Thread.sleep(forTimeInterval: 1)
        main(app).tap()

        guard require(app.element("screen.finished"), in: app, "the end") else { return }
        XCTAssertTrue(app.element("finished.summary").label.hasPrefix("17 sets in"), app.element("finished.summary").label)
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "workout-en-light-07-finished")

        // The answers that are missing.
        app.buttons["finished.unanswered"].firstMatch.tap()
        guard require(app.buttons["answers.done"].firstMatch, in: app, "answers afterwards") else { return }
        attachReducedScreenshot(named: "workout-en-light-08-answers")
        let count = app.buttons.matching(identifier: "answer.2").count
        XCTAssertGreaterThan(count, 1)
        app.buttons.matching(identifier: "answer.2").element(boundBy: 0).tap()
        app.buttons["answers.done"].firstMatch.tap()
        XCTAssertTrue(waitUntil { app.element("finished.unanswered").label.hasPrefix("\(count - 1) set") }, app.element("finished.unanswered").label)

        app.buttons["finished.note"].firstMatch.tap()
        let note = app.descendants(matching: .any).matching(identifier: "note.field").firstMatch
        guard require(note, in: app, "note") else { return }
        note.tap()
        note.typeText("Good day")
        app.buttons["note.done"].firstMatch.tap()

        app.buttons["finished.everySet"].firstMatch.tap()
        guard require(app.element("screen.workoutDetail"), in: app, "every set") else { return }
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["finished.done"].firstMatch.tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the workout") else { return }
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
        XCTAssertFalse(app.buttons["workout.miniBar"].firstMatch.exists)
    }

    // MARK: The order follows what is logged

    /// The third exercise is logged first: the list shows it first, Undo puts it back, and after its last set the skipped
    /// first one comes.
    @MainActor
    func testLoggingALaterExerciseMovesItAhead() throws {
        guard let app = openWorkout() else { return }
        let first = name(app)
        func openList() -> Bool {
            app.buttons["workout.list"].firstMatch.tap()
            return require(app.element("workout.exercise.3"), in: app, "all exercises")
        }
        func closeList() {
            app.buttons["sheet.close"].firstMatch.tap()
            XCTAssertTrue(waitForDisappearance(of: app.element("workout.exercise.3")))
        }
        guard openList() else { return }
        app.element("workout.exercise.3").tap()
        XCTAssertTrue(waitUntil { name(app).contains("Row") }, name(app))
        Thread.sleep(forTimeInterval: 1)
        log(app)
        XCTAssertTrue(name(app).contains("Row"), name(app))
        guard openList() else { return }
        XCTAssertTrue(app.element("workout.exercise.1").label.contains("Row"), app.element("workout.exercise.1").label)
        XCTAssertTrue(app.element("workout.exercise.2").label.contains(first), app.element("workout.exercise.2").label)
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-en-light-30-logged-early")
        closeList()

        undo(app)
        XCTAssertTrue(waitUntil { self.main(app).label.hasPrefix("Log set 1") }, main(app).label)
        guard openList() else { return }
        XCTAssertTrue(app.element("workout.exercise.1").label.contains(first), app.element("workout.exercise.1").label)
        XCTAssertTrue(app.element("workout.exercise.3").label.contains("Row"), app.element("workout.exercise.3").label)
        closeList()

        for _ in 1...3 { log(app) }
        XCTAssertTrue(waitUntil { name(app) == first }, name(app))
        XCTAssertTrue(waitUntil { self.main(app).label.hasPrefix("Log set 1") }, main(app).label)
        Thread.sleep(forTimeInterval: 1)
        attachReducedScreenshot(named: "workout-en-light-31-skipped-one-next")
    }

    // MARK: Undo and the closed app

    @MainActor
    func testUndoGoesBackStepByStep() throws {
        guard let app = openWorkout() else { return }
        log(app)
        app.buttons["answer.1"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        log(app)
        undo(app)
        XCTAssertTrue(waitUntil { self.main(app).label.hasPrefix("Log set 2") }, main(app).label)
        XCTAssertTrue(app.element("workout.rest").exists, "The rest of set 1 goes on")
        XCTAssertFalse(app.element("workout.question").exists)
        undo(app)
        XCTAssertTrue(app.element("workout.question").waitForExistence(timeout: 5), "The question of set 1 is back")
        undo(app)
        XCTAssertTrue(waitUntil { self.main(app).label.hasPrefix("Log set 1") }, main(app).label)
        XCTAssertFalse(app.element("workout.rest").exists)
        XCTAssertFalse(app.buttons["setLine.undo"].firstMatch.exists)
    }

    @MainActor
    func testNothingIsLostWhenTheAppIsClosed() throws {
        guard var app = openWorkout() else { return }
        log(app)
        // Closed with the question open.
        app.terminate()
        app = launchApp(launch(keepsData: true))
        guard require(app.element("workout.question"), in: app, "question after a restart", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.element("workout.rest").exists)
        XCTAssertTrue(main(app).label.hasPrefix("Log set 2"))
        app.buttons["answer.0"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        log(app)
        app.buttons["answer.skip"].firstMatch.tap()
        log(app)
        // The next exercise is there; closed right then, and opened when the rest is over.
        XCTAssertTrue(waitUntil { name(app) != "Chest Press Machine" })
        let before = name(app)
        app.terminate()
        app = launchApp(launch(keepsData: true, now: Self.later))
        guard require(main(app), in: app, "round button after a restart", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(name(app), before)
        XCTAssertTrue(app.element("workout.question").exists, "The question of the exercise before is still open")
        XCTAssertFalse(app.element("workout.rest").exists, "That rest is long over")
        XCTAssertTrue(app.element("workout.thenRest").exists)
        undo(app)
        XCTAssertTrue(waitUntil { name(app) == "Chest Press Machine" })
        XCTAssertTrue(main(app).label.hasPrefix("Log set 3"))
    }

    /// Closed in the middle of a rest: the rest goes on, ends, says so for a few seconds, and leaves.
    @MainActor
    func testRestGoesOnAfterTheAppWasClosedAndEnds() throws {
        guard var app = openWorkout() else { return }
        log(app)
        app.buttons["answer.2"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        app.terminate()
        var running = launch(keepsData: true, now: Self.shortlyBeforeTheEnd)
        running.extraArguments = ["-uiTestingClockRuns"]
        app = launchApp(running)
        guard require(app.element("workout.rest"), in: app, "rest after a restart", timeout: Self.launchTimeout) else { return }
        guard require(app.element("workout.restOver"), in: app, "rest over", timeout: 45) else { return }
        attachReducedScreenshot(named: "workout-en-light-09-rest-over")
        XCTAssertTrue(app.element("workout.thenRest").waitForExistence(timeout: 20))
        XCTAssertTrue(main(app).label.hasPrefix("Log set 2"))
    }

    // MARK: Numbers

    @MainActor
    func testTypesTheFirstWeightAndChangesASet() throws {
        guard let app = openWorkout(prefilled: false) else { return }
        XCTAssertEqual(main(app).label, "Weight?")
        attachReducedScreenshot(named: "workout-en-light-10-first-time")
        main(app).tap()
        let weight = app.textFields["typing.weight"].firstMatch
        guard require(weight, in: app, "keypad") else { return }
        weight.typeText("42.5")
        XCTAssertEqual(typedValue(weight), "42.5")
        attachReducedScreenshot(named: "workout-en-light-11-typing")
        app.buttons["typing.switch"].firstMatch.tap()
        let reps = app.textFields["typing.reps"].firstMatch
        reps.typeText("11")
        XCTAssertEqual(typedValue(reps), "11")
        app.buttons["typing.done"].firstMatch.tap()
        XCTAssertTrue(waitUntil { self.main(app).label.hasPrefix("Log set 1") }, main(app).label)
        // Until the keyboard is gone it covers the round button, and the tap would land beside it.
        XCTAssertTrue(waitForDisappearance(of: app.keyboards.firstMatch))

        log(app)
        XCTAssertTrue(main(app).label.hasPrefix("Log set 2"), "The weight is for the other sets too")
        app.buttons["answer.2"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))

        // Set 1 was heavier.
        app.descendants(matching: .any).matching(identifier: "setChip.1").firstMatch.tap()
        guard require(app.buttons["changeSet.save"].firstMatch, in: app, "change a set") else { return }
        attachReducedScreenshot(named: "workout-en-light-12-change-a-set")
        step(app, "weight", up: true)
        XCTAssertTrue(app.buttons["changeSet.onlyThis"].firstMatch.waitForExistence(timeout: 5), "Sets 2 and 3 change too")
        attachReducedScreenshot(named: "workout-en-light-13-change-followers")
        app.buttons["changeSet.save"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["changeSet.save"].firstMatch))
        XCTAssertTrue(line(app).contains("45 kg"), line(app))
        undo(app)
        XCTAssertTrue(waitUntil { self.line(app).contains("42.5 kg") }, line(app))

        // Deleted, and back.
        app.descendants(matching: .any).matching(identifier: "setChip.1").firstMatch.tap()
        app.buttons["changeSet.delete"].firstMatch.tap()
        XCTAssertTrue(waitUntil { self.line(app).contains("deleted") }, line(app))
        undo(app)
        XCTAssertTrue(waitUntil { self.main(app).label.hasPrefix("Log set 2") }, main(app).label)

        // One more set, and a kind of set.
        app.descendants(matching: .any).matching(identifier: "setChips.add").firstMatch.tap()
        let another = app.buttons["workout.addSet"].firstMatch
        guard require(another, in: app, "menu of the plus") else { return }
        another.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "setChip.4").firstMatch.waitForExistence(timeout: 5))
        app.descendants(matching: .any).matching(identifier: "setChip.4").firstMatch.press(forDuration: 1)
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "workout-en-light-14-set-menu")
        guard require(app.buttons["workout.deleteSet"].firstMatch, in: app, "menu of a set") else { return }
        XCTAssertTrue(app.staticTexts["Set 4 is"].firstMatch.exists)
        app.buttons["workout.deleteSet"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.descendants(matching: .any).matching(identifier: "setChip.4").firstMatch))
    }

    // MARK: Sheets and menus

    @MainActor
    func testListSwapNotesAndWalk() throws {
        // Finding and tapping the Undo message can take a slow simulator longer than the 6 s it stays.
        var slow = launch()
        slow.extraArguments.append("-uiTestingLongUndo")
        guard let app = openWorkout(slow) else { return }
        log(app)
        // All exercises: go there, take one out and bring it back, add one.
        app.buttons["workout.list"].firstMatch.tap()
        guard require(app.element("workout.exercise.3"), in: app, "all exercises") else { return }
        attachReducedScreenshot(named: "workout-en-light-15-list")
        app.element("workout.exercise.2").swipeLeft()
        let leaveOut = app.buttons["Leave out"].firstMatch
        if leaveOut.waitForExistence(timeout: 3) { leaveOut.tap() }
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.exercise.7")))
        let undo = app.buttons.matching(identifier: "undoToast.undo")
        guard require(undo.firstMatch, in: app, "undo message in the list") else { return }
        attachReducedScreenshot(named: "workout-en-light-16-list-undo")
        // The screen behind the sheet has one too.
        XCTAssertTrue(waitUntil { undo.allElementsBoundByIndex.contains { $0.isHittable } })
        undo.allElementsBoundByIndex.first { $0.isHittable }?.tap()
        XCTAssertTrue(app.element("workout.exercise.7").waitForExistence(timeout: 5))
        app.element("workout.exercise.3").tap()
        XCTAssertTrue(waitUntil { name(app).contains("Row") }, name(app))

        // Swap, tapped while the list is still closing: the tap must not get lost.
        for _ in 0..<3 {
            app.buttons["workout.swap"].firstMatch.tap()
            guard require(app.element("swap.1"), in: app, "swap") else { return }
            app.buttons["sheet.close"].firstMatch.tap()
            app.buttons["workout.list"].firstMatch.tap()
            guard require(app.element("workout.exercise.3"), in: app, "all exercises again") else { return }
            app.element("workout.exercise.3").tap()
        }
        app.buttons["workout.swap"].firstMatch.tap()
        guard require(app.element("swap.1"), in: app, "swap") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "workout-en-light-17-swap")
        let before = name(app)
        app.element("swap.1").tap()
        XCTAssertTrue(waitUntil { app.element("workout.exerciseName").exists && name(app) != before })

        // The menu, note and seat.
        app.buttons["workout.menu"].firstMatch.tap()
        guard require(app.buttons["workout.menu.notes"].firstMatch, in: app, "menu") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-en-light-18-menu")
        app.buttons["workout.menu.notes"].firstMatch.tap()
        let seat = app.element("notes.seat")
        guard require(seat, in: app, "note and seat") else { return }
        seat.tap()
        seat.typeText("4")
        attachReducedScreenshot(named: "workout-en-light-19-note")
        app.buttons["notes.done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workout.seat"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["workout.seat"].firstMatch.label, "Seat 4")

        // A walk.
        app.buttons["workout.menu"].firstMatch.tap()
        app.buttons["workout.menu.cardio"].firstMatch.tap()
        guard require(app.buttons["cardio.save"].firstMatch, in: app, "walk or run") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-en-light-20-walk")
        app.buttons["cardio.save"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["cardio.save"].firstMatch))
        app.buttons["workout.list"].firstMatch.tap()
        XCTAssertTrue(app.scrollUp(to: app.element("workout.cardioRow")))
        app.buttons["sheet.close"].firstMatch.tap()

        // An easy day.
        app.buttons["workout.menu"].firstMatch.tap()
        app.buttons["workout.menu.easyDay"].firstMatch.tap()
        XCTAssertTrue(waitUntil { app.element("workout.reason").exists })
        attachReducedScreenshot(named: "workout-en-light-21-easy-day")

        // How to do it opens and comes back.
        app.buttons["workout.menu"].firstMatch.tap()
        app.buttons["workout.menu.howTo"].firstMatch.tap()
        guard require(app.element("screen.exerciseDetail"), in: app, "how to do it") else { return }
    }

    @MainActor
    func testEndsWithOpenSetsAndDiscards() throws {
        guard let app = openWorkout() else { return }
        // Nothing is ticked: there is nothing to save.
        openMenu(app, "workout.menu.end")
        guard require(app.buttons["end.withoutSaving"].firstMatch, in: app, "end without a set") else { return }
        attachReducedScreenshot(named: "workout-en-light-22-end-empty")
        app.buttons["end.keepGoing"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.buttons["end.keepGoing"].firstMatch))
        log(app)

        // Discarded, and brought back.
        openMenu(app, "workout.menu.discard")
        let confirm = app.alerts.buttons["Discard workout"].firstMatch
        guard require(confirm, in: app, "discard question") else { return }
        confirm.tap()
        guard require(app.buttons["undoToast.undo"].firstMatch, in: app, "undo of the discarded workout") else { return }
        XCTAssertFalse(app.element("screen.workout").exists)
        app.buttons["undoToast.undo"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("openWorkouts", "1"), "probe: \(app.probe())")
        if !app.element("screen.workout").waitForExistence(timeout: 5) { app.element("today.resume").firstMatch.tap() }

        openMenu(app, "workout.menu.end")
        guard require(app.buttons["end.save"].firstMatch, in: app, "end with open sets") else { return }
        XCTAssertTrue(app.element("end.message").label.hasPrefix("16 sets are not ticked."), app.element("end.message").label)
        attachReducedScreenshot(named: "workout-en-light-23-end")
        app.buttons["end.save"].firstMatch.tap()
        guard require(app.element("screen.finished"), in: app, "the end") else { return }
        XCTAssertTrue(app.element("finished.summary").label.hasPrefix("1 set in"), app.element("finished.summary").label)
        attachReducedScreenshot(named: "workout-en-light-24-finished-one-set")
        app.buttons["finished.done"].firstMatch.tap()
        XCTAssertTrue(app.waitForProbe("openWorkouts", "0"), "probe: \(app.probe())")
    }

    /// The offer beside the picture is taken and taken back; the menu of the plus; a warm-up first.
    @MainActor
    func testOfferTakenAndBackAndWarmUp() throws {
        guard let app = openWorkout() else { return }
        let offer = app.buttons["workout.offer"].firstMatch
        guard require(offer, in: app, "offer") else { return }
        let before = main(app).label, first = offer.label
        offer.tap()
        XCTAssertTrue(waitUntil { offer.exists && offer.label != first }, offer.label)
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "workout-en-light-25-offer-taken")
        offer.tap()
        XCTAssertTrue(waitUntil { offer.exists && offer.label == first }, offer.label)
        XCTAssertEqual(main(app).label, before)

        app.descendants(matching: .any).matching(identifier: "setChips.add").firstMatch.tap()
        let warmup = app.buttons["workout.addWarmup"].firstMatch
        guard require(warmup, in: app, "menu of the plus") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "workout-en-light-26-add-menu")
        warmup.tap()
        XCTAssertTrue(waitUntil { self.main(app).label == "Weight?" }, main(app).label)
        attachReducedScreenshot(named: "workout-en-light-27-warm-up")
        undoWarmUp(app)
        XCTAssertTrue(waitUntil { self.main(app).label == before }, main(app).label)
    }

    @MainActor
    private func undoWarmUp(_ app: XCUIApplication) {
        app.descendants(matching: .any).matching(identifier: "setChip.1").firstMatch.press(forDuration: 1)
        let delete = app.buttons["workout.deleteSet"].firstMatch
        if delete.waitForExistence(timeout: 5) { delete.tap() }
    }

    /// The smaller phones of the sizes board; everything stays inside and can be tapped.
    @MainActor
    func testSmallerPhones() throws {
        for (size, language) in [("375x812", UITestLanguage.english), ("375x667", .english), ("375x812", .hebrew)] {
            var small = launch(language: language)
            small.extraArguments += ["-uiTestingPhone", size]
            let app = launchApp(small)
            guard require(main(app), in: app, "round button on \(size)", timeout: Self.launchTimeout) else { return }
            Thread.sleep(forTimeInterval: 1)
            log(app)
            attachReducedScreenshot(named: "workout-\(language.code)-light-size-\(size)")
            for identifier in ["workout.rest.add", "workout.rest.skip", "answer.0", "answer.skip", "setLine.undo", "workout.menu", "workout.swap"] {
                XCTAssertTrue(app.buttons[identifier].firstMatch.isHittable, "\(identifier) on \(size)")
            }
            // Words beside the round button keep their distance from it.
            let skip = app.buttons["workout.rest.skip"].firstMatch.frame, plate = main(app).frame
            XCTAssertFalse(skip.insetBy(dx: -4, dy: 0).intersects(plate), "\(skip) and \(plate) on \(size)")
            app.terminate()
        }
    }

    /// A long name with wide numbers, an exercise without a weight, and one whose weight is help (drawings 10b, 10c, 87b).
    @MainActor
    func testUnusualExercises() throws {
        var long = launch(language: .hebrew)
        long.extraArguments += ["-uiTestingFirstExercise", "לחיצת רגליים אנכית במכשיר הישן שבחדר הקטן"]
        guard let hebrew = openWorkout(long) else { return }
        XCTAssertTrue(name(hebrew).contains("שבחדר הקטן"), name(hebrew))
        type("102.5", into: "weight", in: hebrew)
        type("100", into: "reps", in: hebrew)
        attachReducedScreenshot(named: "workout-he-light-long-name")
        openContextMenu(hebrew)
        attachReducedScreenshot(named: "workout-he-light-set-menu")
        hebrew.terminate()

        var wide = launch()
        wide.extraArguments += ["-uiTestingFirstExercise", "Calf Raises on the old leg press"]
        guard let app = openWorkout(wide) else { return }
        type("102.5", into: "weight", in: app)
        type("100", into: "reps", in: app)
        attachReducedScreenshot(named: "workout-en-light-wide-numbers")
        app.terminate()

        for kind in ["noWeight", "help"] {
            var other = launch(prefilled: kind == "help")
            other.extraArguments += ["-uiTestingFirstExercise", kind]
            guard let app = openWorkout(other) else { return }
            attachReducedScreenshot(named: "workout-en-light-\(kind)")
            app.terminate()
        }
    }

    // MARK: Hebrew, dark; largest text

    @MainActor
    func testHebrewDark() throws {
        guard let app = openWorkout(language: .hebrew, appearance: .dark) else { return }
        attachReducedScreenshot(named: "workout-he-dark-01-ready")
        log(app)
        Thread.sleep(forTimeInterval: 0.4)
        attachReducedScreenshot(named: "workout-he-dark-02-question")
        app.buttons["answer.2"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        Thread.sleep(forTimeInterval: 0.4)
        attachReducedScreenshot(named: "workout-he-dark-03-resting")
        app.buttons["workout.menu"].firstMatch.tap()
        if app.buttons["workout.menu.end"].firstMatch.waitForExistence(timeout: 5) {
            Thread.sleep(forTimeInterval: 0.6)
            attachReducedScreenshot(named: "workout-he-dark-03b-menu")
        }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
        Thread.sleep(forTimeInterval: 0.8)
        app.descendants(matching: .any).matching(identifier: "setChip.1").firstMatch.tap()
        guard require(app.buttons["changeSet.save"].firstMatch, in: app, "change a set") else { return }
        step(app, "weight", up: true)
        Thread.sleep(forTimeInterval: 1)
        attachReducedScreenshot(named: "workout-he-dark-04-change")
        app.buttons["changeSet.close"].firstMatch.tap()
        app.descendants(matching: .any).matching(identifier: "setNumbers.weight").firstMatch.tap()
        if app.textFields["typing.weight"].firstMatch.waitForExistence(timeout: 5) {
            Thread.sleep(forTimeInterval: 0.6)
            attachReducedScreenshot(named: "workout-he-dark-05-typing")
            app.buttons["typing.close"].firstMatch.tap()
        }
        app.buttons["workout.list"].firstMatch.tap()
        guard require(app.element("workout.exercise.1"), in: app, "all exercises") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-he-dark-06-list")
        app.buttons["sheet.close"].firstMatch.tap()
        app.buttons["workout.swap"].firstMatch.tap()
        guard require(app.element("swap.1"), in: app, "swap") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "workout-he-dark-07-swap")
        app.buttons["sheet.close"].firstMatch.tap()
        openMenu(app, "workout.menu.cardio")
        guard require(app.buttons["cardio.save"].firstMatch, in: app, "walk or run") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-he-dark-08-walk")
        app.buttons["sheet.close"].firstMatch.tap()
        openMenu(app, "workout.menu.end")
        guard require(app.buttons["end.save"].firstMatch, in: app, "end") else { return }
        Thread.sleep(forTimeInterval: 0.5)
        attachReducedScreenshot(named: "workout-he-dark-09-end")
        app.buttons["end.save"].firstMatch.tap()
        guard require(app.element("screen.finished"), in: app, "the end") else { return }
        Thread.sleep(forTimeInterval: 0.8)
        attachReducedScreenshot(named: "workout-he-dark-10-finished")
    }

    @MainActor
    func testLargestText() throws {
        guard let app = openWorkout(textSize: .accessibilityXXXL) else { return }
        attachReducedScreenshot(named: "workout-en-ax-01-ready")
        XCTAssertTrue(main(app).isHittable)
        main(app).tap()
        guard require(app.element("workout.question"), in: app, "question") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "workout-en-ax-02-question")
        XCTAssertTrue(main(app).isHittable)
        XCTAssertTrue(app.buttons["answer.2"].firstMatch.isHittable)
        app.buttons["answer.2"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        attachReducedScreenshot(named: "workout-en-ax-03-resting")
        app.descendants(matching: .any).matching(identifier: "setChip.1").firstMatch.tap()
        guard require(app.buttons["changeSet.save"].firstMatch, in: app, "change a set") else { return }
        attachReducedScreenshot(named: "workout-en-ax-04-change")
        XCTAssertTrue(app.buttons["changeSet.save"].firstMatch.isHittable)
        app.buttons["changeSet.close"].firstMatch.tap()
        app.buttons["workout.list"].firstMatch.tap()
        guard require(app.element("workout.exercise.1"), in: app, "all exercises") else { return }
        attachReducedScreenshot(named: "workout-en-ax-05-list")
        app.buttons["sheet.close"].firstMatch.tap()
        openMenu(app, "workout.menu.end")
        guard require(app.buttons["end.save"].firstMatch, in: app, "end") else { return }
        attachReducedScreenshot(named: "workout-en-ax-06-end")
        app.scrollUp(to: app.buttons["end.save"].firstMatch)
        app.buttons["end.save"].firstMatch.tap()
        guard require(app.element("screen.finished"), in: app, "the end") else { return }
        attachReducedScreenshot(named: "workout-en-ax-07-finished")
        XCTAssertTrue(app.buttons["finished.done"].firstMatch.isHittable)
    }

    /// The same in Hebrew, while resting (drawing 91e), and wide numbers (91c).
    @MainActor
    func testLargestTextInHebrew() throws {
        guard let app = openWorkout(language: .hebrew, textSize: .accessibilityXXXL) else { return }
        main(app).tap()
        guard require(app.element("workout.question"), in: app, "question") else { return }
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "workout-he-ax-question")
        app.buttons["answer.2"].firstMatch.tap()
        XCTAssertTrue(waitForDisappearance(of: app.element("workout.question")))
        type("102.5", into: "weight", in: app)
        Thread.sleep(forTimeInterval: 0.6)
        attachReducedScreenshot(named: "workout-he-ax-resting")
        XCTAssertTrue(main(app).isHittable)
        XCTAssertTrue(app.buttons["workout.rest.skip"].firstMatch.isHittable)
        app.buttons["workout.menu"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        attachReducedScreenshot(named: "workout-he-ax-menu")
    }

    // MARK: Helpers

    /// Opens the keypad on a number, types and closes it with Done.
    @MainActor
    private func type(_ text: String, into field: String, in app: XCUIApplication) {
        app.descendants(matching: .any).matching(identifier: "setNumbers.\(field)").firstMatch.tap()
        let input = app.textFields["typing.\(field)"].firstMatch
        guard require(input, in: app, "keypad for \(field)") else { return }
        Thread.sleep(forTimeInterval: 0.4)
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + text)
        app.buttons["typing.done"].firstMatch.tap()
        XCTAssertTrue(input.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// The menu of the current set.
    @MainActor
    private func openContextMenu(_ app: XCUIApplication) {
        app.descendants(matching: .any).matching(identifier: "setChip.1").firstMatch.press(forDuration: 1)
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func launch(
        language: UITestLanguage = .english, appearance: UITestAppearance = .light, textSize: UITestLaunch.TextSize? = nil,
        prefilled: Bool = true, keepsData: Bool = false, now: String = WorkoutUITests.now
    ) -> UITestLaunch {
        var launch = UITestLaunch(language: language, appearance: appearance, textSize: textSize, data: .openWorkout, now: now)
        launch.keepsData = keepsData
        if keepsData { launch.data = .examplePlan }
        if prefilled, !keepsData { launch.extraArguments = ["-uiTestingSeedHistory"] }
        return launch
    }

    @MainActor
    private func openWorkout(
        language: UITestLanguage = .english, appearance: UITestAppearance = .light, textSize: UITestLaunch.TextSize? = nil, prefilled: Bool = true
    ) -> XCUIApplication? {
        openWorkout(launch(language: language, appearance: appearance, textSize: textSize, prefilled: prefilled))
    }

    @MainActor
    private func openWorkout(_ launch: UITestLaunch) -> XCUIApplication? {
        let app = launchApp(launch)
        guard require(app.buttons["workout.main"].firstMatch, in: app, "round button", timeout: Self.launchTimeout) else { return nil }
        // The screen has come in, and the person stands still.
        Thread.sleep(forTimeInterval: 1)
        return app
    }

    @MainActor
    private func main(_ app: XCUIApplication) -> XCUIElement { app.buttons["workout.main"].firstMatch }

    @MainActor
    private func name(_ app: XCUIApplication) -> String {
        app.element("workout.exerciseName").label.filter { !"\u{2066}\u{2067}\u{2068}\u{2069}".contains($0) }
    }

    @MainActor
    private func line(_ app: XCUIApplication) -> String {
        let line = app.element("workout.line")
        let text = line.staticTexts.firstMatch
        return (text.exists ? text.label : line.label).replacingOccurrences(of: "\u{00A0}", with: " ").filter { !"\u{2066}\u{2067}\u{2068}\u{2069}".contains($0) }
    }

    /// Logs the set that is shown and waits until its question stands there and the lock is over.
    @MainActor
    private func log(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        main(app).tap()
        XCTAssertTrue(app.element("workout.question").waitForExistence(timeout: 5), "question after a set", file: file, line: line)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func undo(_ app: XCUIApplication) { app.buttons["setLine.undo"].firstMatch.tap() }

    /// Plus stands on the right, minus on the left, in both languages.
    @MainActor
    private func step(_ app: XCUIApplication, _ field: String, up: Bool) {
        let number = app.descendants(matching: .any).matching(identifier: "setNumbers.\(field)").firstMatch
        let capsule = number.coordinate(withNormalizedOffset: CGVector(dx: up ? 0.75 : 0.25, dy: 1)).withOffset(CGVector(dx: 0, dy: 26))
        capsule.tap()
    }

    @MainActor
    private func openMenu(_ app: XCUIApplication, _ item: String) {
        app.buttons["workout.menu"].firstMatch.tap()
        let entry = app.buttons[item].firstMatch
        // At the largest text the end of the menu comes only with scrolling.
        for _ in 0..<4 where !(entry.waitForExistence(timeout: 2) && entry.isHittable) { app.swipeUp() }
        entry.tap()
    }

    /// The number in a field of the keypad, without the invisible character it starts with.
    @MainActor
    private func typedValue(_ field: XCUIElement) -> String? {
        (field.value as? String)?.filter { $0 != "\u{200B}" }
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = 5) -> Bool { element.waitForNonExistence(timeout: timeout) }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.15)
        }
        return condition()
    }
}
