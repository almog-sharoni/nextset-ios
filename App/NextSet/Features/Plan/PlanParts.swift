import LiftData
import SwiftUI

/// The white card of a form (drawings 52 and 54): radius 26, rows separated by ``RowLine``s that start at the text.
///
/// Every row inside gives itself a trailing padding (``SwiftUI/View/cardRow()``), so that the lines run to the edge.
struct FormCard<Content: View>: View {
    var fill: Color = Theme.surface
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.leading, 18)
            .frame(maxWidth: .infinity)
            .cardBackground(fill)
    }
}

extension View {
    /// The shape of every form card: rounded, with a fine edge and a soft shadow on the light page. The shadow belongs to
    /// the shape alone; the words and buttons on the card have none.
    func cardBackground(_ fill: Color = Theme.surface) -> some View {
        modifier(CardBackground(fill: fill))
    }

    /// The trailing space of a row of a ``FormCard``.
    func cardRow() -> some View {
        padding(.trailing, 16)
    }
}

private struct CardBackground: ViewModifier {
    let fill: Color
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous)
        let isRaised = fill == Theme.surface && colorScheme == .light
        content.background {
            shape
                .fill(fill)
                .shadow(color: Color(rgb: 0x3C2822).opacity(isRaised ? 0.05 : 0), radius: 7, y: 2)
                .overlay { shape.strokeBorder(Theme.ink.opacity(isRaised ? 0.06 : 0), lineWidth: 0.5) }
        }
    }
}

/// A row of a ``FormCard`` that shows a value and opens something: "Seat or pin · Seat 4".
struct CardValueRow: View {
    let label: LocalizedStringResource
    let value: String
    var showsChevron = false

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text(label)
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.Spacing.xs) {
                Text(verbatim: value)
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .multilineTextAlignment(.trailing)
                if showsChevron { RowChevron() }
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .contentShape(.rect)
        .cardRow()
    }
}

/// The round glass button at the top of a screen without a navigation bar ("…" on Your week).
struct GlassCircleLabel: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// A question for one line of text, asked with a system alert: a name, a number, a seat.
struct TextPrompt: Identifiable {
    let id = UUID()
    var title: String
    var text: String
    var keyboard: UIKeyboardType = .default
    /// Gets what was typed, without spaces around it.
    var onSave: (String) -> Void
}

private struct TextPromptModifier: ViewModifier {
    @Binding var prompt: TextPrompt?
    @State private var text = ""

    func body(content: Content) -> some View {
        content
            .alert(
                Text(verbatim: prompt?.title ?? ""),
                isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }),
                presenting: prompt
            ) { shown in
                TextField(text: $text) { Text(verbatim: shown.title) }
                    .keyboardType(shown.keyboard)
                    .accessibilityIdentifier("prompt.field")
                Button {
                    shown.onSave(text.trimmingCharacters(in: .whitespacesAndNewlines))
                } label: {
                    Text("Save", comment: "Button: save what was typed")
                }
                Button(role: .cancel) {} label: {
                    Text("Not now", comment: "Button: close a message without doing anything")
                }
            }
            .onChange(of: prompt?.id) { _, _ in
                text = prompt?.text ?? ""
            }
    }
}

extension View {
    /// Shows the alert of a ``TextPrompt`` while there is one.
    func textPrompt(_ prompt: Binding<TextPrompt?>) -> some View {
        modifier(TextPromptModifier(prompt: prompt))
    }

    /// Shows why a change could not be saved. An error is always shown, never swallowed.
    /// - Parameter details: The technical reason; `nil` while there is nothing to show.
    func planSaveErrorAlert(_ details: Binding<String?>) -> some View {
        alert(
            Text("The change was not saved", comment: "Plan editor: title of the alert shown when a change could not be saved"),
            isPresented: Binding(
                get: { details.wrappedValue != nil },
                set: { isShown in
                    if !isShown {
                        details.wrappedValue = nil
                    }
                }
            )
        ) {
            Button(role: .cancel) {} label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: {
            Text(verbatim: details.wrappedValue ?? "")
        }
    }
}
