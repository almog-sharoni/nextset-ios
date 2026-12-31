import XCTest

/// The app shell: the open workout cover and its mini bar, the store error screen and the Undo toast.
final class ShellUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// An open workout is brought back at launch, can be put aside, has a bar above the tabs of Plan
    /// and Progress (not on Today), and comes back with one tap.
    @MainActor
    func testOpenWorkoutIsRestoredMinimisedAndReopened() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .openWorkout))
        guard require(app.element("screen.workout"), in: app, "open workout at launch", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.staticTexts["Upper A"].firstMatch.exists, "The cover shows the workout's name")

        let minimise = app.buttons["workout.minimise"].firstMatch
        guard require(minimise, in: app, "minimise button") else { return }
        XCTAssertEqual(minimise.label, "Put the workout aside")
        minimise.tap()

        // Today goes on with its own main button; the bar stands on the other two tabs.
        let miniBar = app.buttons["workout.miniBar"].firstMatch
        guard require(app.element("screen.today"), in: app, "Today after minimising") else { return }
        XCTAssertFalse(miniBar.exists, "No bar on Today")
        XCTAssertTrue(app.openTab(.plan))
        guard require(miniBar, in: app, "mini bar on Plan") else { return }
        XCTAssertTrue(app.tabBars.firstMatch.exists)
        XCTAssertTrue(miniBar.label.contains("Upper A"), "The mini bar names the workout: \(miniBar.label)")
        XCTAssertGreaterThanOrEqual(miniBar.frame.height, 44)
        XCTAssertEqual(app.probe()["openWorkouts"], "1", "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["workouts"], "1")

        attachReducedScreenshot(named: "shell-mini-bar-en")

        // The bar stays on Progress and on the screens below it.
        XCTAssertTrue(app.openScreen(.history))
        XCTAssertTrue(miniBar.exists, "The bar is shown on Progress too")

        miniBar.tap()
        guard require(app.element("screen.workout"), in: app, "workout after tapping the mini bar") else { return }

        // Minimised, closed and opened again with the same data: the workout comes back in front.
        let relaunched = launchApp(UITestLaunch(language: .english, data: .openWorkout, keepsData: true))
        guard require(relaunched.element("screen.workout"), in: relaunched, "open workout after a relaunch", timeout: Self.launchTimeout) else { return }
        relaunched.buttons["workout.minimise"].firstMatch.tap()
        XCTAssertTrue(relaunched.openTab(.progress))
        guard require(relaunched.buttons["workout.miniBar"].firstMatch, in: relaunched, "mini bar after a relaunch") else { return }
        XCTAssertEqual(relaunched.probe()["workouts"], "1", "A relaunch does not start a second workout")
    }

    /// Without an open workout there is no cover and no mini bar.
    @MainActor
    func testNoMiniBarWithoutAnOpenWorkout() throws {
        let app = launchApp(language: .english)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(app.probe()["openWorkouts"], "0")
        XCTAssertFalse(app.element("screen.workout").exists)
        XCTAssertFalse(app.buttons["workout.miniBar"].firstMatch.exists)
    }

    /// `-uiTestingSeedHistory` gives a launch the synthetic history of `TestFixtures`: six weeks of
    /// finished workouts and body measurements, no open workout. Feature tests that need history
    /// start like this one.
    @MainActor
    func testSeededHistoryLaunch() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .history))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        let probe = app.probe()
        XCTAssertEqual(probe["workouts"], "24", "probe: \(probe)")
        XCTAssertEqual(probe["openWorkouts"], "0")
        XCTAssertEqual(probe["measurements"], "22", "21 body weights and one waist value")
        XCTAssertEqual(probe["plans"], "1")
        XCTAssertEqual(probe["activePlans"], "1")
        XCTAssertEqual(probe["planDays"], "4")
        XCTAssertFalse(app.element("screen.workout").exists)
        XCTAssertFalse(app.buttons["workout.miniBar"].firstMatch.exists)
    }

    /// A store that cannot be opened shows the error screen, not a crash and not the tabs.
    @MainActor
    func testStoreFailureShowsTheErrorScreen() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .storeFailure))
        guard require(app.element("screen.storeError"), in: app, "store error screen", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(app.element("screen.storeError").label, "Your training log won’t open right now")
        XCTAssertTrue(app.staticTexts["Nothing was deleted. Your workouts are still on this iPhone."].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists, "The app does not continue with an empty store")
        XCTAssertFalse(app.element("onboarding.welcome").exists)

        attachScreenshot(named: "store-error-en")
        let retry = app.buttons["storeError.retry"].firstMatch
        XCTAssertTrue(retry.exists)
        XCTAssertEqual(retry.label, "Try again")
        retry.tap()
        XCTAssertTrue(app.element("screen.storeError").waitForExistence(timeout: 5), "Still failing: the screen stays")
        XCTAssertEqual(app.state, .runningForeground)
    }

    /// The Undo toast appears above the tab bar after a real delete in the store, puts the deleted
    /// record back once, and goes away by itself. The button of the seam gallery logs a body weight and deletes
    /// it through `BodyStore` with the app's `UndoService`.
    @MainActor
    func testUndoToast() throws {
        let app = launchApp(UITestLaunch(language: .english, showsGallery: true))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openScreen(.seams), "The seam gallery opens")

        let show = app.buttons["seams.deleteWeighIn"].firstMatch
        guard require(show, in: app, "delete button in the gallery") else { return }
        XCTAssertTrue(app.scrollUp(to: show), "The delete button can be reached")
        XCTAssertFalse(app.element("undoToast.message").exists)
        XCTAssertTrue(app.staticTexts["measurements=0"].exists, "The store starts without measurements")
        show.tap()

        let message = app.element("undoToast.message")
        let undo = app.buttons["undoToast.undo"].firstMatch
        guard require(message, in: app, "undo toast") else { return }
        XCTAssertEqual(message.label, "Weigh-in deleted")
        XCTAssertTrue(app.staticTexts["measurements=0"].exists, "The measurement is deleted")
        XCTAssertEqual(undo.label, "Undo")
        XCTAssertTrue(undo.isHittable, "Undo can be tapped")
        XCTAssertGreaterThanOrEqual(undo.frame.height, 44)
        XCTAssertGreaterThanOrEqual(undo.frame.width, 44)
        XCTAssertLessThan(undo.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "The toast is above the tab bar")
        attachScreenshot(named: "undo-toast-en")

        undo.tap()
        XCTAssertTrue(app.staticTexts["measurements=1"].waitForExistence(timeout: 5), "Undo put the measurement back")
        XCTAssertTrue(waitForDisappearance(of: message, timeout: 3), "The toast leaves after Undo")

        // Left alone, the toast goes away after about six seconds and nothing comes back.
        XCTAssertTrue(app.scrollUp(to: show))
        show.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertTrue(message.exists, "The toast stays for a while")
        XCTAssertTrue(waitForDisappearance(of: message, timeout: 12), "The toast goes away by itself")
        XCTAssertTrue(app.staticTexts["measurements=1"].exists, "Nothing is undone when the toast times out")
    }

    /// Waits until an element is gone.
    @MainActor
    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [gone], timeout: timeout) == .completed
    }
}
