import SwiftUI

/// The message after a delete: what was deleted and **Undo** (docs/DESIGN.md 4.2 Message, 6.5).
///
/// This is the view only. Showing it, timing it out and announcing it to VoiceOver is done by the app
/// shell (`undoToastHost()`) from LiftData's `UndoService`. Feature code never builds this view: it
/// passes `services.undo` as the `undo:` argument of a store's delete, and the message appears.
struct UndoToast: View {
    private let message: String
    private let onUndo: () -> Void

    @Environment(\.workoutColors) private var colors
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - message: What happened, already localized: "Seated DB Shoulder Press left out".
    ///   - onUndo: Called when the user taps Undo.
    init(message: String, onUndo: @escaping () -> Void) {
        self.message = message
        self.onUndo = onUndo
    }

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text(verbatim: message)
                .typeStyle(.reason)
                .foregroundStyle(Theme.ink)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("undoToast.message")
            Button(action: onUndo) {
                Text("Undo", comment: "Button: take the last step back")
                    .typeStyle(TypeStyle(size: 16, line: 21, weight: .semibold, growsWith: .callout))
                    .foregroundStyle(colors.text)
                    .padding(.horizontal, Theme.Spacing.m)
                    .frame(minHeight: 44)
                    .background(Theme.soft, in: Capsule())
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("undoToast.undo")
        }
        .padding(.leading, 22)
        .padding(.trailing, Theme.Spacing.xs)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Theme.Spacing.m : 6)
        .frame(minHeight: Theme.Size.quietButton)
        .background {
            // The shadow belongs to the plate only: on the whole view, the button inside gets one too.
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(colorScheme == .dark ? Color(rgb: 0x312D2D) : Theme.surface)
                .shadow(color: colorScheme == .dark ? .clear : Color(rgb: 0x32201C).opacity(0.18), radius: 18, y: 10)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(colorScheme == .dark ? .white.opacity(0.1) : Color(rgb: 0x32201C).opacity(0.08), lineWidth: colorScheme == .dark ? 0.75 : 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("undoToast")
    }
}

#Preview("Undo message") {
    VStack(spacing: Theme.Spacing.m) {
        UndoToast(message: "Seated DB Shoulder Press left out") {}
        UndoToast(message: "Workout deleted") {}
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
            .dynamicTypeSize(.accessibility3)
    }
    .padding()
    .screenBackground()
}
