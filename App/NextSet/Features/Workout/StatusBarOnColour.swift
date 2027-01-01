import SwiftUI

extension View {
    /// Time and battery light or dark as the words on the colour below them (`ink`), not as the page; `nil`: as the page.
    func statusBar(on ink: ColorPair?) -> some View { modifier(StatusBarOnColour(ink: ink)) }
}

/// The system takes the colour of its status bar from the appearance of the screen. So that one is asked for, while
/// everything that is drawn here keeps the appearance that was there before.
private struct StatusBarOnColour: ViewModifier {
    let ink: ColorPair?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    /// The appearance of the page, as long as the status bar has another one.
    @State private var page: ColorScheme?

    func body(content: Content) -> some View {
        let scheme = page ?? colorScheme, bar = ink.map { bar(on: $0, scheme) }, isOther = bar != nil && bar != scheme
        content
            .environment(\.colorScheme, scheme)
            .preferredColorScheme(isOther && page != nil ? bar : nil)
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

    private func bar(on ink: ColorPair, _ scheme: ColorScheme) -> ColorScheme {
        ink.value(ColorMode(scheme, contrast)).luminance > 0.5 ? .dark : .light
    }
}
