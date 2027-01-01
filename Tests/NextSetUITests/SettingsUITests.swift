import XCTest

/// Settings: every change is saved at once and is still there after the app is closed and opened again.
final class SettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testChangesPersistAcrossRelaunch() throws {
        let app = launchApp(language: .english)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        let start = app.probe()
        XCTAssertEqual(start["unit"], "kg", "probe: \(start)")
        XCTAssertEqual(start["firstWeekday"], "1")
        XCTAssertEqual(start["timerSound"], "1")
        XCTAssertEqual(start["haptics"], "1")

        guard openSettings(in: app) else { return }

        // Unit.
        XCTAssertTrue(app.buttons["settings.unit.kg"].isSelected)
        XCTAssertFalse(app.buttons["settings.unit.lb"].isSelected)
        app.buttons["settings.unit.lb"].tap()
        XCTAssertTrue(app.waitForProbe("unit", "lb"), "probe: \(app.probe())")
        XCTAssertTrue(app.buttons["settings.unit.lb"].isSelected)
        XCTAssertFalse(app.buttons["settings.unit.kg"].isSelected)

        // First weekday: a menu of the seven days.
        let picker = app.element("settings.firstWeekday")
        guard require(picker, in: app, "first weekday row") else { return }
        picker.tap()
        let monday = app.buttons["Monday"].firstMatch
        guard require(monday, in: app, "Monday in the weekday menu") else { return }
        monday.tap()
        XCTAssertTrue(app.waitForProbe("firstWeekday", "2"), "probe: \(app.probe())")

        // Haptics off, the sound stays as it is.
        let haptics = app.switches["settings.haptics"].firstMatch
        XCTAssertTrue(app.scrollUp(to: haptics), "The haptics switch can be reached")
        XCTAssertEqual(haptics.value as? String, "1")
        XCTAssertEqual(app.flipSwitch("settings.haptics"), "0")
        XCTAssertTrue(app.waitForProbe("haptics", "0"), "probe: \(app.probe())")
        XCTAssertEqual(app.probe()["timerSound"], "1")
        attachScreenshot(named: "settings-changed-en")
        app.swipeDown()
        attachScreenshot(named: "settings-en")

        // The language row is there and names the choice (LanguageUITests changes it).
        let language = app.element("settings.language")
        XCTAssertTrue(app.scrollUp(to: language), "The language row can be reached")
        let choice = "\(language.label) \(language.value as? String ?? "")"
        XCTAssertTrue(choice.contains("Automatic (as the iPhone)"), "The language row names the choice: \(choice)")

        // Close and open again with the same data.
        let relaunched = launchApp(UITestLaunch(language: .english, keepsData: true))
        guard require(relaunched.tabBars.firstMatch, in: relaunched, "tab bar after a relaunch", timeout: Self.launchTimeout) else { return }
        let after = relaunched.probe()
        XCTAssertEqual(after["unit"], "lb", "probe: \(after)")
        XCTAssertEqual(after["firstWeekday"], "2")
        XCTAssertEqual(after["haptics"], "0")
        XCTAssertEqual(after["timerSound"], "1")
        XCTAssertEqual(after["plans"], "1", "The data is kept as well")

        guard openSettings(in: relaunched) else { return }
        XCTAssertTrue(relaunched.buttons["settings.unit.lb"].isSelected)
        XCTAssertTrue(relaunched.staticTexts["Monday"].firstMatch.exists || relaunched.element("settings.firstWeekday").label.contains("Monday")
            || (relaunched.element("settings.firstWeekday").value as? String ?? "").contains("Monday"),
            "The weekday row shows Monday")
        let hapticsAfter = relaunched.switches["settings.haptics"].firstMatch
        XCTAssertTrue(relaunched.scrollUp(to: hapticsAfter))
        XCTAssertEqual(hapticsAfter.value as? String, "0")

