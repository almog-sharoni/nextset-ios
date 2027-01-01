import XCTest

/// Every identifier of the workout: the page, the window of the rest, the list with its pages, the end and the hints. Tests ask
/// here and write none of them down themselves, so that a change is made in one place.
///
/// ```swift
/// let page = WorkoutPage(app)
/// page.dial.tap()
/// XCTAssertTrue(page.answer(2).waitForExistence(timeout: 5))
/// page.answer(2).tap()
/// ```
@MainActor
struct WorkoutPage {
    let app: XCUIApplication

    init(_ app: XCUIApplication) { self.app = app }

    // MARK: The page

    var screen: XCUIElement { app.element("screen.workout") }
    /// Opens the list.
    var exerciseName: XCUIElement { app.element("workout.exerciseName") }
    var undo: XCUIElement { app.element("workout.undo") }
    /// The small line: the kind of the set, "Waiting 4:10", "Chest Press Machine, rest 1:12".
    var status: XCUIElement { app.element("workout.status") }
    var weight: XCUIElement { app.element("workout.weight") }
    var lessWeight: XCUIElement { app.element("workout.weight.less") }
    var moreWeight: XCUIElement { app.element("workout.weight.more") }
    var marks: XCUIElement { app.element("workout.marks") }

    // MARK: The block

    /// The number while lifting: a tap saves the set, a slide changes the number.
    var dial: XCUIElement { app.element("workout.main") }
    /// The clock of the rest: a tap opens its window.
    var clock: XCUIElement { app.element("workout.rest") }
    /// The line on the block: done earlier, taking turns, a hint of the question.
    var line: XCUIElement { app.element("workout.line") }

    // MARK: The rest

    /// The printed number.
    var number: XCUIElement { app.element("workout.number") }
    var question: XCUIElement { app.element("workout.question") }
    /// A key of the question: 0 to 4, 4 is "4+".
    func answer(_ rir: Int) -> XCUIElement { app.element("answer.\(rir)") }
    /// The line with the chosen answer.
    var chosenAnswer: XCUIElement { app.element("workout.answer") }
    var startNow: XCUIElement { app.element("workout.startNow") }
    /// The exercise that comes after the rest.
    var next: XCUIElement { app.element("workout.next") }

    // MARK: The window of the rest

    var shorterRest: XCUIElement { app.element("rest.less") }
    var longerRest: XCUIElement { app.element("rest.more") }
    /// 60, 90, 120, 150, 180 or 240.
    func restTime(_ seconds: Int) -> XCUIElement { app.element("rest.time.\(seconds)") }
    var onlyNow: XCUIElement { app.element("rest.onlyNow") }
    var always: XCUIElement { app.element("rest.always") }

    // MARK: The keypad

    var keypad: XCUIElement { app.element("typing") }
    var typedWeight: XCUIElement { app.element("typing.weight") }
    var typingDone: XCUIElement { app.element("typing.done") }
    var typingClose: XCUIElement { app.element("typing.close") }

    // MARK: The list

    var list: XCUIElement { app.element("workout.exercises") }
    /// A row, from 1.
    func row(_ number: Int) -> XCUIElement { app.element("workout.exercise.\(number)") }
    /// "…" at the end of a row, from 1; its entries are ``RowAction``.
    func rowMore(_ number: Int) -> XCUIElement { app.element("workout.row.\(number).more") }

    enum RowAction: String, CaseIterable { case swap, note, howTo, addSet, addWarmup, moveUp, moveDown, leaveOut }

    func rowAction(_ action: RowAction) -> XCUIElement { app.element("row.\(action.rawValue)") }

    /// Under the name of the current row.
    var offer: XCUIElement { app.element("workout.offer") }
    var reason: XCUIElement { app.element("workout.reason") }
    var addExercise: XCUIElement { app.element("workout.addExercise") }
    var cardioRow: XCUIElement { app.element("workout.cardioRow") }
    var addCardio: XCUIElement { app.element("workout.addCardio") }
    var workoutNote: XCUIElement { app.element("workout.note") }
    var easyDay: XCUIElement { app.element("workout.easyDay") }
    var end: XCUIElement { app.element("workout.end") }
    var discard: XCUIElement { app.element("workout.discard") }
    /// "Hide workout".
    var hide: XCUIElement { front("workout.minimise") }
    /// Closes the list or a page of it.
    var closeSheet: XCUIElement { app.element("sheet.close") }

    // MARK: Its pages

    /// Another exercise, from 1.
    func swap(_ number: Int) -> XCUIElement { app.element("swap.\(number)") }
    var swapAll: XCUIElement { app.element("swap.all") }
    var seat: XCUIElement { app.element("notes.seat") }
    var exerciseNote: XCUIElement { app.element("notes.exercise") }
    var notesWorkout: XCUIElement { app.element("notes.workout") }
    var notesDone: XCUIElement { app.element("notes.done") }

