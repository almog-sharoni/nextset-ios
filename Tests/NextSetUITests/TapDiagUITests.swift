import XCTest

/// TEMPORARY diagnostic (branch diag/taps): the three places where a tap once opened nothing, many times
/// over, with the app's own log of the touches it received. It never fails: the log says what happened.
final class TapDiagUITests: XCTestCase {
    private static let logPath = "/tmp/nextset-tapdiag.log"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: With a main thread that stops again and again

    @MainActor
    func testStalledBody() throws {
        try stalled("body", data: .history) { app, round, lost in
            let row = app.element("open.body")
            let button = app.buttons["body.logWeight"].firstMatch
            guard self.checked(row, shows: button, in: app, "\(round) open.body", &lost) else { return }
            let sheet = app.element("logWeight.sheet")
            guard self.checked(button, shows: sheet, in: app, "\(round) weigh in", &lost) else { return }
            app.buttons["sheet.close"].firstMatch.tap()
            _ = sheet.waitForNonExistence(timeout: 8)
            self.back(app)
        }
    }

    @MainActor
    func testStalledExerciseRow() throws {
        try stalled("exercise row", data: .history) { app, round, lost in
            let row = app.element("progress.allExercises")
            let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
            guard self.checked(row, shows: first, in: app, "\(round) all exercises", &lost) else { return }
            let detail = app.element("screen.exerciseDetail")
            if self.checked(first, shows: detail, in: app, "\(round) first row", &lost) {
                self.back(app)
                _ = detail.waitForNonExistence(timeout: 8)
            }
            self.back(app)
        }
    }

    @MainActor
    func testStalledSwap() throws {
        try stalled("swap", data: .openWorkout) { app, round, lost in
            app.buttons["workout.list"].firstMatch.tap()
            let row = app.element("workout.exercise.3")
            guard row.waitForExistence(timeout: 15) else { return }
            row.tap()
            let candidate = app.element("swap.1")
            _ = self.checked(app.buttons["workout.swap"].firstMatch, shows: candidate, in: app, "\(round) swap", &lost)
            if candidate.exists { app.buttons["sheet.close"].firstMatch.tap() }
            _ = candidate.waitForNonExistence(timeout: 8)
        }
    }

    @MainActor
    private func stalled(
        _ name: String, data: UITestLaunch.Data, round body: (XCUIApplication, String, inout [String]) -> Void
    ) throws {
        continueAfterFailure = true
        var launch = UITestLaunch(language: .english, data: data, now: "2026-03-15T09:30:00Z")
        launch.extraArguments = ["-uiTestingStall"]
        if data == .openWorkout { launch.extraArguments.append("-uiTestingSeedHistory") }
        guard let app = start(&launch, ready: data == .openWorkout ? "workout.main" : nil) else { return }
        if data == .history {
            XCTAssertTrue(app.openTab(.progress))
            XCTAssertTrue(app.scrollUp(to: app.element("progress.allExercises")))
        }
        var lost: [String] = []
        for round in 1...30 {
            body(app, "stalled \(round)", &lost)
        }
        finish(name, lost: lost, of: 30)
    }

    /// Taps `element` once and waits for `result`. A miss is reported with everything the app saw since,
    /// and with what a second tap does.
    @MainActor
    private func checked(
        _ element: XCUIElement, shows result: XCUIElement, in app: XCUIApplication, _ label: String, _ lost: inout [String]
    ) -> Bool {
        guard element.waitForExistence(timeout: 30) else {
            print("TAPDIAG \(label): nothing to tap")
            return false
        }
        let mark = logSize()
        print("TAPDIAG tap \(label)")
        element.tap()
        if result.waitForExistence(timeout: 12) { return true }
        lost.append(label)
        print("TAPDIAG LOST \(label)\n\(log(from: mark))TAPDIAG end of \(label)")
        attachReducedScreenshot(named: "tapdiag-\(label.replacingOccurrences(of: " ", with: "-"))")
        if element.exists, element.isHittable { element.tap() }
        let recovered = result.waitForExistence(timeout: 12)
        print("TAPDIAG \(label): a later tap \(recovered ? "opens it" : "does not open it either")\n\(log(from: mark))TAPDIAG end of \(label) with the later tap")
        return recovered
    }

    // MARK: Helpers

    @MainActor
    private func finish(_ name: String, lost: [String], of count: Int) {
        print("TAPDIAG SUMMARY \(name): lost \(lost.count) of \(count): \(lost.joined(separator: "; "))")
        print("TAPDIAG app log \(name)\n\(log(from: 0))TAPDIAG end of app log")
    }

    @MainActor
    private func start(_ launch: inout UITestLaunch, ready: String? = nil) -> XCUIApplication? {
        try? FileManager.default.removeItem(atPath: Self.logPath)
        launch.extraArguments += ["-uiTestingTapLog", Self.logPath]
        let app = launchApp(launch)
        let first = ready.map { app.buttons[$0].firstMatch } ?? app.tabBars.firstMatch
        guard require(first, in: app, "first screen", timeout: Self.launchTimeout) else { return nil }
        print("TAPDIAG app log is \(logSize()) bytes after the launch")
        return app
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        let button = app.navigationBars.buttons["BackButton"].firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
    }

    private func logSize() -> Int {
        (try? Data(contentsOf: URL(fileURLWithPath: Self.logPath)))?.count ?? 0
    }

    private func log(from offset: Int) -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: Self.logPath)) else { return "(no app log)\n" }
        return String(decoding: data.dropFirst(offset), as: UTF8.self)
    }
}
