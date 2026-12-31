import SwiftUI

/// A row with a date or time field: the name at the leading side, the field at the trailing one. At the accessibility
/// text sizes the name stands above, because the pills of the system take the whole width.
struct DateRow<Field: View>: View {
    private let title: LocalizedStringResource
    private let identifier: String
    private let field: Field

    init(_ title: LocalizedStringResource, identifier: String, @ViewBuilder field: () -> Field) {
        self.title = title
        self.identifier = identifier
        self.field = field()
    }

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs) {
            Text(title)
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            field
                .labelsHidden()
                .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: 52)
    }
}

/// A row that becomes a column at the accessibility text sizes.
///
/// Three stat tiles or two buttons fit side by side at the standard sizes. From the first accessibility
/// size on they do not: words would be broken in the middle or cut. Use this instead of `HStack`
/// wherever the items of a row hold text.
///
/// ```swift
/// AdaptiveStack {
///     StatTile(value: duration, caption: "Duration")
///     StatTile(value: sets, caption: "Sets")
///     StatTile(value: volume, caption: "Volume")
/// }
/// ```
struct AdaptiveStack<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let spacing: CGFloat
    private let rowAlignment: VerticalAlignment
    private let columnAlignment: HorizontalAlignment
    private let content: Content

    /// Creates the stack.
    /// - Parameters:
    ///   - spacing: The distance between the items, in both arrangements.
    ///   - rowAlignment: How the items are aligned when they are side by side.
    ///   - columnAlignment: How the items are aligned when they are below each other.
    ///   - content: The items.
    init(
        spacing: CGFloat = Theme.Spacing.s,
        rowAlignment: VerticalAlignment = .center,
        columnAlignment: HorizontalAlignment = .leading,
        @ViewBuilder content: () -> Content
    ) {
        self.spacing = spacing
        self.rowAlignment = rowAlignment
        self.columnAlignment = columnAlignment
        self.content = content()
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: columnAlignment, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: rowAlignment, spacing: spacing))
        layout {
            content
        }
    }
}
