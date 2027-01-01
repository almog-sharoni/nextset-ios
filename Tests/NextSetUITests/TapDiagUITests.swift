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

    // MARK: Rounds

    /// Thirty rounds as the tests tap (after the app is idle), thirty without that wait: the second tap
    /// comes 0 to 0.6 s after the first, while the screen is still moving.
    @MainActor
    private func run(
        _ name: String, app: XCUIApplication, open: CGPoint, target: CGPoint, expect: XCUIElement,
        before: () -> Void = {}, after: () -> Void
    ) {
        var lost: [String] = []
        for hurried in [false, true] {
            if hurried { Quiescence.install() }
            for round in 1...Self.rounds {
                before()
                let delay = hurried ? Double(round % 7) * 0.1 : 0
                let label = "\(name) \(hurried ? "hurried" : "idle") round \(round) delay \(delay)"
                let mark = logSize()
                Quiescence.isOff = hurried
                tap(open, in: app)
                if delay > 0 { Thread.sleep(forTimeInterval: delay) }
                print("TAPDIAG \(label): second tap")
                tap(target, in: app)
                Quiescence.isOff = false
                if !expect.waitForExistence(timeout: 6) {
                    lost.append(label)
                    print("TAPDIAG LOST \(label)\n\(log(from: mark))TAPDIAG end of \(label)")
                    if lost.count <= 3 { attachReducedScreenshot(named: "tapdiag-\(name.replacingOccurrences(of: " ", with: "-"))-\(lost.count)") }
                    tap(target, in: app)
                    let recovered = expect.waitForExistence(timeout: 6)
                    print("TAPDIAG \(label): a later tap \(recovered ? "opens it" : "does not open it either")")
                }
                after()
            }
        }
        print("TAPDIAG SUMMARY \(name): lost \(lost.count) of \(2 * Self.rounds): \(lost.joined(separator: "; "))")
        let all = log(from: 0)
        print("TAPDIAG app log \(name)\n\(all)TAPDIAG end of app log")
        let attachment = XCTAttachment(string: all)
        attachment.name = "tapdiag-\(name.replacingOccurrences(of: " ", with: "-")).txt"
        attachment.lifetime = .keepAlways
        add(attachment)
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

/// Switches XCTest's "wait for the app to idle" off while `isOff` is set (private selectors; only here).
@MainActor
private enum Quiescence {
    static var isOff = false
    private static var installed = false

    static func install() {
        guard !installed, let type = NSClassFromString("XCUIApplicationProcess") else { return }
        installed = true
        var found: [String] = []

        let one = NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:")
        if let method = class_getInstanceMethod(type, one) {
            typealias Function = @convention(c) (AnyObject, Selector, Bool) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Function.self)
            let block: @convention(block) (AnyObject, Bool) -> Void = { object, animations in
                if !MainActor.assumeIsolated({ Quiescence.isOff }) { original(object, one, animations) }
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
            found.append(NSStringFromSelector(one))
        }

        let two = NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:isPreEvent:")
        if let method = class_getInstanceMethod(type, two) {
            typealias Function = @convention(c) (AnyObject, Selector, Bool, Bool) -> Void
            let original = unsafeBitCast(method_getImplementation(method), to: Function.self)
            let block: @convention(block) (AnyObject, Bool, Bool) -> Void = { object, animations, before in
                if !MainActor.assumeIsolated({ Quiescence.isOff }) { original(object, two, animations, before) }
            }
            method_setImplementation(method, imp_implementationWithBlock(block))
            found.append(NSStringFromSelector(two))
        }
        print("TAPDIAG idle wait can be switched off through: \(found)")
    }
}
