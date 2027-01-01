import BodyMapKit
import LiftCore
import SwiftUI

/// A part of the body as people call it: the eight numbers beside the body map (docs/DESIGN.md 6.3).
enum BodyPart: String, CaseIterable, Identifiable, Sendable {
    case shoulders, chest, abs, thighs, back, arms, backThighs, calves

    var id: String { rawValue }

    /// The order of the filter chips: what people look for most stands first. (`allCases` goes around the two bodies.)
    static let filterOrder: [BodyPart] = [.chest, .back, .shoulders, .arms, .thighs, .backThighs, .calves, .abs]

    /// The muscle groups whose sets count for this part. The buttocks belong to none; they are only coloured.
    var groups: [MuscleGroup] {
        switch self {
        case .shoulders: [.shoulders, .sideDelts, .rearDelts]
        case .chest: [.chest]
        case .abs: [.abs]
        case .thighs: [.quads]
        case .back: [.back]
        case .arms: [.biceps, .triceps, .forearms]
        case .backThighs: [.hamstrings]
        case .calves: [.calves]
        }
    }

    /// The part an exercise with this main muscle is looked for under. The buttocks have no part of their own; their
    /// exercises stand with the back of the thighs. `nil` for ``MuscleGroup/other``.
    static func of(_ group: MuscleGroup) -> BodyPart? {
        group == .glutes ? .backThighs : allCases.first { $0.groups.contains(group) }
    }

    /// The everyday name of a muscle group in a sentence: "Thighs" for the quads, "Arms" for the biceps.
    static func name(of group: MuscleGroup, in language: DisplayLanguage = .app) -> String {
        guard group != .glutes, let part = of(group) else { return group.displayName(in: language) }
        return part.displayName(in: language)
    }

    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        return switch self {
        case .shoulders: String(localized: "Shoulders", bundle: bundle)
        case .chest: String(localized: "Chest", bundle: bundle)
        case .abs: String(localized: "Abs", bundle: bundle)
        case .thighs: String(localized: "Thighs", bundle: bundle)
        case .back: MuscleGroup.back.displayName(in: language)
        case .arms: String(localized: "Arms", bundle: bundle)
        case .backThighs: String(localized: "Back thighs", bundle: bundle)
        case .calves: String(localized: "Calves", bundle: bundle)
        }
    }

    /// The numbers beside the map from the sets per muscle group.
    static func sets(_ byGroup: [MuscleGroup: Int]) -> [BodyPart: Int] {
        Dictionary(uniqueKeysWithValues: allCases.map { part in (part, part.groups.reduce(0) { $0 + (byGroup[$1] ?? 0) }) })
    }

    /// Where the label stands (its first line, from the top of a map 270 high) and where its line ends on the body.
    fileprivate var place: (y: CGFloat, isBack: Bool, x: CGFloat, target: CGFloat) {
        switch self {
        case .shoulders: (30, false, 0.21, 0.25)
        case .chest: (88, false, 0.38, 0.27)
        case .abs: (146, false, 0.46, 0.415)
        case .thighs: (204, false, 0.36, 0.62)
        case .back: (42, true, 0.61, 0.31)
        case .arms: (100, true, 0.79, 0.37)
        case .backThighs: (178, true, 0.62, 0.65)
        case .calves: (232, true, 0.62, 0.80)
        }
    }
}

/// The body from the front and the back, each part in the strength of its sets, with the number beside it
/// (docs/DESIGN.md 4.2 BodyMap, 6.3).
///
/// ```swift
/// BodyNumbers(sets: setsByGroup)                                         // Progress: sets of the last 7 days
/// BodyNumbers(sets: setsByGroup, buttocks: 4) { showList = true } // tap: a list of the same numbers
/// ```
///
/// With `hidesZeros` a part without sets has no label and no line: with little data eight zeros would look like failure.
///
/// It stands on the page, never on a plate or a tint. It is 402 wide on the standard phone: give it no side margin. At
/// accessibility text sizes the numbers are a list below the map.
struct BodyNumbers: View {
    private let sets: [BodyPart: Int]
    private let buttocks: Int
    private let onTap: (() -> Void)?
    private let hidesZeros: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - sets: Done normal, drop and failure sets by the main muscle group of the exercise.
    ///   - buttocks: Sets that used the buttocks; they colour them and are never shown as a number.
    ///   - hidesZeros: Leave out the parts without sets, also in the list and for VoiceOver.
    init(sets: [MuscleGroup: Int], buttocks: Int = 0, hidesZeros: Bool = false, onTap: (() -> Void)? = nil) {
        self.sets = BodyPart.sets(sets)
        self.buttocks = buttocks
        self.hidesZeros = hidesZeros
        self.onTap = onTap
    }

    /// The parts that are named.
    static func shownParts(_ sets: [BodyPart: Int], hidesZeros: Bool) -> [BodyPart] {
        BodyPart.allCases.filter { !hidesZeros || (sets[$0] ?? 0) > 0 }
    }

    private var shown: [BodyPart] { Self.shownParts(sets, hidesZeros: hidesZeros) }

    /// A tap opens the list of the same numbers: not when there is none.
    private var tap: (() -> Void)? { shown.isEmpty ? nil : onTap }

