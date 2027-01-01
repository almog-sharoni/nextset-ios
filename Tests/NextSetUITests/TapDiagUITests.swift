import ObjectiveC
import XCTest

/// TEMPORARY diagnostic (branch diag/taps): the three places where a tap once opened nothing, many times
/// over, with the app's own log of the touches it received. It never fails: the log says what happened.
final class TapDiagUITests: XCTestCase {
    private static let rounds = 30
    private static let logPath = "/tmp/nextset-tapdiag.log"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: The three places

    @MainActor
    func testBodyWeighIn() throws {
        var launch = UITestLaunch(language: .english, data: .history, now: "2026-03-15T09:30:00Z")
        guard let app = start(&launch) else { return }
        XCTAssertTrue(app.openTab(.progress))
        let row = app.element("open.body")
        XCTAssertTrue(app.scrollUp(to: row))
        let open = centre(row)
        tap(open, in: app)
        let button = app.buttons["body.logWeight"].firstMatch
        guard require(button, in: app, "weigh in") else { return }
        Thread.sleep(forTimeInterval: 1)
        let target = centre(button)
        back(app)
        run("body", app: app, open: open, target: target, expect: app.element("logWeight.sheet")) {
            if app.element("logWeight.sheet").exists { app.buttons["sheet.close"].firstMatch.tap() }
            _ = app.element("logWeight.sheet").waitForNonExistence(timeout: 5)
            self.back(app)
            _ = row.waitForExistence(timeout: 5)
        }
    }

    @MainActor
    func testFirstExerciseRow() throws {
        var launch = UITestLaunch(language: .english, textSize: .accessibilityXXXL, data: .history, now: "2026-03-15T09:30:00Z")
        guard let app = start(&launch) else { return }
        XCTAssertTrue(app.openTab(.progress))
        let row = app.element("progress.allExercises")
        XCTAssertTrue(app.scrollUp(to: row, maxSwipes: 12))
        Thread.sleep(forTimeInterval: 1)
        let open = centre(row)
        tap(open, in: app)
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
        guard require(first, in: app, "exercise row") else { return }
        Thread.sleep(forTimeInterval: 1)
        let target = centre(first)
        back(app)
        let detail = app.element("screen.exerciseDetail")
        run("exercise row", app: app, open: open, target: target, expect: detail) {
            if detail.exists {
                self.back(app)
                _ = detail.waitForNonExistence(timeout: 5)
            }
            self.back(app)
            _ = row.waitForExistence(timeout: 5)
        }
    }

