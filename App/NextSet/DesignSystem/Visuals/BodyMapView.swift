import BodyMapKit
import LiftCore
import SwiftUI

/// The front and the back of the body, each muscle tinted by the number of working sets.
///
/// ```swift
/// @State private var selected: MuscleGroup?
///
/// Card {
///     BodyMapView(sets: [.chest: 14, .back: 17], selection: $selected)
/// }
/// ```
///
/// Tap a muscle, or its row, to select it; tap it again to clear. The legend and the numbers belong to the map: the tint
/// alone says nothing. `sets` counts by the main muscle group of each exercise (warm-ups and helping muscles left out);
/// the screen says so. Groups that are missing count as 0.
struct BodyMapView: View {
    private let sets: [MuscleGroup: Int]
    @Binding private var selection: MuscleGroup?
    private let showsNumbers: Bool
    private let isSelectable: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var swatch: CGFloat = 14

    /// - Parameters:
    ///   - sets: Working sets per muscle group.
    ///   - selection: The selected group; leave it out for a map that only shows.
    ///   - showsNumbers: `false` leaves out the rows with the numbers. Then show the numbers yourself.
    init(sets: [MuscleGroup: Int], selection: Binding<MuscleGroup?>? = nil, showsNumbers: Bool = true) {
        self.sets = sets
        _selection = selection ?? .constant(nil)
        isSelectable = selection != nil
        self.showsNumbers = showsNumbers
    }

    /// The groups on the map, most sets first; the same number in the order of the library.
    static func ordered(_ sets: [MuscleGroup: Int]) -> [MuscleGroup] {
        MuscleGroup.allCases.filter { $0 != .other }.enumerated()
            .sorted { (-(sets[$0.element] ?? 0), $0.offset) < (-(sets[$1.element] ?? 0), $1.offset) }
            .map(\.element)
    }

    private var colors: VisualColors { VisualColors(colorScheme, contrast) }

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            HStack(alignment: .top, spacing: Theme.Spacing.m) {
                side(.front, caption: "Front view")
                side(.back, caption: "Back view")
            }
            .frame(maxWidth: 420)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Muscle map"))
            .accessibilityValue(Text(verbatim: summary))
            .accessibilityIdentifier("bodyMap")
            legend
            if showsNumbers { numbers }
        }
        .frame(maxWidth: .infinity)
    }

    private func side(_ view: BodyView, caption: LocalizedStringKey) -> some View {
        VStack(spacing: Theme.Spacing.xs) {
            BodyFigure(
                picture: BodyPicture(view: view, colors: colors, fills: fills, outlined: outlined),
                onTap: isSelectable ? { muscle in select(muscle.group) } : nil
            )
            Text(caption)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var fills: [BodyMuscle: UInt32] {
        var result: [BodyMuscle: UInt32] = [:]
        for (group, count) in sets where count > 0 {
            for muscle in BodyMuscle.lit(by: group) {
                result[muscle] = colors.rgb(WeeklySetsStep(sets: count))
            }
        }
        return result
    }

    private var outlined: Set<BodyMuscle> {
        selection.map { Set(BodyMuscle.lit(by: $0)) } ?? []
    }

    private var summary: String {
        let trained = Self.ordered(sets).filter { sets[$0] ?? 0 > 0 }
        guard !trained.isEmpty else { return String(localized: "\(0) sets", bundle: .appLanguage) }
        return trained
            .map { "\($0.displayName()): \(String(localized: "\(sets[$0] ?? 0) sets", bundle: .appLanguage))" }
            .formatted(.list(type: .and, width: .narrow).locale(AppLanguage.locale))
    }

    private func select(_ group: MuscleGroup) {
        selection = selection == group ? nil : group
    }

    // MARK: Legend and numbers

    /// The five steps, in as many rows as the text size needs.
    private var legend: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: swatch + (dynamicTypeSize.isAccessibilitySize ? 120 : 44)), spacing: Theme.Spacing.xs)], spacing: Theme.Spacing.xs) {
            ForEach(WeeklySetsStep.allCases, id: \.self) { step in
                HStack(spacing: Theme.Spacing.xxs + 2) {
                    tint(step)
                    Text(verbatim: LTR.isolate(step.label))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func tint(_ step: WeeklySetsStep) -> some View {
        RoundedRectangle(cornerRadius: swatch * 0.25, style: .continuous)
            .fill(Color(rgb: colors.rgb(step)))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: swatch * 0.25, style: .continuous).strokeBorder(Theme.ink, lineWidth: 1)
                }
            }
            .frame(width: swatch, height: swatch)
    }

    private var numbers: some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: Theme.Spacing.xxs),
            count: dynamicTypeSize >= .xxxLarge ? 1 : 2
        )
        return LazyVGrid(columns: columns, spacing: 0) {
            ForEach(Self.ordered(sets), id: \.self) { group in
                Group {
                    if isSelectable {
                        Button { select(group) } label: { row(group) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selection == group ? .isSelected : [])
                    } else {
                        row(group)
                            .accessibilityElement(children: .ignore)
                    }
                }
                .accessibilityLabel(Text(verbatim: group.displayName()))
                .accessibilityValue(Text("\(sets[group] ?? 0) sets"))
                .accessibilityIdentifier("bodyMap.\(group.rawValue)")
            }
        }
    }

    private func row(_ group: MuscleGroup) -> some View {
        let count = sets[group] ?? 0
        return HStack(spacing: Theme.Spacing.xs) {
            tint(WeeklySetsStep(sets: count))
            Text(verbatim: group.displayName())
                .font(.subheadline)
                .fontWeight(selection == group ? .bold : .regular)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Text(verbatim: "\(count)")
                .font(.system(.body, design: .rounded).monospacedDigit())
        }
        .padding(.horizontal, Theme.Spacing.xs)
        .frame(minHeight: Theme.Size.minHitTarget)
        .background(selection == group ? Theme.soft : .clear, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
        .contentShape(.rect)
    }
}

