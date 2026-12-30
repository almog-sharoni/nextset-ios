import SwiftUI

/// A row whose parts share the width by weight, such as weight and reps at 1.32 : 1.
///
/// ```swift
/// FlexRow(spacing: 14) {
///     weight.flex(1.32)
///     reps
/// }
/// ```
///
/// Every part has the weight 1 unless `flex(_:)` says otherwise. The order follows the reading direction.
struct FlexRow: Layout {
    var spacing: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 362, height: 0)).width
        let heights = zip(subviews, widths(width, subviews)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: proposal.height)).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(bounds.width, subviews)) {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }

    private func widths(_ width: CGFloat, _ subviews: Subviews) -> [CGFloat] {
        let parts = subviews.map { $0[FlexKey.self] }
        let whole = max(parts.reduce(0, +), 0.001)
        let room = max(width - spacing * CGFloat(max(subviews.count - 1, 0)), 0)
        return parts.map { room * $0 / whole }
    }
}

private struct FlexKey: LayoutValueKey {
    static let defaultValue: CGFloat = 1
}

extension View {
    /// The weight of this part in a ``FlexRow``.
    func flex(_ weight: CGFloat) -> some View {
        layoutValue(key: FlexKey.self, value: weight)
    }
}