    @MainActor
    func testSwapAfterTheList() throws {
        var launch = UITestLaunch(language: .english, data: .openWorkout, now: "2026-03-15T09:30:00Z")
        launch.extraArguments = ["-uiTestingSeedHistory"]
        guard let app = start(&launch, ready: "workout.main") else { return }
        Thread.sleep(forTimeInterval: 1)
        let list = app.buttons["workout.list"].firstMatch
        let swap = app.buttons["workout.swap"].firstMatch
        let target = centre(swap)
        list.tap()
        let row = app.element("workout.exercise.3")
        guard require(row, in: app, "all exercises") else { return }
        Thread.sleep(forTimeInterval: 1)
        let open = centre(row)
        tap(open, in: app)
        _ = row.waitForNonExistence(timeout: 5)
        let candidate = app.element("swap.1")
        run("swap", app: app, open: open, target: target, expect: candidate, before: {
            list.tap()
            _ = row.waitForExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 0.3)
        }, after: {
            if candidate.exists { app.buttons["sheet.close"].firstMatch.tap() }
            _ = candidate.waitForNonExistence(timeout: 5)
        })
    }

    /// The steps of the test in which "Swap" did nothing twice: leave one out, undo, go to another, Swap.
    @MainActor
    func testSwapAfterLeaveOutAndUndo() throws {
        var launch = UITestLaunch(language: .english, data: .openWorkout, now: "2026-03-15T09:30:00Z")
        launch.extraArguments = ["-uiTestingSeedHistory", "-uiTestingLongUndo"]
        guard let app = start(&launch, ready: "workout.main") else { return }
        Thread.sleep(forTimeInterval: 1)
        let list = app.buttons["workout.list"].firstMatch
        let candidate = app.element("swap.1")
        var lost: [String] = []
        for round in 1...24 {
            let mark = logSize()
            list.tap()
            guard require(app.element("workout.exercise.3"), in: app, "all exercises") else { return }
            app.element("workout.exercise.2").swipeLeft()
            let leaveOut = app.buttons["Leave out"].firstMatch
            if leaveOut.waitForExistence(timeout: 3) { leaveOut.tap() }
            _ = app.element("workout.exercise.7").waitForNonExistence(timeout: 5)
            let undo = app.buttons.matching(identifier: "undoToast.undo")
            _ = undo.firstMatch.waitForExistence(timeout: 10)
            undo.allElementsBoundByIndex.first { $0.isHittable }?.tap()
            _ = app.element("workout.exercise.7").waitForExistence(timeout: 5)
            app.element("workout.exercise.3").tap()
            app.buttons["workout.swap"].firstMatch.tap()
            if !candidate.waitForExistence(timeout: 8) {
                lost.append("round \(round)")
                print("TAPDIAG LOST swap after undo round \(round)\n\(log(from: mark))TAPDIAG end of round \(round)")
                attachReducedScreenshot(named: "tapdiag-swap-undo-\(lost.count)")
                app.buttons["workout.swap"].firstMatch.tap()
                print("TAPDIAG round \(round): a later tap \(candidate.waitForExistence(timeout: 6) ? "opens it" : "does not open it either")")
            }
            if candidate.exists { app.buttons["sheet.close"].firstMatch.tap() }
            _ = candidate.waitForNonExistence(timeout: 5)
        }
        finish("swap after undo", lost: lost, of: 24)
    }

    /// The first weigh-in after a launch: the first push of the screen and the first sheet.
    @MainActor
    func testBodyFirstWeighInAfterLaunch() throws {
        var lost: [String] = []
        for round in 1...15 {
            var launch = UITestLaunch(language: .english, data: .history, now: "2026-03-15T09:30:00Z")
            guard let app = start(&launch) else { return }
            XCTAssertTrue(app.openTab(.progress))
            let row = app.element("open.body")
            XCTAssertTrue(app.scrollUp(to: row))
            row.tap()
            let button = app.buttons["body.logWeight"].firstMatch
            guard require(button, in: app, "weigh in") else { return }
            button.tap()
            let sheet = app.element("logWeight.sheet")
            if !sheet.waitForExistence(timeout: 10) {
                lost.append("round \(round)")
                print("TAPDIAG LOST first weigh-in round \(round)\n\(log(from: 0))TAPDIAG end of round \(round)")
                button.tap()
                print("TAPDIAG round \(round): a later tap \(sheet.waitForExistence(timeout: 6) ? "opens it" : "does not open it either")")
            }
            if round == 15 { finish("first weigh-in", lost: lost, of: 15) }
        }
        print("TAPDIAG SUMMARY first weigh-in (all rounds): lost \(lost.count) of 15")
    }

    // MARK: Rounds

    /// Both taps in one synthesized event, a fixed time apart: the second one reaches the app while the
    /// screen is still moving, which the ordinary `tap()` never does.
    @MainActor
    private func run(
        _ name: String, app: XCUIApplication, open: CGPoint, target: CGPoint, expect: XCUIElement,
        before: () -> Void = {}, after: () -> Void
    ) {
        let delays = [0.06, 0.15, 0.25, 0.35, 0.45, 0.55, 0.7, 0.9]
        var lost: [String] = []
        for round in 1...(3 * delays.count) {
            before()
            let delay = delays[(round - 1) % delays.count]
            let label = "\(name) timed round \(round) delay \(delay)"
            let mark = logSize()
            print("TAPDIAG \(label)")
            XCTAssertTrue(TwoTaps.send(open, target, after: delay), "the synthesized event")
            if !expect.waitForExistence(timeout: 6) {
                lost.append(label)
                print("TAPDIAG LOST \(label)\n\(log(from: mark))TAPDIAG end of \(label)")
                tap(target, in: app)
                let recovered = expect.waitForExistence(timeout: 6)
                print("TAPDIAG \(label): a later tap \(recovered ? "opens it" : "does not open it either")")
            }
            after()
        }
        finish(name, lost: lost, of: 3 * delays.count)
    }

    @MainActor
    private func finish(_ name: String, lost: [String], of count: Int) {
        print("TAPDIAG SUMMARY \(name): lost \(lost.count) of \(count): \(lost.joined(separator: "; "))")
        print("TAPDIAG app log \(name)\n\(log(from: 0))TAPDIAG end of app log")
    }

    // MARK: Helpers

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
    private func centre(_ element: XCUIElement) -> CGPoint {
        let frame = element.frame
        print("TAPDIAG \(element.identifier) at \(frame)")
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    @MainActor
    private func tap(_ point: CGPoint, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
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

/// Two taps in one synthesized event with a fixed time between them (private XCTest classes; only here).
@MainActor
private enum TwoTaps {
    static func send(_ first: CGPoint, _ second: CGPoint, after delay: Double) -> Bool {
        guard let recordType = NSClassFromString("XCSynthesizedEventRecord"),
              let pathType = NSClassFromString("XCPointerEventPath"),
              let record = allocate(recordType),
              let named = method(recordType, "initWithName:") else { return missing("the record") }
        typealias Name = @convention(c) (AnyObject, Selector, NSString) -> Unmanaged<AnyObject>
        let event = unsafeBitCast(named.0, to: Name.self)(record, named.1, "two taps").takeUnretainedValue()
        guard let add = method(recordType, "addPointerEventPath:"),
              let synthesize = method(recordType, "synthesizeWithError:") else { return missing("the record's methods") }
        for (point, start) in [(first, 0.0), (second, delay)] {
            guard let raw = allocate(pathType), let begin = method(pathType, "initForTouchAtPoint:offset:"),
                  let lift = method(pathType, "liftUpAtOffset:") else { return missing("the path") }
            typealias Begin = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<AnyObject>
            typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
            typealias Add = @convention(c) (AnyObject, Selector, AnyObject) -> Void
            let path = unsafeBitCast(begin.0, to: Begin.self)(raw, begin.1, point, start).takeUnretainedValue()
            unsafeBitCast(lift.0, to: Lift.self)(path, lift.1, start + 0.05)
            unsafeBitCast(add.0, to: Add.self)(event, add.1, path)
        }
        typealias Synthesize = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer?) -> Bool
        return unsafeBitCast(synthesize.0, to: Synthesize.self)(event, synthesize.1, nil)
    }

    private static func allocate(_ type: AnyClass) -> AnyObject? {
        (type as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue()
    }

    private static func method(_ type: AnyClass, _ name: String) -> (IMP, Selector)? {
        let selector = NSSelectorFromString(name)
        return class_getInstanceMethod(type, selector).map { (method_getImplementation($0), selector) }
    }

    private static func missing(_ what: String) -> Bool {
        print("TAPDIAG cannot synthesize: \(what)")
        return false
    }
}
