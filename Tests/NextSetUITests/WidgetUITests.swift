import XCTest

/// Pictures of the widgets, drawn by the app's gallery (`-uiTestingWidgets`, `WidgetGallery`): the system's widgets
/// cannot be put on the Home Screen of a test.
final class WidgetUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    private func picture(
        _ page: String, _ language: UITestLanguage = .english, appearance: UITestAppearance? = nil,
        textSize: UITestLaunch.TextSize? = nil, data: UITestLaunch.Data = .examplePlan
    ) {
        var launch = UITestLaunch(language: language, appearance: appearance, textSize: textSize, data: data)
        launch.now = data == .history ? "2026-03-15T09:41:00Z" : nil
        launch.extraArguments = ["-uiTestingWidgets", page]
        let app = launchApp(launch)
        guard require(app.element("widgetGallery"), in: app, "widget gallery", timeout: Self.launchTimeout) else { return }
        // The persons are drawn before the first tile appears; give the screen a moment to settle.
        _ = app.wait(for: .runningForeground, timeout: 2)
        sleep(2)
        attachScreenshot(named: "widgets-\(page)-\(launch.tag)")
        app.terminate()
    }

    @MainActor
    func testTodayWidgets() {
        picture("small")
        picture("medium")
        picture("medium2")
    }

    @MainActor
    func testWeekAndLockScreen() {
        picture("week")
        picture("weekMedium")
        picture("lock")
    }

    @MainActor
    func testDark() {
        picture("small", appearance: .dark)
        picture("medium", appearance: .dark)
        picture("weekMedium", appearance: .dark)
    }

    @MainActor
    func testHebrew() {
        picture("small", .hebrew)
        picture("medium", .hebrew, appearance: .dark)
        picture("medium2", .hebrew)
        picture("week", .hebrew)
        picture("weekMedium", .hebrew)
        picture("lock", .hebrew)
    }

    @MainActor
    func testTintedLargestTextAndSmallestSizes() {
        picture("small-tinted")
        picture("medium-tinted")
        picture("weekMedium-tinted")
        picture("small", textSize: .accessibilityXXXL)
        picture("medium", .hebrew, textSize: .accessibilityXXXL)
        picture("week", textSize: .accessibilityXXXL)
        picture("weekMedium", textSize: .accessibilityXXXL)
        picture("tight")
        picture("tight", .hebrew)
    }

    @MainActor
    func testWhatTheStoreHolds() {
        picture("live", data: .history)
        picture("live", .hebrew, data: .openWorkout)
    }
}
