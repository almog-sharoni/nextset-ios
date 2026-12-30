import SwiftUI

/// The toast shown after a delete: what was deleted and an **Undo** button (docs/DESIGN.md principle 3).
///
/// This is the view only. Showing it, timing it out and announcing it to VoiceOver is done by the app
/// shell (`undoToastHost()`) from LiftData's `UndoService`. Feature code never builds this view: it
/// passes `services.undo` as the `undo:` argument of a store's delete, and the toast appears.
///
/// The toast is drawn in inverted ink (dark on a light screen, light on a dark one), so it stands out
/// from any content without relying on a colour.
struct UndoToast: View {
    private let message: String
    private let onUndo: () -> Void

    /// Creates a toast.
    /// - Parameters:
    ///   - message: What happened, already localized: "Set deleted".
    ///   - onUndo: Called when the user taps Undo.
    init(message: String, onUndo: @escaping () -> Void) {
        self.message = message
        self.onUndo = onUndo
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) {
                messageText
                Spacer(minLength: Theme.Spacing.xs)
                undoButton
            }
            VStack(alignment: .leading, spacing: 0) {
                messageText
                    .fixedSize(horizontal: false, vertical: true)
                undoButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, Theme.Spacing.m)
        .padding(.trailing, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xxs)
        .frame(minHeight: Theme.Size.primaryControl)
        .background(
            Theme.ink,
            in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        )
        .shadow(color: .black.opacity(0.2), radius: 8, y: 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("undoToast")
    }

    private var messageText: some View {
        Text(verbatim: message)
            .font(.subheadline)
            .foregroundStyle(Theme.onInk)
            .accessibilityIdentifier("undoToast.message")
    }

    private var undoButton: some View {
        Button(action: onUndo) {
            Label {
                Text("Undo", comment: "Button of the toast shown after a delete")
            } icon: {
                Image(systemName: "arrow.uturn.backward")
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, Theme.Spacing.xs)
            .minimumHitTarget()
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.onInk)
        .accessibilityIdentifier("undoToast.undo")
    }
}

#Preview("Undo toast") {
    VStack(spacing: Theme.Spacing.m) {
        UndoToast(message: "Set deleted") {}
        UndoToast(message: "Workout deleted") {}
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
            .dynamicTypeSize(.accessibility3)
    }
    .padding()
    .screenBackground()
}
