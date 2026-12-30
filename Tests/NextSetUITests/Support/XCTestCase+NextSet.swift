import XCTest

extension XCTestCase {
    /// Launches the app in UI-testing mode (`-uiTesting`) in the given language.
    /// - Parameters:
    ///   - language: Language and locale of the app.
    ///   - extraArguments: More launch arguments, appended after the standard ones.
    /// - Returns: The running application.
    @MainActor
    func launchApp(language: UITestLanguage, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = language.launchArguments + extraArguments
        app.launch()
        return app
    }

    /// Saves a screenshot of the whole screen in the test result. CI exports it as `<name>.png` in the
    /// `screenshots` artifact, so use a unique, file-name-safe name such as `today-he`.
    @MainActor
    func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Saves the accessibility tree of the app in the test result (exported by CI as `<name>.txt`) and
    /// prints it to the log. Call it before a failing assertion to see what was on screen.
    @MainActor
    func attachHierarchy(of app: XCUIApplication, named name: String) {
        let tree = app.debugDescription
        print("=== UI hierarchy: \(name) ===\n\(tree)\n=== end of UI hierarchy ===")
        let attachment = XCTAttachment(string: tree)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
