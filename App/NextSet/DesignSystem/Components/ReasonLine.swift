import SwiftUI

/// An icon and one short line: the reason of a suggestion, a hint, a notice (docs/DESIGN.md section 2).
///
/// The icon says what kind of line it is, so the colour is never the only carrier. At large text sizes
/// the line wraps instead of being cut.
///
/// ```swift
/// ReasonLine(.increase, verbatim: reasonText)          // text composed by the feature
/// ReasonLine(.info, text: "No history yet · start light")
/// ```
struct ReasonLine: View {
    /// What the line is about; decides the icon and its colour.
    enum Kind: Sendable {
        /// A suggested increase: arrow up.
        case increase
        /// Keep the weight: equal sign.
        case hold
        /// A lighter weight is suggested: arrow down.
        case decrease
        /// Neutral information.
        case info
        /// Something to look at before going on.
        case warning
        /// Good news: a record, a goal on track.
        case positive

        /// The SF Symbol of the kind.
        var systemImage: String {
            switch self {
            case .increase: "arrow.up"
            case .hold: "equal"
            case .decrease: "arrow.down"
            case .info: "info.circle"
            case .warning: Theme.Symbol.warning
            case .positive: Theme.Symbol.positive
            }
        }

        /// The colour of the icon. The text is always secondary.
        var tint: Color {
            switch self {
            case .increase, .positive: Theme.positive
            case .warning: Theme.warning
            case .hold, .decrease, .info: .secondary
            }
        }
    }

    private let kind: Kind
    private let text: Text

    /// The width kept for the icon, so that the texts of stacked lines start at the same place
    /// whatever the symbol is. It grows with the text size.
    @ScaledMetric(relativeTo: .footnote) private var iconWidth: CGFloat = 18

    /// Creates a line with a localized text.
    init(_ kind: Kind, text: LocalizedStringResource) {
        self.kind = kind
        self.text = Text(text)
    }

    /// Creates a line from text that is already localized and composed (for example a suggestion's
    /// reason with numbers in it).
    init(_ kind: Kind, verbatim text: String) {
        self.kind = kind
        self.text = Text(verbatim: text)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            Image(systemName: kind.systemImage)
                .foregroundStyle(kind.tint)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            text
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Reason lines") {
    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
        ReasonLine(.increase, verbatim: "42.5 kg × 10 · all sets hit 12 with RIR 2+")
        ReasonLine(.hold, text: "No history yet · start light")
        ReasonLine(.warning, verbatim: "3 sets are not marked done and will not be saved.")
        ReasonLine(.positive, text: "Records")
    }
    .padding()
    .screenBackground()
}
