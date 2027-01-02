import Testing
import UIKit
@testable import NextSet

/// The field of the weight asks for the keypad until it has it: without one it would be a dead end.
@MainActor
@Suite("The keypad of the weight")
struct KeypadFieldTests {
    /// The system refuses the first times, as it does while it is busy.
    private final class RefusedField: KeypadField.Field {
        var refusals: Int
        private(set) var asked = 0

        init(refusals: Int) {
            self.refusals = refusals
            super.init(frame: CGRect(x: 0, y: 0, width: 200, height: 60))
        }

        required init?(coder: NSCoder) { nil }

        override func becomeFirstResponder() -> Bool {
            asked += 1
            guard asked > refusals else { return false }
            return super.becomeFirstResponder()
        }
    }

    private func window() throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        return window
    }

    private func comesTrue(within seconds: Double = 15, _ condition: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while !condition() {
            if ContinuousClock.now > end { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    @Test("Refused three times, and taken back once: it is there in the end")
    func asksAgain() async throws {
        let window = try window(), field = RefusedField(refusals: 3)
        defer { window.isHidden = true }
        window.rootViewController?.view.addSubview(field)
        #expect(!field.isFirstResponder)
        #expect(await comesTrue { field.isFirstResponder })
        #expect(field.asked == 4)
        field.resignFirstResponder()
        #expect(await comesTrue { field.isFirstResponder })
    }

    @Test("A field that has gone asks no more")
    func stopsWhenGone() async throws {
        let window = try window(), field = RefusedField(refusals: .max)
        defer { window.isHidden = true }
        window.rootViewController?.view.addSubview(field)
        field.removeFromSuperview()
        let asked = field.asked
        try await Task.sleep(for: .seconds(0.8))
        #expect(field.asked == asked)
    }
}
