import SwiftUI
import UIKit

extension View {
    /// Time and battery light or dark as the words on the colour below them (`ink`), not as the page; `nil`: as the page.
    func statusBar(on ink: ColorPair?) -> some View { modifier(StatusBarOnColour(ink: ink)) }
}

/// The system takes the colour of its status bar from the appearance of the screen. So that one is changed, while everything
/// that is drawn here keeps the appearance that was there before.
private struct StatusBarOnColour: ViewModifier {
    let ink: ColorPair?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    /// The appearance of the page, as long as the status bar has another one.
    @State private var page: ColorScheme?

    func body(content: Content) -> some View {
        let scheme = page ?? colorScheme, asked = ink.map { bar(on: $0, in: scheme) }
        let isOther = asked != nil && asked != scheme
        content
            .environment(\.colorScheme, scheme)
            .background { ScreenAppearance(scheme: isOther && page != nil ? asked : nil) }
            .task(id: isOther) {
                if isOther {
                    page = scheme
                } else if page != nil {
                    // Until the system has changed back: else the page would be dark for a moment.
                    try? await Task.sleep(for: .seconds(0.5))
                    if !Task.isCancelled { page = nil }
                }
            }
    }

    private func bar(on ink: ColorPair, in scheme: ColorScheme) -> ColorScheme {
        ink.value(ColorMode(scheme, contrast)).luminance > 0.5 ? .dark : .light
    }
}

/// Gives the screen it stands on an appearance, and takes it back. `preferredColorScheme` cannot: with `nil` after a value
/// the screen and its sheets kept the value (seen on iOS 26).
private struct ScreenAppearance: UIViewRepresentable {
    let scheme: ColorScheme?

    func makeUIView(context: Context) -> Finder { Finder() }

    func updateUIView(_ view: Finder, context: Context) {
        view.style = scheme.map { $0 == .dark ? .dark : .light }
    }

    final class Finder: UIView {
        var style: UIUserInterfaceStyle? { didSet { if style != oldValue { apply() } } }
        private weak var screen: UIViewController?
        private var before = UIUserInterfaceStyle.unspecified
        private var again: Task<Void, Never>?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            again?.cancel()
            if let style, window != nil {
                if screen == nil {
                    screen = outermost
                    before = screen?.overrideUserInterfaceStyle ?? .unspecified
                }
                screen?.overrideUserInterfaceStyle = style
                // The system looks at what lies behind the time when it decides, and the colour is only on its way there: without
                // a second call the time stayed white on green in two of three runs.
                again = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(0.8))
                    guard !Task.isCancelled, let screen = self?.screen else { return }
                    screen.overrideUserInterfaceStyle = style == .dark ? .light : .dark
                    screen.setNeedsStatusBarAppearanceUpdate()
                    try? await Task.sleep(for: .seconds(0.05))
                    guard !Task.isCancelled else { return }
                    screen.overrideUserInterfaceStyle = style
                    screen.setNeedsStatusBarAppearanceUpdate()
                }
            } else {
                screen?.overrideUserInterfaceStyle = before
                screen = nil
            }
        }

        /// The controller of the whole screen: the one that was presented.
        private var outermost: UIViewController? {
            var responder: UIResponder? = next
            while let current = responder, !(current is UIViewController) { responder = current.next }
            var found = responder as? UIViewController
            while let parent = found?.parent { found = parent }
            return found
        }
    }
}
