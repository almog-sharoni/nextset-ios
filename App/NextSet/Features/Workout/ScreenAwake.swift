import SwiftUI
import UIKit

/// Keeps the display on while the workout is on screen, until nobody has touched it for 10 minutes.
@MainActor
final class ScreenAwake {
    static let shared = ScreenAwake()
    static let restAfter: TimeInterval = 10 * 60

    private(set) var isActive = false
    private var pause: Task<Void, Never>?
    private let setAwake: @MainActor (Bool) -> Void
    private let limit: TimeInterval

    init(limit: TimeInterval = ScreenAwake.restAfter, setAwake: @escaping @MainActor (Bool) -> Void = { UIApplication.shared.isIdleTimerDisabled = $0 }) {
        self.limit = limit
        self.setAwake = setAwake
    }

    /// The workout is on screen and the app is in front.
    func start() {
        isActive = true
        touched()
    }

    /// The workout was closed or put aside, or the app left the foreground.
    func stop() {
        isActive = false
        pause?.cancel()
        pause = nil
        setAwake(false)
    }

    /// A touch: the 10 minutes start again.
    func touched() {
        guard isActive else { return }
        setAwake(true)
        pause?.cancel()
        pause = Task { [weak self, limit] in
            try? await Task.sleep(for: .seconds(limit))
            guard !Task.isCancelled else { return }
            self?.setAwake(false)
        }
    }
}

/// Notices touches and leaves them alone.
private struct TouchNoter: UIGestureRecognizerRepresentable {
    let onTouch: @MainActor () -> Void

    func makeUIGestureRecognizer(context: Context) -> TouchRecognizer {
        let recognizer = TouchRecognizer(target: nil, action: nil)
        recognizer.cancelsTouchesInView = false
        recognizer.onTouch = onTouch
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: TouchRecognizer, context: Context) {
        recognizer.onTouch = onTouch
    }
}

final class TouchRecognizer: UIGestureRecognizer {
    var onTouch: (@MainActor () -> Void)?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch?()
        state = .failed
    }
}

private struct KeepsScreenAwake: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(TouchNoter { ScreenAwake.shared.touched() })
            .onAppear {
                isShown = true
                update(scenePhase)
            }
            .onDisappear {
                isShown = false
                ScreenAwake.shared.stop()
            }
            .onChange(of: scenePhase) { _, phase in update(phase) }
    }

    private func update(_ phase: ScenePhase) {
        if isShown, phase == .active { ScreenAwake.shared.start() } else { ScreenAwake.shared.stop() }
    }
}

extension View {
    /// The display does not switch itself off while this view is on screen (docs/DESIGN.md 5).
    func keepsScreenAwake() -> some View { modifier(KeepsScreenAwake()) }
}
