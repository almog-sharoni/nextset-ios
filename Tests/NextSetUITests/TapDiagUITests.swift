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

    /// Four taps right after a launch, when the simulator is at its slowest: Weight, Weigh in, All
    /// exercises, the first exercise. Every miss is printed with the app's log.
    @MainActor
    func testColdTaps() throws {
        continueAfterFailure = true
        var lost: [String] = []
        for round in 1...30 {
            var launch = UITestLaunch(language: .english, data: .history, now: "2026-03-15T09:30:00Z")
            guard let app = start(&launch) else { return }
            XCTAssertTrue(app.openTab(.progress))
            let row = app.element("open.body")
            XCTAssertTrue(app.scrollUp(to: row))
            let button = app.buttons["body.logWeight"].firstMatch
            guard checked(row, shows: button, in: app, "cold \(round) open.body", &lost) else { continue }
            let sheet = app.element("logWeight.sheet")
            guard checked(button, shows: sheet, in: app, "cold \(round) weigh in", &lost) else { continue }
            app.buttons["sheet.close"].firstMatch.tap()
            _ = sheet.waitForNonExistence(timeout: 8)
            back(app)
            let all = app.element("progress.allExercises")
            XCTAssertTrue(app.scrollUp(to: all))
            let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.exercise.'")).firstMatch
            guard checked(all, shows: first, in: app, "cold \(round) all exercises", &lost) else { continue }
            _ = checked(first, shows: app.element("screen.exerciseDetail"), in: app, "cold \(round) first row", &lost)
        }
        print("TAPDIAG SUMMARY cold taps: lost \(lost.count): \(lost.joined(separator: "; "))")
    }

    /// The steps in which "Swap" did nothing, each time in a fresh launch.
    @MainActor
    func testColdSwap() throws {
        continueAfterFailure = true
        var lost: [String] = []
        for round in 1...15 {
            var launch = UITestLaunch(language: .english, data: .openWorkout, now: "2026-03-15T09:30:00Z")
            launch.extraArguments = ["-uiTestingSeedHistory", "-uiTestingLongUndo"]
            guard let app = start(&launch, ready: "workout.main") else { return }
            app.buttons["workout.main"].firstMatch.tap()
            _ = app.element("workout.question").waitForExistence(timeout: 5)
            app.buttons["workout.list"].firstMatch.tap()
            guard app.element("workout.exercise.3").waitForExistence(timeout: 30) else { print("TAPDIAG cold swap \(round): no list"); continue }
            app.element("workout.exercise.2").swipeLeft()
            let leaveOut = app.buttons["Leave out"].firstMatch
            if leaveOut.waitForExistence(timeout: 3) { leaveOut.tap() }
            _ = app.element("workout.exercise.7").waitForNonExistence(timeout: 5)
            let undo = app.buttons.matching(identifier: "undoToast.undo")
            _ = undo.firstMatch.waitForExistence(timeout: 15)
            undo.allElementsBoundByIndex.first { $0.isHittable }?.tap()
            _ = app.element("workout.exercise.7").waitForExistence(timeout: 5)
            app.element("workout.exercise.3").tap()
            _ = checked(app.buttons["workout.swap"].firstMatch, shows: app.element("swap.1"), in: app, "cold swap \(round)", &lost)
        }
        print("TAPDIAG SUMMARY cold swap: lost \(lost.count): \(lost.joined(separator: "; "))")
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

    // MARK: Rounds

    /// Two synthesized events without XCTest's own waits: the second one reaches the app while the
    /// screen is still moving, which the ordinary `tap()` never does.
    @MainActor
    private func run(
        _ name: String, app: XCUIApplication, open: CGPoint, target: CGPoint, expect: XCUIElement,
        before: () -> Void = {}, after: () -> Void
    ) {
        let delays = [0.0, 0.1, 0.2, 0.3, 0.45]
        var lost: [String] = []
        for round in 1...(3 * delays.count) {
            before()
            let delay = delays[(round - 1) % delays.count]
            let label = "\(name) timed round \(round) delay \(delay)"
            let mark = logSize()
            print("TAPDIAG \(label)")
            XCTAssertTrue(SingleTap.send(open), "the first event")
            Thread.sleep(forTimeInterval: delay)
            XCTAssertTrue(SingleTap.send(target), "the second event")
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

/// One synthesized tap, without XCTest's waits before and after (private XCTest classes; only here).
@MainActor
private enum SingleTap {
    static func send(_ point: CGPoint) -> Bool {
        guard let recordType = NSClassFromString("XCSynthesizedEventRecord"),
              let pathType = NSClassFromString("XCPointerEventPath"),
              let record = allocate(recordType),
              let named = method(recordType, "initWithName:") else { return missing("the record") }
        typealias Name = @convention(c) (AnyObject, Selector, NSString) -> Unmanaged<AnyObject>
        let event = unsafeBitCast(named.0, to: Name.self)(record, named.1, "tap").takeUnretainedValue()
        guard let add = method(recordType, "addPointerEventPath:"),
              let synthesize = method(recordType, "synthesizeWithError:") else { return missing("the record's methods") }
        for start in [0.0] {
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
