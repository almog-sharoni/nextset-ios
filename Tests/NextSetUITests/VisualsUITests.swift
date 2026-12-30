import XCTest

/// The exercise figures, thumbnails, badges and the muscle map, on the debug-only gallery (`-uiTestingVisuals`).
/// Everything on these screens is invented sample data.
final class VisualsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    private func open(_ page: String, _ launch: UITestLaunch = UITestLaunch(), motion: String? = nil) -> XCUIApplication? {
        var launch = launch
        launch.extraArguments += ["-uiTestingVisuals", page]
        if let motion { launch.extraArguments += ["-uiTestingFigureMotion", motion] }
        let app = launchApp(launch)
        guard require(app.element("visuals.title"), in: app, "gallery page \(page)", timeout: Self.launchTimeout) else { return nil }
        return app
    }

    /// Pictures are made away from the main thread: give them a moment.
    @MainActor
    private func settle(_ seconds: TimeInterval = 1.5) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }

    // MARK: Figures

    @MainActor
    func testFiguresInBothLanguagesAndAppearances() {
        for launch in [
            UITestLaunch(language: .english, appearance: .light), UITestLaunch(language: .english, appearance: .dark),
            UITestLaunch(language: .hebrew, appearance: .light), UITestLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL),
        ] {
            guard open("figures", launch) != nil else { return }
            settle()
            attachReducedScreenshot(named: "visuals-figures-\(launch.tag)")
        }
    }

    /// The picture Reduce Motion gives: still, with a play button. The switch itself cannot be set from a test; a test
    /// launch takes the same path, and the rule has a unit test.
    @MainActor
    func testStillFigurePlaysAndPausesByTap() {
        guard let app = open("figure/barbell-back-squat") else { return }
        let figure = app.element("exerciseFigure.barbell-back-squat")
        guard require(figure, in: app, "figure") else { return }
        settle()
        XCTAssertTrue(value(figure).hasSuffix("paused"), value(figure))
        XCTAssertEqual(figure.label, "Barbell Back Squat. Main muscles: Quads, Glutes. Also working: Hamstrings.")
        attachScreenshot(named: "visuals-figure-still")

        figure.tap()
        XCTAssertTrue(waitForValue(figure) { $0.hasSuffix("moving") }, value(figure))
        settle(0.6)
        attachReducedScreenshot(named: "visuals-figure-moving-1")
        settle(0.9)
        attachReducedScreenshot(named: "visuals-figure-moving-2")

        // The visible button.
        figure.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1)).withOffset(CGVector(dx: -22, dy: -22)).tap()
        XCTAssertTrue(waitForValue(figure) { $0.hasSuffix("paused") }, value(figure))
    }

    /// A drag to the left turns the figure the same way in a right-to-left layout.
    @MainActor
    func testDragTurnsTheSameWayInBothLanguages() {
        for (language, before, after) in [
            (UITestLanguage.english, "Seen from the front left", "Seen from the back left"),
            (.hebrew, "מבט מלפנים משמאל", "מבט מאחור משמאל"),
        ] {
            guard let app = open("figure/barbell-back-squat", UITestLaunch(language: language)) else { return }
            let figure = app.element("exerciseFigure.barbell-back-squat")
            guard require(figure, in: app, "figure") else { return }
            XCTAssertTrue(value(figure).hasPrefix(before), value(figure))
            let start = figure.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -210, dy: 6)))
            XCTAssertTrue(waitForValue(figure) { $0.hasPrefix(after) }, value(figure))
            settle()
            attachReducedScreenshot(named: "visuals-figure-turned-\(language.code)")
        }
    }

    @MainActor
    func testVerticalSwipeOnTheFigureScrolls() {
        guard let app = open("figure/barbell-back-squat", motion: "moving") else { return }
        let figure = app.element("exerciseFigure.barbell-back-squat")
        guard require(figure, in: app, "figure") else { return }
        let top = figure.frame.minY, angle = value(figure)
        let start = figure.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 8, dy: -160)))
        XCTAssertLessThan(figure.frame.minY, top - 60, "The page did not scroll")
        XCTAssertEqual(value(figure), angle)
    }

    // MARK: Lists

    @MainActor
    func testThumbnailsAndBadges() {
        for launch in [UITestLaunch(appearance: .light), UITestLaunch(language: .hebrew, appearance: .dark)] {
            for page in ["thumbnails", "badges", "contrast"] {
                guard open(page, launch) != nil else { return }
                settle(2.5)
                attachReducedScreenshot(named: "visuals-\(page)-\(launch.tag)", scale: 2)
            }
        }
    }

    // MARK: Map

    @MainActor
    func testMapSelectsAMuscleByTap() {
        for launch in [UITestLaunch(language: .english, appearance: .light), UITestLaunch(language: .hebrew, appearance: .dark)] {
            guard let app = open("map", launch) else { return }
            let map = app.element("bodyMap")
            guard require(map, in: app, "map") else { return }
            // The front view is on the side the language starts on; its chest is a quarter down.
            let width = (map.frame.width - 16) / 2
            let left = launch.language.isRightToLeft ? width + 16 : 0
            map.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: left + width * 0.4, dy: width * 0.52)).tap()
            let row = app.element("bodyMap.chest")
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            XCTAssertTrue(row.isSelected, "The tap on the chest selects its row")
            attachReducedScreenshot(named: "visuals-map-\(launch.tag)")
        }
    }

    @MainActor
    func testMapAndStripWithLargestTextAndWithoutSets() {
        let large = UITestLaunch(language: .hebrew, appearance: .light, textSize: .accessibilityXXXL)
        for (page, launch) in [
            ("emptyMap", UITestLaunch()), ("map", large), ("strip", UITestLaunch()),
            ("strip", UITestLaunch(language: .hebrew, appearance: .dark)), ("strip", large),
        ] {
            guard let app = open(page, launch) else { return }
            settle(0.5)
            attachReducedScreenshot(named: "visuals-\(page)-\(launch.tag)")
            if page == "map" {
                app.swipeUp()
                attachReducedScreenshot(named: "visuals-map-rows-\(launch.tag)")
            }
        }
    }

    // MARK: Helpers

    @MainActor
    private func value(_ element: XCUIElement) -> String {
        element.value as? String ?? ""
    }

    @MainActor
    private func waitForValue(_ element: XCUIElement, _ matches: (String) -> Bool) -> Bool {
        let end = Date(timeIntervalSinceNow: 5)
        while Date() < end {
            if matches(value(element)) { return true }
            settle(0.2)
        }
        return false
    }
}