    enum CardioField: String { case minutes, speed, incline, field, save, delete }

    func cardio(_ field: CardioField) -> XCUIElement { app.element("cardio.\(field.rawValue)") }

    /// Minus and plus of "Change a set".
    var changeSetLessWeight: XCUIElement { front("changeSet.weight.less") }
    var changeSetMoreWeight: XCUIElement { front("changeSet.weight.more") }
    var changeSetWeight: XCUIElement { front("changeSet.weight") }
    var changeSetLessReps: XCUIElement { front("changeSet.reps.less") }
    var changeSetMoreReps: XCUIElement { front("changeSet.reps.more") }
    var changeSetReps: XCUIElement { front("changeSet.reps") }

    var changeSet: XCUIElement { app.element("changeSet") }
    /// A chip, from 1.
    func changeSetChip(_ number: Int) -> XCUIElement { front("changeSet.set.\(number)") }

    enum ChangeSetPart: String { case half, kind, onlyThis, notDone, delete, addSet, save }

    func changeSet(_ part: ChangeSetPart) -> XCUIElement { front("changeSet.\(part.rawValue)") }

    var endMessage: XCUIElement { app.element("end.message") }
    var endSave: XCUIElement { app.element("end.save") }
    var endWithoutSaving: XCUIElement { app.element("end.withoutSaving") }
    var endKeepGoing: XCUIElement { app.element("end.keepGoing") }

    // MARK: The end

    /// All numbers on the full colour.
    var summary: XCUIElement { app.element("workout.summary") }
    var finish: XCUIElement { app.element("workout.finish") }
    var finishedScreen: XCUIElement { app.element("screen.finished") }

    enum FinishedPart: String { case title, summary, comparison, record, unanswered, everySet, note, next, done }

    func finished(_ part: FinishedPart) -> XCUIElement { app.element("finished.\(part.rawValue)") }

    /// A set without an answer, from 1.
    func answersSet(_ number: Int) -> XCUIElement { app.element("answers.set.\(number)") }
    var answersDone: XCUIElement { app.element("answers.done") }
    var noteField: XCUIElement { app.element("note.field") }
    var noteDone: XCUIElement { app.element("note.done") }

    // MARK: Put aside, messages, hints

    var miniBar: XCUIElement { app.element("workout.miniBar") }
    var undoToast: XCUIElement { app.element("undoToast") }
    var undoToastMessage: XCUIElement { app.element("undoToast.message") }
    var undoToastButton: XCUIElement { app.element("undoToast.undo") }
    /// "Stop" beside "Taking turns" in the list.
    var stopTurns: XCUIElement { app.element("workout.stopTurns") }
    /// On Today.
    var resume: XCUIElement { app.element("today.resume") }
    /// 1 to 3. The line with the first question is ``line``.
    func hint(_ number: Int) -> XCUIElement { app.element("hint.\(number)") }
    var closeHint: XCUIElement { app.element("hint.close") }
    var showHintsAgain: XCUIElement { app.element("howItWorks.showHints") }

    // MARK: Ways in and out

    /// Opens the list and waits until it has come up. The screen opens it from the name of the exercise.
    @discardableResult
    func openList(timeout: TimeInterval = 10) -> Bool {
        let button = app.element("workout.list")
        (button.exists ? button : exerciseName).tap()
        return list.waitForExistence(timeout: timeout)
    }

    /// Waits until the list is gone: a tap made while a sheet is still sliding away never reaches the app.
    @discardableResult
    func waitForListToClose(timeout: TimeInterval = 10) -> Bool {
        let isGone = list.waitForNonExistence(timeout: timeout)
        Thread.sleep(forTimeInterval: 0.3)
        return isGone
    }

    /// "Hide workout": from the screen if it has the button, else from the list.
    func hideWorkout() {
        if !hide.exists { openList() }
        hide.tap()
    }

    /// The button of the Undo message that can be tapped (the screen under a sheet has one of its own).
    var hittableUndo: XCUIElement? {
        app.buttons.matching(identifier: "undoToast.undo").allElementsBoundByIndex.first(where: \.isHittable)
    }

    /// The element on top: the old screen has "Hide workout" and "Change a set" of its own under the sheet.
    func front(_ identifier: String) -> XCUIElement {
        let all = app.descendants(matching: .any).matching(identifier: identifier)
        return all.allElementsBoundByIndex.first(where: \.isHittable) ?? all.firstMatch
    }

    /// The back button of a page of the list.
    var back: XCUIElement { app.navigationBars.buttons.element(boundBy: 0) }
}