/// One view of the body, as large as its width allows.
private struct BodyFigure: View {
    let picture: BodyPicture
    var onTap: ((BodyMuscle) -> Void)?

    @State private var size = CGSize.zero

    /// Half of a finger in points: a tap beside a small muscle still finds it.
    private static let tolerance = 16.0

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / BodyMap.width, size.height / BodyMap.height)
            picture.draw(in: context, transform: CGAffineTransform(scaleX: scale, y: scale), ink: Theme.ink)
        }
        .aspectRatio(BodyMap.width / BodyMap.height, contentMode: .fit)
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        .contentShape(.rect)
        .onTapGesture(coordinateSpace: .local) { point in
            guard let onTap, size.width > 0 else { return }
            let scale = size.width / BodyMap.width
            let hit = BodyMap.muscle(
                at: VectorPoint(point.x / scale, point.y / scale),
                in: picture.view,
                tolerance: Self.tolerance / scale
            )
            if let hit { onTap(hit) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The muscles of a workout: a small front and back view, and the names.
///
/// ```swift
/// Card {
///     MusclesStrip(day.items.map { ExerciseVisual(library[$0.exerciseID]!) })
/// }
/// ```
///
/// A muscle that is a main one in any exercise is not listed as a helping one again. Draws nothing without muscles.
struct MusclesStrip: View {
    private let focus: MuscleFocus

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .subheadline) private var swatch: CGFloat = 12

    init(_ exercises: [ExerciseVisual]) {
        self.init(focus: .merged(exercises.map(\.focus)))
    }

    init(focus: MuscleFocus) {
        self.focus = focus
    }

    var body: some View {
        if !focus.main.isEmpty {
            let colors = VisualColors(colorScheme, contrast)
            AdaptiveStack(spacing: Theme.Spacing.m) {
                HStack(spacing: Theme.Spacing.xxs) {
                    BodyFigure(picture: BodyPicture(view: .front, colors: colors, fills: focus.fills(colors)))
                    BodyFigure(picture: BodyPicture(view: .back, colors: colors, fills: focus.fills(colors)))
                }
                .frame(width: 104, height: 100)
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    line("Main muscles", focus.main, colors.rgb(.workingMusclePrimary))
                    if !focus.helping.isEmpty {
                        line("Also working", focus.helping, colors.rgb(.workingMuscleSecondary))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("musclesStrip")
        }
    }

    private func line(_ title: LocalizedStringKey, _ muscles: [BodyMuscle], _ rgb: UInt32) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Theme.Spacing.xxs + 2) {
                RoundedRectangle(cornerRadius: swatch * 0.25, style: .continuous)
                    .fill(Color(rgb: rgb))
                    .frame(width: swatch, height: swatch)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            Text(verbatim: MuscleText.list(muscles))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension MuscleFocus {
    /// The muscles of several exercises together, in the order of the map.
    static func merged(_ all: [MuscleFocus]) -> MuscleFocus {
        let main = Set(all.flatMap(\.main)), helping = Set(all.flatMap(\.helping)).subtracting(main)
        return MuscleFocus(main: BodyMuscle.allCases.filter(main.contains), helping: BodyMuscle.allCases.filter(helping.contains))
    }
}

#Preview("Muscle map") {
    @Previewable @State var selected: MuscleGroup? = .chest
    ScrollView {
        VStack(spacing: Theme.Spacing.m) {
            BodyMapView(sets: [.chest: 14, .back: 17, .quads: 12, .biceps: 8, .abs: 3], selection: $selected)
            MusclesStrip(ExerciseVisual.choices.prefix(4).map { ExerciseVisual($0) })
        }
        .padding()
    }
    .screenBackground()
}
