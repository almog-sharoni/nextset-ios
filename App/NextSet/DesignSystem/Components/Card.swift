import SwiftUI

/// A rounded container for one group of content on a screen background: radius 16 (continuous),
/// 16 pt padding, the secondary grouped background (docs/DESIGN.md section 2).
///
/// ```swift
/// Card {
///     PlateBadge("Upper A", plate: .red)
///     Text("Chest Press Machine")
/// }
/// ```
struct Card<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    /// Creates a card.
    /// - Parameters:
    ///   - padding: The space between the card's edge and its content; 16 pt by default.
    ///   - content: The content, laid out in a leading-aligned vertical stack.
    init(padding: CGFloat = Theme.Spacing.m, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Theme.cardBackground,
            in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        )
    }
}

#Preview("Card") {
    ScrollView {
        VStack(spacing: Theme.Spacing.m) {
            Card {
                PlateBadge("Upper A", plate: .red)
                Text(verbatim: "Chest Press Machine")
                ReasonLine(.hold, text: "No history yet · start light")
            }
            Card {
                SectionHeader("Records")
                StatTile(value: "42.5", caption: "Volume")
            }
        }
        .padding()
    }
    .screenBackground()
}