        // A launch without -uiTestingKeepData starts from scratch again.
        let fresh = launchApp(language: .english)
        guard require(fresh.tabBars.firstMatch, in: fresh, "tab bar after a fresh launch", timeout: Self.launchTimeout) else { return }
        XCTAssertEqual(fresh.probe()["unit"], "kg")
        XCTAssertEqual(fresh.probe()["haptics"], "1")
    }

    /// The sound can be switched off and the Hebrew screen is laid out right-to-left.
    @MainActor
    func testTimerSoundInHebrew() throws {
        let app = launchApp(language: .hebrew)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard openSettings(in: app) else { return }
        XCTAssertTrue(app.navigationBars["הגדרות"].exists)
        XCTAssertTrue(app.staticTexts["יחידת משקל"].exists)
        attachScreenshot(named: "settings-he")

        let sound = app.element("settings.restSound")
        XCTAssertTrue(app.scrollUp(to: sound), "The sound row can be reached")
        sound.tap()
        let none = app.buttons["restSound.none"]
        guard require(none, in: app, "No sound in the list") else { return }
        none.tap()
        XCTAssertTrue(app.waitForProbe("timerSound", "0"), "probe: \(app.probe())")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertEqual(app.probe()["haptics"], "1")

        let language = app.element("settings.language")
        XCTAssertTrue(app.scrollUp(to: language))
        let choice = "\(language.label) \(language.value as? String ?? "")"
        XCTAssertTrue(choice.contains("אוטומטי"), "The language row names the choice: \(choice)")
    }

    /// A backup that is due stands first; after saving one it is back at the bottom.
    @MainActor
    func testDueBackupStandsFirst() throws {
        let app = launchApp(UITestLaunch(language: .english, data: .history, now: "2026-03-15T09:30:00Z"))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        guard openSettings(in: app) else { return }
        let backup = app.element("open.backup")
        guard require(backup, in: app, "the due backup") else { return }
        XCTAssertTrue(backup.label.contains("No copy yet"), backup.label)
        XCTAssertTrue(backup.label.contains("Save a copy of your log"), backup.label)
        XCTAssertLessThan(backup.frame.minY, app.buttons["settings.unit.kg"].frame.minY, "Before the units")
        XCTAssertEqual(app.descendants(matching: .button).matching(identifier: "open.backup").count, 1, "Never twice")
        attachReducedScreenshot(named: "settings-en-light-backup-due")

        backup.tap()
        let save = app.buttons["backup.json.save"].firstMatch
        guard require(save, in: app, "backup screen") else { return }
        save.tap()
        XCTAssertTrue(app.element("backup.savedPath").waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        guard require(app.element("screen.settings"), in: app, "settings again") else { return }
        XCTAssertFalse(app.staticTexts["Save a copy of your log"].exists, "Saved: no longer first")
        let bottom = app.element("open.backup")
        XCTAssertTrue(app.scrollUp(to: bottom))
        attachReducedScreenshot(named: "settings-en-light-backup-saved")

        for (language, appearance, size) in [
            (UITestLanguage.hebrew, UITestAppearance.dark, UITestLaunch.TextSize?.none),
            (.english, .light, UITestLaunch.TextSize.accessibilityXXXL),
            (.hebrew, .light, .accessibilityXXXL),
        ] {
            var launch = UITestLaunch(language: language, appearance: appearance, data: .history, now: "2026-03-15T09:30:00Z")
            launch.textSize = size
            let other = launchApp(launch)
            guard require(other.tabBars.firstMatch, in: other, "tab bar", timeout: Self.launchTimeout) else { return }
            guard openSettings(in: other) else { return }
            attachReducedScreenshot(named: "settings-\(launch.tag)-backup-due")
        }
    }

    /// Opens the settings.
    @MainActor
    private func openSettings(in app: XCUIApplication) -> Bool {
        XCTAssertTrue(app.openScreen(.settings), "Settings opens")
        return require(app.element("screen.settings"), in: app, "settings screen")
    }

    /// About, and settings at the largest text size in Hebrew dark.
    @MainActor
    func testAboutAndLargeText() throws {
        let app = launchApp(UITestLaunch(language: .english))
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openScreen(.about), "About opens")
        XCTAssertTrue(app.element("about.version").waitForExistence(timeout: 5))
        attachReducedScreenshot(named: "about-en-light")

        app.terminate()
        let large = launchApp(UITestLaunch(language: .hebrew, appearance: .dark, textSize: .accessibilityXXXL))
        guard require(large.tabBars.firstMatch, in: large, "tab bar", timeout: Self.launchTimeout) else { return }
        guard openSettings(in: large) else { return }
        attachReducedScreenshot(named: "settings-he-dark-ax")
    }
}
