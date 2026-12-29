import XCTest

// TEMPORARY: proves that CI reports a failing UI test and prints the hierarchy. Removed in the next commit.
final class DeliberateFailureUITests: XCTestCase {
    @MainActor
    func testWrongTitle() throws {
        let app = launchApp(language: .hebrew)
        let tab = app.buttons["tab.today"].firstMatch
        XCTAssertTrue(tab.waitForExistence(timeout: 60))
        attachScreenshot(named: "deliberate-failure")
        attachHierarchy(of: app, named: "hierarchy-deliberate")
        XCTAssertEqual(tab.label, "Wrong title", "deliberate failure to exercise the CI error summary")
    }
}
