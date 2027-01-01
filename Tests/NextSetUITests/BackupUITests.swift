import XCTest

/// Backup: export writes a file, a restore shows a summary before saving, a second restore changes nothing.
///
/// The system file exporter and picker cannot be driven reliably in CI. Under `-uiTesting` "Save to Files"
/// writes into the temporary directory and shows the file name and size, and `-uiTestingBackupFile` makes
/// "Choose a backup file" open a built-in file.
final class BackupUITests: XCTestCase {
    private static let now = "2026-12-30T09:30:00Z"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testExportAndRestoreInEnglish() throws {
        let app = launchApp(UITestLaunch(
            language: .english, data: .history, now: Self.now,
            extraArguments: ["-uiTestingBackupFile", "sample"]
        ))
        guard openBackup(in: app) else { return }
        let age = app.element("backup.lastExport")
        XCTAssertEqual(age.label, "No copy yet")
        attachScreenshot(named: "backup-en")

        app.buttons["backup.json.save"].tap()
        let path = app.element("backup.savedPath")
        guard require(path, in: app, "saved file name") else { return }
        XCTAssertTrue(path.label.contains("nextset-backup-2026-12-30.json"), path.label)
        XCTAssertEqual(age.label, "Your last copy is from today")
        attachReducedScreenshot(named: "backup-exported-en")

        let sheet = app.buttons["backup.csv"]
        XCTAssertTrue(app.scrollUp(to: sheet))
        sheet.tap()
        let csv = app.buttons["Save to Files"].firstMatch
        guard require(csv, in: app, "save the spreadsheet") else { return }
        csv.tap()
        XCTAssertTrue(app.element("backup.savedPath").waitForExistence(timeout: 10))

        let before = app.probe()
        guard chooseFile(in: app) else { return }
        let confirm = app.buttons["restore.confirm"]
        guard require(confirm, in: app, "confirm button") else { return }
        attachScreenshot(named: "restore-summary-en")
        confirm.tap()
        guard require(app.element("restore.result"), in: app, "result") else { return }
        attachScreenshot(named: "restore-result-en")
        app.buttons["restore.done"].tap()
        let workouts = (Int(before["workouts"] ?? "") ?? -1) + 1
        XCTAssertTrue(app.waitForProbe("workouts", String(workouts)), "probe: \(app.probe())")

        guard chooseFile(in: app) else { return }
        guard require(app.element("restore.nothingToChange"), in: app, "nothing to change") else { return }
        XCTAssertFalse(app.buttons["restore.confirm"].exists)
        attachReducedScreenshot(named: "restore-nothing-en")
    }

    @MainActor
    func testHebrewDarkSummaryAndFormat() throws {
        let app = launchApp(UITestLaunch(
            language: .hebrew, appearance: .dark, now: Self.now,
            extraArguments: ["-uiTestingBackupFile", "sample"]
        ))
        guard openBackup(in: app) else { return }
        let before = app.probe()
        attachScreenshot(named: "backup-he-dark")
        guard chooseFile(in: app) else { return }
        guard require(app.buttons["restore.confirm"], in: app, "confirm button") else { return }
        attachScreenshot(named: "restore-summary-he-dark")
        app.buttons["restore.cancel"].tap()
        XCTAssertTrue(app.waitForProbe("workouts", before["workouts"] ?? ""), "Cancel saves nothing")

        let format = app.element("backup.format")
        XCTAssertTrue(app.scrollUp(to: format))
        attachReducedScreenshot(named: "backup-bottom-he-dark")
        format.tap()
        guard require(app.element("screen.backupFormat"), in: app, "format screen") else { return }
        attachReducedScreenshot(named: "backup-format-he-dark")
    }

    @MainActor
    func testNewerFileIsRefusedAtLargestTextSize() throws {
        let app = launchApp(UITestLaunch(
            language: .hebrew, textSize: .accessibilityXXXL, now: Self.now,
            extraArguments: ["-uiTestingBackupFile", "newer"]
        ))
        guard openBackup(in: app) else { return }
        attachReducedScreenshot(named: "backup-he-ax")
        let before = app.probe()
        guard chooseFile(in: app) else { return }
        guard require(app.element("restore.error"), in: app, "error") else { return }
        attachReducedScreenshot(named: "restore-error-he-ax")
        app.buttons["restore.done"].tap()
        XCTAssertEqual(app.probe()["workouts"], before["workouts"])
    }

    @MainActor
    func testSummaryInEnglishAtTheLargestTextSize() throws {
        let launch = UITestLaunch(
            language: .english, textSize: .accessibilityXXXL, now: Self.now,
            extraArguments: ["-uiTestingBackupFile", "sample"]
        )
        let first = launchApp(launch)
        guard openBackup(in: first) else { return }
        attachReducedScreenshot(named: "backup-en-light-ax")
        XCTAssertTrue(first.scrollUp(to: first.element("backup.format"), maxSwipes: 20))
        attachReducedScreenshot(named: "backup-en-light-ax-bottom")

        let app = launchApp(launch)
        guard openBackup(in: app), chooseFile(in: app) else { return }
        guard require(app.buttons["restore.confirm"], in: app, "confirm button") else { return }
        attachReducedScreenshot(named: "restore-summary-en-light-ax")
    }

    @MainActor
    func testSummaryInHebrewAtTheLargestTextSize() throws {
        let app = launchApp(UITestLaunch(
            language: .hebrew, textSize: .accessibilityXXXL, now: Self.now,
            extraArguments: ["-uiTestingBackupFile", "sample"]
        ))
        guard openBackup(in: app) else { return }
        attachReducedScreenshot(named: "backup-he-light-ax")
        guard chooseFile(in: app) else { return }
        guard require(app.buttons["restore.confirm"], in: app, "confirm button") else { return }
        attachReducedScreenshot(named: "restore-summary-he-light-ax")
    }

    @MainActor
    private func openBackup(in app: XCUIApplication) -> Bool {
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return false }
        XCTAssertTrue(app.openScreen(.backup), "Backup opens")
        return require(app.buttons["backup.json.save"], in: app, "backup screen")
    }

    @MainActor
    private func chooseFile(in app: XCUIApplication) -> Bool {
        let button = app.buttons["backup.restore"]
        XCTAssertTrue(app.scrollUp(to: button))
        button.tap()
        return true
    }
}
