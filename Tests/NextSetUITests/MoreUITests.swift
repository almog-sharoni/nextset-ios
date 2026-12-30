import XCTest

/// The More tab: every row opens its screen with the right title, in English and in Hebrew.
final class MoreUITests: XCTestCase {
    /// A row of the More tab and what its screen must show.
    private struct Destination {
        let name: String
        let english: String
        let hebrew: String

        var row: String { "more.\(name)" }
        var screen: String { "screen.more.\(name)" }

        func title(in language: UITestLanguage) -> String {
            language.isRightToLeft ? hebrew : english
        }
    }

    private let destinations = [
        Destination(name: "plan", english: "Plan", hebrew: "תוכנית"),
        Destination(name: "library", english: "Exercise library", hebrew: "מאגר תרגילים"),
        Destination(name: "settings", english: "Settings", hebrew: "הגדרות"),
        Destination(name: "backup", english: "Backup", hebrew: "גיבוי"),
        Destination(name: "about", english: "About", hebrew: "אודות"),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEveryRowOpensItsScreenInEnglish() throws {
        try checkRows(in: .english)
    }

    @MainActor
    func testEveryRowOpensItsScreenInHebrew() throws {
        try checkRows(in: .hebrew)
    }

    @MainActor
    private func checkRows(in language: UITestLanguage) throws {
        let app = launchApp(language: language)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.more), "The More tab opens")
        XCTAssertFalse(app.element("more.gallery").exists, "The gallery is not part of the product")
        XCTAssertFalse(app.element("more.seams").exists, "The seam gallery is not part of the product")

        for destination in destinations {
            let row = app.element(destination.row)
            guard require(row, in: app, "row \(destination.row)") else { return }
            XCTAssertEqual(row.label, destination.title(in: language), "Row title in \(language.code)")
            XCTAssertGreaterThanOrEqual(row.frame.height, 44, "Row \(destination.row) is at least 44 pt high")
            row.tap()

            guard require(app.element(destination.screen), in: app, "screen \(destination.screen)") else { return }
            let bar = app.navigationBars[destination.title(in: language)]
            XCTAssertTrue(bar.waitForExistence(timeout: 5), "Navigation title of \(destination.name) in \(language.code)")

            // The back button is the first button of the bar; in Hebrew it sits on the right.
            let back = bar.buttons.element(boundBy: 0)
            XCTAssertTrue(back.exists, "Back button on \(destination.name)")
            if language.isRightToLeft {
                XCTAssertGreaterThan(back.frame.midX, app.frame.midX, "Back is on the right in Hebrew")
            } else {
                XCTAssertLessThan(back.frame.midX, app.frame.midX, "Back is on the left in English")
            }
            back.tap()
            guard require(app.element(destinations[0].row), in: app, "More list after Back from \(destination.name)") else { return }
        }
    }

    /// The About screen shows the version and build number of the app.
    @MainActor
    func testAboutShowsTheVersion() throws {
        let app = launchApp(language: .english)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.more))
        app.element("more.about").tap()
        let version = app.element("about.version")
        guard require(version, in: app, "version row") else { return }
        let text = [version.label, version.value as? String ?? ""].joined(separator: " ")
        XCTAssertNotNil(
            text.range(of: #"\d+(\.\d+)* \(\d+\)"#, options: .regularExpression),
            "The version row reads like 1.0 (1), got: \(text)"
        )
        XCTAssertTrue(app.staticTexts["No analytics, no tracking, no ads."].exists, "The privacy statement is shown")
    }

    /// Switching tabs keeps the place inside More.
    @MainActor
    func testMoreKeepsItsPlaceWhenSwitchingTabs() throws {
        let app = launchApp(language: .english)
        guard require(app.tabBars.firstMatch, in: app, "tab bar", timeout: Self.launchTimeout) else { return }
        XCTAssertTrue(app.openTab(.more))
        app.element("more.settings").tap()
        guard require(app.element("screen.more.settings"), in: app, "settings") else { return }
        XCTAssertTrue(app.openTab(.today))
        app.tabButton(.more).tap()
        XCTAssertTrue(app.element("screen.more.settings").waitForExistence(timeout: 10), "Settings is still open in More")
    }
}
