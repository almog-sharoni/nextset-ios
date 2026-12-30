import SwiftUI

/// The type scale (docs/DESIGN.md 2.4). One family: the rounded system font.
///
/// ```swift
/// Text("Rest day").typeStyle(.title)
/// Text(verbatim: exercise.name).typeStyle(.body)          // 17 medium
/// Text(reason).typeStyle(.reason).foregroundStyle(Theme.sub)
/// ```
///
/// Every style except the three number styles grows with Dynamic Type. For a size of your own that is not in the table,
/// use a style and `minimumScaleFactor`, not a new font.
struct TypeStyle: Sendable {
    let size: CGFloat
    let line: CGFloat
    let weight: Font.Weight
    /// What it grows with; `nil` does not grow.
    let growsWith: Font.TextStyle?
    /// Letter spacing in parts of the size. Used for Latin text only; numbers always have it.
    let tracking: CGFloat
    var isNumber = false

    /// 40: the headline of a screen.
    static let title = TypeStyle(size: 40, line: 46, weight: .medium, growsWith: .largeTitle, tracking: -0.035)
    /// 36: the headline of Progress.
    static let progressTitle = TypeStyle(size: 36, line: 41, weight: .medium, growsWith: .largeTitle, tracking: -0.035)
    /// 34: the headline of a second-level screen.
    static let innerTitle = TypeStyle(size: 34, line: 40, weight: .medium, growsWith: .largeTitle, tracking: -0.035)
    /// 28: a title on a page that is not its headline.
    static let largeSheetTitle = TypeStyle(size: 28, line: 33, weight: .medium, growsWith: .title, tracking: -0.028)
    /// 26: the title of a sheet.
    static let sheetTitle = TypeStyle(size: 26, line: 31, weight: .medium, growsWith: .title, tracking: -0.028)
    /// 26: the name on the workout screen.
    static let exerciseName = TypeStyle(size: 26, line: 31, weight: .medium, growsWith: .title2, tracking: -0.028)
    /// 22: the same name when it needs more lines.
    static let longExerciseName = TypeStyle(size: 22, line: 26, weight: .medium, growsWith: .title2, tracking: -0.02)
    /// 22: small headings.
    static let heading = TypeStyle(size: 22, line: 27, weight: .medium, growsWith: .title2, tracking: -0.02)
    /// 19: important rows.
    static let rowTitle = TypeStyle(size: 19, line: 25, weight: .medium, growsWith: .title3, tracking: -0.015)
    /// 19 semibold: the main button.
    static let button = TypeStyle(size: 19, line: 24, weight: .semibold, growsWith: .title3, tracking: -0.01)
    /// 17 medium: everything else.
    static let body = TypeStyle(size: 17, line: 22, weight: .medium, growsWith: .body, tracking: -0.01)
    /// 17 regular: sentences.
    static let sentence = TypeStyle(size: 17, line: 22, weight: .regular, growsWith: .body, tracking: -0.01)
    /// 17 semibold: links and Undo.
    static let link = TypeStyle(size: 17, line: 22, weight: .semibold, growsWith: .body, tracking: -0.01)
    /// 16 regular: the sentence under the name, the line above the chips.
    static let reason = TypeStyle(size: 16, line: 21, weight: .regular, growsWith: .callout, tracking: -0.01)
    /// 15 regular: the second line of a row.
    static let second = TypeStyle(size: 15, line: 20, weight: .regular, growsWith: .subheadline, tracking: 0)
    /// 15 semibold: the title of a group.
    static let group = TypeStyle(size: 15, line: 20, weight: .semibold, growsWith: .subheadline, tracking: 0)
    /// 13 regular: day under a plate, legend, footers.
    static let small = TypeStyle(size: 13, line: 18, weight: .regular, growsWith: .footnote, tracking: 0)

    /// 36: the rest time.
    static let timer = TypeStyle(size: 36, line: 40, weight: .regular, growsWith: .largeTitle, tracking: -0.03, isNumber: true)
    /// 80: body weight, goal, minutes. Does not grow.
    static let bigNumber = TypeStyle(size: 80, line: 84, weight: .regular, growsWith: nil, tracking: -0.05, isNumber: true)
    /// 104: the weigh-in, the minutes of a walk. Does not grow. Weight and reps of a set are ``SetNumbers``.
    static let hugeNumber = setNumber(104)

    /// Weight and reps of a set at a fixed size.
    static func setNumber(_ size: CGFloat) -> TypeStyle {
        TypeStyle(size: size, line: size, weight: .regular, growsWith: nil, tracking: -0.05, isNumber: true)
    }

    /// The font at the standard text size, for places that take only a `Font`.
    var font: Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

private struct TypeStyleModifier: ViewModifier {
    let style: TypeStyle
    @ScaledMetric private var scale: CGFloat
    @Environment(\.locale) private var locale

    init(_ style: TypeStyle) {
        self.style = style
        _scale = ScaledMetric(wrappedValue: 1, relativeTo: style.growsWith ?? .body)
    }

    func body(content: Content) -> some View {
        let factor = style.growsWith == nil ? 1 : scale
        let isLatin = locale.language.characterDirection != .rightToLeft
        content
            .font(.system(size: style.size * factor, weight: style.weight, design: .rounded).monospacedDigit())
            .tracking(isLatin || style.isNumber ? style.size * factor * style.tracking : 0)
            .lineHeight(.exact(points: style.line * factor))
    }
}

extension View {
    /// Draws the text below in a style of the type scale.
    func typeStyle(_ style: TypeStyle) -> some View {
        modifier(TypeStyleModifier(style))
    }

    /// Wraps the text below into lines of about equal length, so that no single word is left alone (``BalancedText``).
    func balanced() -> some View {
        BalancedText { fixedSize(horizontal: false, vertical: true) }
    }
}

/// Splits a sentence so that its lines are about equally long, instead of leaving one word alone on the last line.
///
/// SwiftUI has no balanced wrapping: this offers the text its full width and then narrower ones, and keeps the
/// narrowest that needs no more lines.
struct BalancedText: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        guard let text = subviews.first else { return .zero }
        return text.sizeThatFits(ProposedViewSize(width: width(proposal.width, text), height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        guard let text = subviews.first else { return }
        text.place(at: bounds.origin, proposal: ProposedViewSize(width: width(bounds.width, text), height: nil))
    }

    private func width(_ offered: CGFloat?, _ text: LayoutSubview) -> CGFloat? {
        guard let offered, offered.isFinite, offered > 0 else { return offered }
        let height = text.sizeThatFits(ProposedViewSize(width: offered, height: nil)).height
        var low = offered * 0.5, high = offered
        for _ in 0..<7 {
            let middle = (low + high) / 2
            if text.sizeThatFits(ProposedViewSize(width: middle, height: nil)).height > height + 0.5 { low = middle } else { high = middle }
        }
        return high.rounded(.up)
    }
}