    private static let height: CGFloat = 270

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: Theme.Spacing.m) {
                    // No numbers beside it: the two bodies take the whole width (drawing 92).
                    BodyMapPair(colors: VisualColors(colorScheme, contrast), fills: fills(VisualColors(colorScheme, contrast)))
                        .aspectRatio(BodyMapPair.aspectRatio, contentMode: .fit)
                        .padding(.horizontal, Theme.Spacing.margin)
                    BodyNumbersList(sets: sets, hidesZeros: hidesZeros)
                        .padding(.horizontal, Theme.Spacing.margin)
                }
            } else {
                map
                    .contentShape(.rect)
                    .onTapGesture { tap?() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Sets in the last 7 days", comment: "VoiceOver label of the body map; the numbers follow"))
                    .accessibilityValue(Text(verbatim: spoken))
                    .accessibilityAddTraits(tap == nil ? [] : .isButton)
                    .accessibilityAction { tap?() }
            }
        }
        .accessibilityIdentifier("bodyNumbers")
    }

    private var spoken: String {
        shown.map { "\($0.displayName()) \(sets[$0] ?? 0)" }.joined(separator: ", ")
    }

    private var map: some View {
        let colors = VisualColors(colorScheme, contrast)
        // Always in left-to-right order: front, then back, as in the drawing and as in every language.
        return ZStack(alignment: .top) {
            BodyMapPair(colors: colors, fills: fills(colors))
                .frame(height: Self.height)
            GeometryReader { geometry in
                leaders(width: geometry.size.width)
                ForEach(shown) { part in
                    label(part, width: geometry.size.width)
                }
            }
        }
        .frame(height: Self.height + 4)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func fills(_ colors: VisualColors) -> [BodyMuscle: UInt32] {
        var result: [BodyMuscle: UInt32] = [:]
        for part in BodyPart.allCases {
            let count = sets[part] ?? 0
            for muscle in part.groups.flatMap({ BodyMuscle.lit(by: $0) }) where count > 0 {
                // The forearms help everywhere: they stay pale, or the arms would look twice as busy.
                if muscle != .forearms { result[muscle] = colors.rgb(WeeklySetsStep(sets: count)) }
            }
        }
        if buttocks > 0 { result[.glutes] = colors.rgb(WeeklySetsStep(sets: buttocks)) }
        return result
    }

    /// The thin lines from the numbers to the muscles.
    private func leaders(width: CGFloat) -> some View {
        Canvas { context, _ in
            for part in shown {
                let place = part.place, bodyWidth = Self.height / 2
                let left = place.isBack ? width / 2 + 3 : width / 2 - 3 - bodyWidth
                let target = CGPoint(x: left + place.x * bodyWidth, y: place.target * Self.height)
                let y = place.y - 7
                var line = Path()
                line.move(to: CGPoint(x: place.isBack ? width - 54 : 54, y: y))
                line.addLine(to: CGPoint(x: place.isBack ? target.x + 12 : target.x - 12, y: y))
                line.addLine(to: target)
                context.stroke(line, with: .color(Theme.faint), lineWidth: 1.1)
                let dot = Path(ellipseIn: CGRect(x: target.x - 2.6, y: target.y - 2.6, width: 5.2, height: 5.2))
                context.fill(dot, with: .color(Theme.ink))
                context.stroke(dot, with: .color(Theme.page), lineWidth: 1.2)
            }
        }
        .accessibilityHidden(true)
    }

    private func label(_ part: BodyPart, width: CGFloat) -> some View {
        let place = part.place
        return VStack(alignment: place.isBack ? .trailing : .leading, spacing: -3) {
            Text(verbatim: "\(sets[part] ?? 0)")
                .font(.system(size: 23, weight: .regular, design: .rounded))
                .foregroundStyle(Theme.ink)
            Text(verbatim: part.displayName())
                .font(.system(size: 13, design: .rounded))
                .foregroundStyle(Theme.sub)
                .fixedSize()
        }
        // The first line of the number stands at `y`: 22 points of the label are above it.
        .frame(width: 90, alignment: place.isBack ? .trailing : .leading)
        .offset(x: place.isBack ? width - 90 - Theme.Spacing.margin : Theme.Spacing.margin, y: place.y - 22)
    }
}

/// The same numbers as a list: "Back 11 sets". For large text and for the sheet behind the map.
struct BodyNumbersList: View {
    /// From ``BodyPart/sets(_:)``.
    let sets: [BodyPart: Int]
    var hidesZeros = false

    var body: some View {
        VStack(spacing: 0) {
            let parts = BodyNumbers.shownParts(sets, hidesZeros: hidesZeros).sorted { (sets[$0] ?? 0) > (sets[$1] ?? 0) }
            ForEach(parts) { part in
                HStack {
                    Text(verbatim: part.displayName()).typeStyle(.body)
                    Spacer(minLength: Theme.Spacing.xs)
                    (sets[part] == 1 ? Text("1 set") : Text("\(sets[part] ?? 0) sets"))
                        .typeStyle(.sentence).foregroundStyle(Theme.sub)
                }
                .foregroundStyle(Theme.ink)
                .frame(minHeight: 52)
                .accessibilityElement(children: .combine)
                if part != parts.last { RowLine() }
            }
        }
    }
}

/// Front and back of the body side by side, 6 points apart, as high as the view. The muscles have the colours in `fills`.
///
/// The finish screen uses it with the colours of the workout:
///
/// ```swift
/// BodyMapPair(colors: colors, fills: MuscleFocus.merged(visuals.map(\.focus)).fills(colors)).frame(height: 240)
/// ```
struct BodyMapPair: View {
    /// Width over height of both bodies with the gap between them.
    static let aspectRatio: CGFloat = 2 * BodyMap.width / BodyMap.height + 0.02

    let colors: VisualColors
    let fills: [BodyMuscle: UInt32]

    var body: some View {
        Canvas { context, size in
            let scale = size.height / BodyMap.height, width = BodyMap.width * scale
            for (view, x) in [(BodyView.front, size.width / 2 - 3 - width), (.back, size.width / 2 + 3)] {
                BodyPicture(view: view, colors: colors, fills: fills)
                    .draw(in: context, transform: CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: x, ty: 0), ink: Theme.ink)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
