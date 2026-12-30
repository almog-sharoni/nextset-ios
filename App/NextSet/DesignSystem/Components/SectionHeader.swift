import SwiftUI

/// The title of a group of content outside a `List` (inside a `List` or `Form` use the system's section
/// header), with an optional action at the trailing edge (docs/DESIGN.md section 2).
struct SectionHeader: View {
    private let title: Text
    private let actionTitle: LocalizedStringResource?
    private let action: (() -> Void)?

    /// Creates a section header.
    /// - Parameters:
    ///   - title: The title; the English text is the String Catalog key.
    ///   - actionTitle: The title of the trailing button ("See all"); `nil` for none.
    ///   - action: What the trailing button does.
    init(
        _ title: LocalizedStringResource,
        actionTitle: LocalizedStringResource? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = Text(title)
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
            title
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Theme.Spacing.xs)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline)
                        .minimumHitTarget()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Section header") {
    VStack(spacing: Theme.Spacing.m) {
        SectionHeader("Records")
        SectionHeader("History", actionTitle: "See all") {}
    }
    .padding()
    .screenBackground()
}
