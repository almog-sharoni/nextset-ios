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

        // 1. First launch: the onboarding, then every tab and every screen below More.
        var first = base
        first.data = .onboarding
        first.showsGallery = true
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

        for tab in [UITestTab.today, .history, .progress, .body, .more] {
            XCTAssertTrue(app.openTab(tab), "Tab \(tab) opens")
            shoot("tab-\(tab)", into: album)
        }

        for name in ["plan", "library", "settings", "backup", "about"] {
            let row = app.element("more.\(name)")
            guard require(row, in: app, "row more.\(name)") else { return }
            row.tap()
            guard require(app.element("screen.more.\(name)"), in: app, "screen more.\(name)") else { return }
            shoot("more-\(name)", into: album)
            // At the standard text size both screens fit; at the largest they are several screens long.
            if isLargeText && (name == "settings" || name == "about") {
                for part in 2...4 {
                    app.swipeUp()
                    shoot("more-\(name)-\(part)", into: album)
                }
            }
            app.navigationBars.firstMatch.buttons.element(boundBy: 0).tap()
            guard require(app.element("more.plan"), in: app, "More list after \(name)") else { return }
        }

        // The design-system gallery: all components, top to bottom, and the Undo toast.
        let gallery = app.element("more.gallery")
        if app.scrollUp(to: gallery) {
            gallery.tap()
            _ = app.element("gallery.measurementCount").waitForExistence(timeout: 10)
            shoot("gallery-1", into: album)
            let show = app.buttons["gallery.showToast"].firstMatch
            var part = 1
            while !(show.exists && show.isHittable) && part < (isLargeText ? 14 : 6) {
                app.swipeUp()
                part += 1
                shoot("gallery-\(part)", into: album)
            }
            if show.exists && show.isHittable {
                show.tap()
                _ = app.element("undoToast.message").waitForExistence(timeout: 5)
                shoot("gallery-undo-toast", into: album)
                app.swipeUp()
                shoot("gallery-end", into: album)
            } else {
                XCTFail("The gallery's delete button was not reached")
            }
        } else {
            XCTFail("The gallery row was not reached")
        }

        // 2. An open workout: the cover and the mini bar above the tabs.
        var second = base
        second.data = .openWorkout
        let workoutApp = launchApp(second)
        if require(workoutApp.element("screen.workout"), in: workoutApp, "open workout", timeout: Self.launchTimeout) {
            shoot("workout", into: album)
            workoutApp.buttons["workout.minimise"].firstMatch.tap()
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
