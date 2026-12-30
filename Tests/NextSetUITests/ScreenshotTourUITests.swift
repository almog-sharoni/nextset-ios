import XCTest

/// Walks through every screen that exists and saves a reduced screenshot of each: English and Hebrew,
/// light and dark, and once (in English) at the largest accessibility text size.
///
/// The screenshots are named `tour-<language>-<appearance>[-ax]-<number>-<screen>` and are exported by
/// CI (`scripts/ci-screenshots.sh <branch>` downloads them). The tour asserts only that each screen
/// appears; the screenshots are for people to look at.
///
/// A feature that adds a screen adds a step here.
final class ScreenshotTourUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    @MainActor
    func testTourEnglishLight() throws {
        try tour(UITestLaunch(language: .english, appearance: .light))
    }

    @MainActor
    func testTourEnglishDark() throws {
        try tour(UITestLaunch(language: .english, appearance: .dark))
    }

    @MainActor
    func testTourHebrewLight() throws {
        try tour(UITestLaunch(language: .hebrew, appearance: .light))
    }

    @MainActor
    func testTourHebrewDark() throws {
        try tour(UITestLaunch(language: .hebrew, appearance: .dark))
    }

    @MainActor
    func testTourEnglishLargestText() throws {
        try tour(UITestLaunch(language: .english, appearance: .light, textSize: .accessibilityXXXL))
    }

    // MARK: The tour

    /// Numbers the screenshots of one tour.
    @MainActor
    private final class Album {
        let prefix: String
        private var count = 0

        init(prefix: String) {
            self.prefix = prefix
        }

        func nextName(_ screen: String) -> String {
            count += 1
            let number = count < 10 ? "0\(count)" : "\(count)"
            return "\(prefix)-\(number)-\(screen)"
        }
    }

    @MainActor
    private func shoot(_ screen: String, into album: Album) {
        attachReducedScreenshot(named: album.nextName(screen))
    }

    @MainActor
    private func tour(_ base: UITestLaunch) throws {
        let album = Album(prefix: "tour-\(base.tag)")
        let isLargeText = base.textSize != nil

        // 1. First launch: the onboarding, then every tab and every other screen.
        var first = base
        first.data = .onboarding
        let app = launchApp(first)
        guard require(app.element("onboarding.welcome"), in: app, "onboarding welcome", timeout: Self.launchTimeout) else { return }
        shoot("onboarding-welcome", into: album)
        if isLargeText {
            app.swipeUp()
            shoot("onboarding-welcome-end", into: album)
        }
        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.plan"), in: app, "onboarding plan") else { return }
        shoot("onboarding-plan", into: album)
        app.buttons["onboarding.continue"].tap()
        guard require(app.element("onboarding.units"), in: app, "onboarding units") else { return }
        shoot("onboarding-units", into: album)
        app.buttons["onboarding.done"].tap()
        guard require(app.tabBars.firstMatch, in: app, "tabs after the onboarding") else { return }

        for tab in UITestTab.allCases {
            XCTAssertTrue(app.openTab(tab), "Tab \(tab) opens")
            shoot("tab-\(tab)", into: album)
        }

        for screen in UITestScreen.allCases where screen != .seams {
            guard app.openScreen(screen) else {
                XCTFail("\(screen) did not open")
                continue
            }
            shoot("screen-\(screen)", into: album)
            // At the standard text size both screens fit; at the largest they are several screens long.
            if isLargeText && (screen == .settings || screen == .about) {
                for part in 2...4 {
                    app.swipeUp()
                    shoot("screen-\(screen)-\(part)", into: album)
                }
            }
        }

        // 2. An open workout: the cover and the mini bar above the tabs.
        var second = base
        second.data = .openWorkout
        let workoutApp = launchApp(second)
        if require(workoutApp.element("screen.workout"), in: workoutApp, "open workout", timeout: Self.launchTimeout) {
            shoot("workout", into: album)
            workoutApp.buttons["workout.minimise"].firstMatch.tap()
            workoutApp.openTab(.plan)
            if require(workoutApp.buttons["workout.miniBar"].firstMatch, in: workoutApp, "mini bar") {
                shoot("workout-mini-bar", into: album)
            }
        }

        // 3. The store cannot be opened.
        var third = base
        third.data = .storeFailure
        let failedApp = launchApp(third)
        if require(failedApp.element("screen.storeError"), in: failedApp, "store error screen", timeout: Self.launchTimeout) {
            shoot("store-error", into: album)
        }
    }
}
