import SwiftUI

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

#Preview("Row") {
    AdaptiveStack {
        StatTile(value: "52:10", caption: "Duration", systemImage: "clock")
        StatTile(value: "18", caption: "Sets")
        StatTile(value: nil, caption: "Volume")
    }
    .padding()
    .screenBackground()
}

#Preview("Column at large text") {
    AdaptiveStack {
        StatTile(value: "52:10", caption: "Duration", systemImage: "clock")
        StatTile(value: "18", caption: "Sets")
        StatTile(value: nil, caption: "Volume")
    }
    .padding()
    .screenBackground()
    .dynamicTypeSize(.accessibility3)
}
