import SwiftUI

/// The small plate of a workout in the week, and in lists of past workouts (docs/DESIGN.md 4.2 WeekPlate). A ring and a
/// dot always mean "not done"; a full plate with a tick means done.
///
/// ```swift
/// WeekPlate(.done).workoutColors(WorkoutColors(hex: day.colorHex))
/// ```
struct WeekPlate: View {
    enum State: Sendable {
        /// Not done yet: outline and dot.
        case waiting
        /// Due today, or open: a thick ring.
        case today
        case done
    }

    private let state: State
    private let size: CGFloat

    @Environment(\.workoutColors) private var colors

    init(_ state: State, size: CGFloat = 26) {
        self.state = state
        self.size = size
    }

    var body: some View {
        let unit = size / 26
        ZStack {
            switch state {
            case .waiting:
                Circle().inset(by: 1.8 * unit).fill(colors.tint)
                Circle().inset(by: 1.8 * unit).stroke(colors.plate, lineWidth: 2.4 * unit)
                Circle().inset(by: 10 * unit).fill(colors.plate)
            case .today:
                Circle().inset(by: 4 * unit).stroke(colors.plate, lineWidth: 8 * unit)
            case .done:
                Circle().fill(colors.plate)
                Image(systemName: "checkmark")
                    .font(.system(size: 12 * unit, weight: .heavy))
                    .foregroundStyle(colors.onPlate)
            }
            // A pale plate, like the yellow one on white, gets an edge.
            Circle().strokeBorder(colors.plateEdge, lineWidth: 1.5)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The workouts of the week in a row (docs/DESIGN.md 6.1).
///
/// ```swift
/// WeekRow([
///     .init(id: day.id, colors: WorkoutColors(hex: day.colorHex), name: "Upper A", note: "Today", state: .today, spoken: "Upper A, today")
/// ]) { id in showList(id) }
/// ```
///
/// More than four scroll sideways. At accessibility text sizes the week is a list.
struct WeekRow: View {
    struct Day: Identifiable, Equatable, Sendable {
        let id: UUID
        var colors: WorkoutColors
        /// Data: shown as entered.
        var name: String
        /// "Wed", "Today", "Done", "Open", "Not done yet", "Any day".
        var note: String
        var state: WeekPlate.State
        /// What VoiceOver reads: "Upper B, Wednesday, not done".
        var spoken: String
        /// The identifier for UI tests; `week.<position>` when none is given.
        var identifier: String? = nil
    }

    private let days: [Day]
    private let onTap: (UUID) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ days: [Day], onTap: @escaping (UUID) -> Void) {
        self.days = days
        self.onTap = onTap
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                ForEach(days) { day in
                    button(day) {
                        HStack(spacing: Theme.Spacing.m) {
                            WeekPlate(day.state, size: 40).workoutColors(day.colors)
                            VStack(alignment: .leading, spacing: 0) { texts(day) }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Theme.Spacing.xs)
                        .frame(minHeight: Theme.Size.row)
                    }
                }
            }
        } else if days.count > 4 {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    // Four and a half fit, so that it shows that there is more.
                    ForEach(days) { day in column(day).containerRelativeFrame(.horizontal, count: 9, span: 2, spacing: 0) }
                }
            }
            .scrollIndicators(.hidden)
        } else {
            HStack(alignment: .top, spacing: 0) {
                ForEach(days) { day in column(day).frame(maxWidth: .infinity) }
            }
        }
    }

    private func column(_ day: Day) -> some View {
        button(day) {
            VStack(spacing: 1) {
                WeekPlate(day.state).workoutColors(day.colors)
                    .padding(.bottom, 4)
                texts(day)
            }
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .top)
        }
    }

    @ViewBuilder
    private func texts(_ day: Day) -> some View {
        let isToday = day.state == .today
        Text(verbatim: day.name)
            .typeStyle(TypeStyle(size: 15, line: 20, weight: isToday ? .semibold : .medium, growsWith: .subheadline))
            .foregroundStyle(Theme.ink)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.8)
        Text(verbatim: day.note)
            .typeStyle(TypeStyle(size: 13, line: 18, weight: isToday ? .medium : .regular, growsWith: .footnote))
            .foregroundStyle(isToday ? Theme.ink : Theme.sub)
            .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .center)
    }

    private func button<Label: View>(_ day: Day, @ViewBuilder label: () -> Label) -> some View {
        Button { onTap(day.id) } label: { label() }
            .buttonStyle(FadingButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: day.spoken))
            .accessibilityIdentifier(day.identifier ?? "week.\((days.firstIndex(of: day) ?? 0) + 1)")
    }
}

/// The bar of the week on rest days: one plate per workout, the biggest inside; a done one in its colour, a waiting one pale.
///
/// ```swift
/// Barbell([.init(colors: .red, isDone: true), .init(colors: .blue, isDone: false)])
///     .frame(height: 230)
/// ```
///
/// It fills the width of the screen from the leading edge: give it no side margin. Hidden from VoiceOver.
struct Barbell: View {
    struct Plate: Equatable, Sendable {
        var colors: WorkoutColors
        var isDone: Bool
    }

    private let plates: [Plate]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ plates: [Plate]) {
        self.plates = plates
    }

    var body: some View {
        // Up to 6 plates of 26 with 7 between them; more get narrower, so that the bar keeps its length.
        let count = max(plates.count, 1)
        let step: CGFloat = count <= 6 ? 33 : 198 / CGFloat(count)
        let width = step * 26 / 33
        let sleeve = 32 + step * CGFloat(count) + 44
        HStack(spacing: 0) {
            Rectangle().fill(Neutrals.Person.machine.color)
                .frame(width: 118, height: 14)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8).fill(Neutrals.Person.machine.color)
                    .frame(width: sleeve, height: 20)
                RoundedRectangle(cornerRadius: 6).fill(Neutrals.Person.machineDark.color)
                    .frame(width: 18, height: 52)
                    .offset(x: -6)
                ForEach(Array(plates.enumerated()), id: \.offset) { index, plate in
                    plateView(plate, width: width, height: height(index))
                        .offset(x: 32 + step * CGFloat(index))
                }
                RoundedRectangle(cornerRadius: 6).fill(Neutrals.Person.machineDark.color)
                    .frame(width: 16, height: 38)
                    .offset(x: 34 + step * CGFloat(count))
            }
            .frame(width: sleeve, alignment: .leading)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 196, alignment: .leading)
        .accessibilityHidden(true)
    }

    private func height(_ index: Int) -> CGFloat {
        let four: [CGFloat] = [196, 172, 150, 128]
        if plates.count <= 4 { return four[index] }
        return 196 - 84 * CGFloat(index) / CGFloat(plates.count - 1)
    }

    private func plateView(_ plate: Plate, width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(9, width * 0.35), style: .continuous)
            .fill(plate.isDone ? plate.colors.plate : plate.colors.waiting)
            .overlay {
                RoundedRectangle(cornerRadius: min(9, width * 0.35), style: .continuous)
                    .strokeBorder(plate.colors.plateEdge, lineWidth: 1.5)
            }
            .overlay(alignment: .leading) {
                if plate.isDone {
                    Capsule().fill(.white.opacity(0.22))
                        .frame(width: 3, height: max(height - 24, 0))
                        .padding(.leading, width * 6 / 26)
                }
            }
            .frame(width: width, height: height)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: plate.isDone)
    }
}
