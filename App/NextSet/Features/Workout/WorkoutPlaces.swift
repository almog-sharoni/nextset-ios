import LiftCore
import SwiftUI
import UIKit

/// The places of the page around the print block that only the page needs (contract 2, 3.2, 3.4, 12). What belongs to the
/// block itself is in ``PrintGeometry``. Everything is counted from the upper left corner of the glass, also in Hebrew.
struct WorkoutPlaces: Equatable, Sendable {
    /// The smallest width that is laid out. A phone with larger display shows the same, drawn smaller.
    static let leastWidth = 375.0
    /// The side margin of this screen.
    static let margin = 24.0

    let block: PrintGeometry

    var width: Double { block.width }
    var height: Double { block.height }
    var isLargeText: Bool { block.isLargeText }
    /// The room between the margins.
    var room: Double { width - 2 * Self.margin }

    private func mix(_ small: Double, _ large: Double) -> Double { small + (large - small) * block.tallness }

    // MARK: The line with the weight, on the block

    /// The middle of the digits.
    var weightRow: Double { block.weightBase - 0.364 * block.weightSize }
    /// Top of the name of the next exercise, above the weight; without a weight it stands lower.
    func nextTop(hasWeight: Bool) -> Double { hasWeight ? block.nextTop : block.weightBase - 24 }
    /// A finger finds that name from here on, 44 high.
    func nextZone(hasWeight: Bool) -> Double { hasWeight ? block.nextTargetTop : block.weightBase - 36 }
    /// The figure of the next exercise stands on the block, at most this large.
    var nextFigure: CGSize { CGSize(width: mix(62, 92), height: min(mix(105, 138), block.edge - block.startTop - block.startTargetHeight)) }

    // MARK: The top

    /// The small line under the name.
    var statusTop: Double { block.nameTop + 28 }
    /// The person stands between the name and the weight; below the small line when there is one.
    func figure(hasStatus: Bool, hasWeight: Bool) -> CGRect {
        let top = block.nameTop + (hasStatus ? 50 : mix(33, 36))
        let bottom = hasWeight ? block.weightTop - mix(18, 26) : block.edge - mix(56, 70)
        return CGRect(x: 22, y: top, width: width - 44, height: max(bottom - top, 40))
    }

    // MARK: The end

    var summaryTop: Double { block.nameTop + mix(34, 46) }
    var summarySize: Double { mix(46, 60) }
    /// Height of "Finish", with the room below it.
    var finishHeight: Double { mix(88, 96) + block.bottom }
    /// The question about the last set, above it.
    var endQuestionHeight: Double { mix(108, 122) }
}

/// Words of the workout grow with the text size of the phone, but only by a third: they are large already, and the smallest
/// phone has no room for more.
@propertyWrapper
struct WordScale: DynamicProperty {
    @ScaledMetric(relativeTo: .title2) private var scale: CGFloat = 1

    var wrappedValue: CGFloat { min(max(scale, 0.9), 1.33) }
}

/// The font size at which one line of text fits a width. Nothing on this screen shrinks by itself: the size is known before.
@MainActor
enum WordFit {
    private struct Key: Hashable {
        let text: String
        let weight: CGFloat
    }

    private static var widths: [Key: CGFloat] = [:]

    /// The width of `text` at `size`.
    static func width(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular) -> CGFloat {
        let key = Key(text: text, weight: weight.rawValue)
        if let known = widths[key] { return known * size / 100 }
        let plain = UIFont.systemFont(ofSize: 100, weight: weight)
        let font = plain.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 100) } ?? plain
        // Small letters are spaced a little wider than large ones: 4 % more is what 15 points need.
        let width = (text as NSString).size(withAttributes: [.font: font]).width * 1.04
        if widths.count > 500 { widths.removeAll() }
        widths[key] = width
        return width * size / 100
    }

    /// `size`, or as much less as it takes.
    static func size(_ text: String, _ size: CGFloat, weight: UIFont.Weight = .regular, in width: CGFloat) -> CGFloat {
        let wide = self.width(text, size: size, weight: weight)
        return wide > width ? size * width / wide : size
    }
}

extension View {
    /// Puts a view on the glass: `x` and `y` from its upper left corner, the same in Hebrew. The view itself keeps its
    /// reading direction.
    func onGlass(x: Double = 0, y: Double) -> some View { modifier(OnGlass(x: x, y: y)) }
}

private struct OnGlass: ViewModifier {
    let x: Double
    let y: Double
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        content
            .environment(\.layoutDirection, direction)
            // A stack that reads from the right would put a narrow view on its right side before it is moved.
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .offset(x: x, y: y)
            .environment(\.layoutDirection, .leftToRight)
    }
}

extension View {
    /// Stands on the line at `y` from the upper edge of the glass, `inset` from the side where reading begins. Takes no room.
    func onLine(_ y: Double, width: Double, inset: Double = 0, alignment: HorizontalAlignment = .leading) -> some View {
        Color.clear
            .frame(width: width, height: 0)
            .overlay(alignment: Alignment(horizontal: alignment, vertical: .top)) {
                fixedSize().padding(.leading, inset).alignmentGuide(.top) { $0[.firstTextBaseline] }
            }
            .offset(y: y)
    }
}

/// A word that is a button: no shape, it gets paler under the finger.
struct WordButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.45 : 1)
    }
}
