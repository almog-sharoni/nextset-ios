import SwiftUI

/// Lays chips out in rows and starts a new row when the next chip does not fit, so that every choice
/// stays visible at any text size (a horizontally scrolling row hides the last ones at the large sizes).
///
/// A chip that is wider than the container gets the container's width. In a right-to-left layout
/// SwiftUI mirrors the rows.
struct ChipFlow: Layout {
    /// The space between chips, horizontally and vertically.
    var spacing: CGFloat = Theme.Spacing.xs

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = Self.rows(of: subviews.map { $0.sizeThatFits(.unspecified) }, width: width, spacing: spacing)
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rows.count - 1))
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: width.isFinite ? width : widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let rows = Self.rows(of: sizes, width: bounds.width, spacing: spacing)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            for index in row.indices {
                let width = min(sizes[index].width, bounds.width)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (row.height - sizes[index].height) / 2),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: sizes[index].height)
                )
                x += width + spacing
            }
            y += row.height + spacing
        }
    }

    /// One row of the flow: which items it holds and how much room it takes.
    struct Row: Equatable {
        var indices: [Int]
        var width: CGFloat
        var height: CGFloat
    }

    /// Breaks items of the given sizes into rows that are at most `width` wide.
    /// An item that is wider than `width` is a row of its own and counts as `width` wide.
    static func rows(of sizes: [CGSize], width: CGFloat, spacing: CGFloat) -> [Row] {
        var rows: [Row] = []
        for (index, size) in sizes.enumerated() {
            let itemWidth = min(size.width, width)
            if var last = rows.last, last.width + spacing + itemWidth <= width {
                last.indices.append(index)
                last.width += spacing + itemWidth
                last.height = max(last.height, size.height)
                rows[rows.count - 1] = last
            } else {
                rows.append(Row(indices: [index], width: itemWidth, height: size.height))
            }
        }
        return rows
    }
}
