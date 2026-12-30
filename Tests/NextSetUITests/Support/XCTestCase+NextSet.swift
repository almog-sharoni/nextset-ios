import UIKit
import XCTest

extension XCTestCase {
    /// How long to wait for the first screen after a launch. The first launch on a CI runner is slow.
    static var launchTimeout: TimeInterval { 60 }

    /// Launches the app in UI-testing mode (`-uiTesting`) in the given language.
    /// - Parameters:
    ///   - language: Language and locale of the app.
    ///   - extraArguments: More launch arguments, appended after the standard ones.
    /// - Returns: The running application.
    @MainActor
    func launchApp(language: UITestLanguage, extraArguments: [String] = []) -> XCUIApplication {
        launchApp(UITestLaunch(language: language, extraArguments: extraArguments))
    }

    /// Launches the app in UI-testing mode as `launch` describes. An app that is still running from an
    /// earlier launch of the same test is terminated first.
    /// - Returns: The running application.
    @MainActor
    func launchApp(_ launch: UITestLaunch) -> XCUIApplication {
        let app = XCUIApplication()
        if app.state != .notRunning {
            app.terminate()
        }
        app.launchArguments = launch.arguments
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

    /// Saves a reduced screenshot (half the points, JPEG) in the test result: for tours that take many
    /// screenshots. CI prints every attachment into the job log, which has a budget of 8 MB per run; a
    /// full PNG of an iPhone screen takes 0.3 to 1 MB of it, a reduced one about 0.05 MB.
    /// - Parameters:
    ///   - name: A unique, file-name-safe name without extension, such as `tour-he-dark-04-today`.
    ///   - scale: Pixels per point of the saved image; 1.5 keeps body text readable.
    @MainActor
    func attachReducedScreenshot(named name: String, scale: CGFloat = 1.5) {
        let image = XCUIScreen.main.screenshot().image
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        let data = renderer.jpegData(withCompressionQuality: 0.6) { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.jpeg")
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

    /// Waits for an element; on a timeout saves a screenshot and the accessibility tree and records a
    /// failure that names the element.
    /// - Returns: `true` when the element exists.
    @MainActor
    @discardableResult
    func require(
        _ element: XCUIElement,
        in app: XCUIApplication,
        _ description: String,
        timeout: TimeInterval = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Bool {
        if element.waitForExistence(timeout: timeout) {
            return true
        }
        let safeName = description.replacingOccurrences(of: " ", with: "-")
        attachScreenshot(named: "missing-\(safeName)")
        attachHierarchy(of: app, named: "hierarchy-missing-\(safeName)")
        XCTFail("\(description) did not appear within \(Int(timeout)) s", file: file, line: line)
        return false
    }
}

extension XCUIApplication {
    /// The first element with an accessibility identifier, whatever its type.
    @MainActor
    func element(_ identifier: String) -> XCUIElement {
        descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// The values the app reports about its store and settings in UI-testing mode (the `uitest.probe`
    /// element): `plans`, `activePlans`, `planDays`, `exercises`, `workouts`, `openWorkouts`,
    /// `measurements`, `unit`, `firstWeekday`, `timerSound`, `haptics`.
    /// Empty when the probe is not on screen (during the onboarding it is; under a full-screen cover it
    /// is not).
    @MainActor
    func probe() -> [String: String] {
        let probe = element("uitest.probe")
        guard probe.waitForExistence(timeout: 5) else { return [:] }
        var values: [String: String] = [:]
        for pair in probe.label.split(separator: " ") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                values[String(parts[0])] = String(parts[1])
            }
        }
        return values
    }

    /// Waits until the probe reports `value` for `key`.
    /// - Returns: `false` on a timeout.
    @MainActor
    func waitForProbe(_ key: String, _ value: String, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if probe()[key] == value {
                return true
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return probe()[key] == value
    }

    /// Swipes up inside the first scrollable container until `element` can be tapped.
    /// - Returns: `false` when it is still not hittable after `maxSwipes` swipes.
    @MainActor
    @discardableResult
    func scrollUp(to element: XCUIElement, maxSwipes: Int = 8) -> Bool {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            swipeUp(velocity: .slow)
            swipes += 1
        }
        return element.exists && element.isHittable
    }

    /// Flips a switch found by identifier and returns its new value ("0" or "1").
    ///
    /// A SwiftUI `Toggle` in a list is one element that covers the whole row; a tap in its middle does
    /// not always reach the switch, so this taps the switch part and falls back to the row's edges.
    @MainActor
    @discardableResult
    func flipSwitch(_ identifier: String) -> String {
        let toggle = switches[identifier].firstMatch
        let before = toggle.value as? String ?? ""
        let inner = toggle.switches.firstMatch
        if inner.exists {
            inner.tap()
        } else {
            toggle.tap()
        }
        for offset in [0.92, 0.08] where (toggle.value as? String ?? "") == before {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: offset, dy: 0.5)).tap()
        }
        return toggle.value as? String ?? ""
    }
}
