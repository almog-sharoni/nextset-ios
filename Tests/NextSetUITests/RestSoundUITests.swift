import XCTest

/// Settings ▸ Sound: the list of the sounds at the end of a rest.
final class RestSoundUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testChooseASound() throws {
        let app = launchApp(language: .english)
        guard openList(in: app) else { return }
        XCTAssertTrue(app.buttons["restSound.chime"].isSelected, "The standard sound")
        for name in ["none", "iron", "bell", "beeps", "chime", "deep", "click"] {
            XCTAssertTrue(app.buttons["restSound.\(name)"].exists, name)
        }
        attachScreenshot(named: "rest-sound-list-en")

        app.buttons["restSound.iron"].tap()
        XCTAssertTrue(app.buttons["restSound.iron"].isSelected)
        XCTAssertFalse(app.buttons["restSound.chime"].isSelected)
        app.buttons["restSound.none"].tap()
        XCTAssertTrue(app.waitForProbe("timerSound", "0"), "probe: \(app.probe())")
        app.buttons["restSound.bell"].tap()
        XCTAssertTrue(app.waitForProbe("timerSound", "1"), "probe: \(app.probe())")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        let row = app.element("settings.restSound")
        guard require(row, in: app, "the sound row") else { return }
        XCTAssertTrue(Self.words(of: row).contains("Ring bell"), Self.words(of: row))
        attachScreenshot(named: "rest-sound-settings-en")

        let relaunched = launchApp(UITestLaunch(language: .english, keepsData: true))
        guard openList(in: relaunched) else { return }
        XCTAssertTrue(relaunched.buttons["restSound.bell"].isSelected, "The choice is kept")
    }

    @MainActor
    func testListInHebrewDarkAndLargestText() throws {
        let app = launchApp(language: .hebrew)
        guard openList(in: app) else { return }
        attachScreenshot(named: "rest-sound-list-he")
        app.terminate()

        let large = launchApp(UITestLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL))
        guard openSettings(in: large) else { return }
        let row = large.element("settings.restSound")
        XCTAssertTrue(large.scrollUp(to: row), "The sound row can be reached")
        attachScreenshot(named: "rest-sound-settings-he-dark-ax")
        row.tap()
        guard require(large.element("restSound.none"), in: large, "the list") else { return }
        attachScreenshot(named: "rest-sound-list-he-dark-ax")
        let last = large.buttons["restSound.click"]
        XCTAssertTrue(large.scrollUp(to: last), "The last sound can be reached")
        last.tap()
        XCTAssertTrue(last.isSelected)
        attachScreenshot(named: "rest-sound-list-end-he-dark-ax")
    }

    private static func words(of element: XCUIElement) -> String {
        "\(element.label) \(element.value as? String ?? "")"
    }

    @MainActor
    private func openSettings(in app: XCUIApplication) -> Bool {
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return false }
        XCTAssertTrue(app.openScreen(.settings), "Settings opens")
        return require(app.element("screen.settings"), in: app, "settings screen")
    }

    @MainActor
    private func openList(in app: XCUIApplication) -> Bool {
        guard openSettings(in: app) else { return false }
        let row = app.element("settings.restSound")
        XCTAssertTrue(app.scrollUp(to: row), "The sound row can be reached")
        row.tap()
        return require(app.buttons["restSound.none"], in: app, "the list of sounds")
    }
}
