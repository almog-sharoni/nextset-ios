import XCTest

/// The parts of the design system on the debug-only gallery (`-uiTestingDesign <page>`): pictures to compare with the
/// drawings, and the parts whose behaviour was in doubt. Everything on these screens is invented sample data.
final class DesignGalleryUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = true }

    private static let pages = [
        "today", "workout", "rest", "stages", "circles", "buttons", "plates", "numbers", "chips", "steppers", "week", "rows", "bodyMap", "hints", "sheet",
        "colors", "type",
    ]

    @MainActor
    private func open(_ page: String, _ launch: UITestLaunch = UITestLaunch()) -> XCUIApplication? {
        var launch = launch
        launch.extraArguments += ["-uiTestingDesign", page]
        let app = launchApp(launch)
        guard require(app.element("design.page"), in: app, "gallery page \(page)", timeout: Self.launchTimeout) else { return nil }
        return app
    }

    @MainActor
    private func shoot(_ pages: [String], _ launch: UITestLaunch) {
        for page in pages {
            guard open(page, launch) != nil else { continue }
            // Pictures are made away from the main thread: give them a moment.
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
            attachReducedScreenshot(named: "design-\(launch.tag)-\(page)", scale: 2)
        }
    }

    @MainActor
    func testEnglishLight() { shoot(Self.pages + ["contrast"], UITestLaunch(language: .english, appearance: .light)) }

    @MainActor
    func testHebrewDark() { shoot(Self.pages + ["contrast"], UITestLaunch(language: .hebrew, appearance: .dark)) }

    @MainActor
    func testLargestText() {
        shoot(["buttons", "plates", "numbers", "chips", "steppers", "week", "rows", "hints", "type"],
              UITestLaunch(language: .english, appearance: .light, textSize: .accessibilityXXXL))
    }

    /// One list with a tap, a swipe to delete and hold-to-move, without handles.
    @MainActor
    func testTapSwipeAndHoldToMoveInOneList() {
        guard let app = open("list") else { return }
        let order = app.element("design.order"), tapped = app.element("design.tapped")
        XCTAssertEqual(order.label, "order=Ch,Se,Wi,Se,Ca")
        app.element("design.row.Wide Grip Lat Pulldown").tap()
        XCTAssertEqual(tapped.label, "tapped=Wide Grip Lat Pulldown")

        let first = app.element("design.row.Chest Press Machine"), last = app.element("design.row.Cable Curl")
        first.press(forDuration: 1.0, thenDragTo: last, withVelocity: .slow, thenHoldForDuration: 0.5)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        attachReducedScreenshot(named: "design-list-moved")
        XCTAssertNotEqual(order.label, "order=Ch,Se,Wi,Se,Ca", "Holding and dragging moves a row")
        XCTAssertEqual(tapped.label, "tapped=Wide Grip Lat Pulldown", "Holding is not a tap")

        app.element("design.row.Wide Grip Lat Pulldown").swipeLeft()
        attachReducedScreenshot(named: "design-list-swiped")
        let delete = app.buttons["Delete"].firstMatch
        guard require(delete, in: app, "Delete behind the swipe") else { return }
        delete.tap()
        XCTAssertTrue(app.element("design.row.Wide Grip Lat Pulldown").waitForNonExistence(timeout: 5))
    }

    /// The controls answer to taps, repeat while they are held, and are large enough.
    @MainActor
    func testControls() {
        guard let app = open("calls") else { return }
        let calls = app.element("design.calls"), weight = app.element("design.weight")
        app.element("design.plate").tap()
        for id in ["answer.0", "answer.4", "answer.skip"] {
            let answer = app.element(id)
            XCTAssertGreaterThanOrEqual(answer.frame.height, 44, id)
            XCTAssertGreaterThanOrEqual(answer.frame.width, 38, id)
            answer.tap()
        }
        XCTAssertEqual(calls.label, "calls=plate,answer0,answer4,skip")

        let number = app.element("setNumbers.weight")
        number.tap()
        XCTAssertTrue(calls.label.hasSuffix("type-weight"), calls.label)
        // The plus lies below the number, in the trailing half of the capsule; it is hidden from VoiceOver.
        let plus = number.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 1)).withOffset(CGVector(dx: 0, dy: 40))
        plus.tap()
        XCTAssertEqual(weight.label, "weight=47.5", "One tap is one step")
        plus.press(forDuration: 1.5)
        let steps = (Double(weight.label.replacingOccurrences(of: "weight=", with: "")) ?? 0) - 47.5
        XCTAssertGreaterThanOrEqual(steps, 2.5 * 4, "Holding repeats: \(weight.label)")
        let settled = weight.label
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.6))
        XCTAssertEqual(weight.label, settled, "It stops with the finger")

        app.buttons["undoToast.undo"].firstMatch.tap()
        XCTAssertTrue(calls.label.hasSuffix("undo"), calls.label)
    }
}
