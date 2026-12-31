import SwiftUI

/// A row of a list with an exercise: round picture, name, second line, and what stands at the end (docs/DESIGN.md 4.2).
///
/// ```swift
/// ExerciseRow(visual, name: exercise.name, second: "3 sets of 12–15") { RowChevron() }
/// ExerciseRow(visual, name: exercise.name, second: "Now, set 2 of 3", isCurrent: true)
/// ```
///
/// Put it in a `Button`, or in a `List` with `plainRow()`. Between rows there is no line.
struct ExerciseRow<Trailing: View>: View {
    private let visual: ExerciseVisual
    private let name: String
    private let second: String?
    private let pictureSize: CGFloat
    private let isCurrent: Bool
    private let minHeight: CGFloat
    private let padding: CGFloat
    private let trailing: Trailing

    @Environment(\.workoutColors) private var colors

    /// - Parameters:
    ///   - name: Data: shown as entered.
    ///   - second: The second line, already put together.
    ///   - minHeight: Lower it, with `padding`, for the closer rows of a workout of the plan.
    init(
        _ visual: ExerciseVisual, name: String, second: String? = nil, pictureSize: CGFloat = 54, isCurrent: Bool = false,
        minHeight: CGFloat = Theme.Size.row, padding: CGFloat = 8, @ViewBuilder trailing: () -> Trailing
    ) {
        self.minHeight = minHeight
        self.padding = padding
        self.visual = visual
        self.name = name
        self.second = second
        self.pictureSize = pictureSize
        self.isCurrent = isCurrent
        self.trailing = trailing()
    }

    var body: some View {
        AdaptiveStack(spacing: 14) {
            PersonCircle(visual, size: pictureSize, isCurrent: isCurrent)
            HStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: name)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    if let second {
                        Text(verbatim: second)
                            .typeStyle(.second)
                            .foregroundStyle(Theme.sub)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
        }
        .padding(.vertical, padding)
        .frame(minHeight: minHeight)
        .padding(.horizontal, isCurrent ? 10 : 0)
        .background {
            if isCurrent { RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous).fill(colors.tint) }
        }
        .padding(.horizontal, isCurrent ? -10 : 0)
        .contentShape(.rect)
    }
}

extension ExerciseRow where Trailing == EmptyView {
    init(_ visual: ExerciseVisual, name: String, second: String? = nil, pictureSize: CGFloat = 54, isCurrent: Bool = false) {
        self.init(visual, name: name, second: second, pictureSize: pictureSize, isCurrent: isCurrent) { EmptyView() }
    }
}

/// The small arrow at the end of a row that opens something. It turns with the reading direction.
struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.faint)
            .accessibilityHidden(true)
    }
}

/// A row that opens something: a sentence, a second line and a value at the end; no picture.
///
/// ```swift
/// FactRow("15 of 16 workouts", second: "in the last 4 weeks")
/// FactRow("All exercises", value: "36", systemImage: "magnifyingglass")
/// ```
struct FactRow: View {
    private let title: Text
    private let second: Text?
    private let value: String?
    private let systemImage: String?
    private let showsChevron: Bool
    private let titleStyle: TypeStyle?

    @Environment(\.workoutColors) private var colors

    /// - Parameter showsChevron: `false` for a row that does something instead of opening it ("Add a workout").
    init(
        _ title: LocalizedStringResource, second: LocalizedStringResource? = nil, value: String? = nil, systemImage: String? = nil,
        showsChevron: Bool = true
    ) {
        self.title = Text(title)
        self.second = second.map { Text($0) }
        self.value = value
        self.systemImage = systemImage
        self.showsChevron = showsChevron
        titleStyle = nil
    }

    /// - Parameter titleStyle: ``TypeStyle/rowTitle`` for a row that stands among rows with a second line (drawing 30).
    init(
        verbatim title: String, second: String? = nil, value: String? = nil, systemImage: String? = nil,
        showsChevron: Bool = true, titleStyle: TypeStyle? = nil
    ) {
        self.titleStyle = titleStyle
        self.title = Text(verbatim: title)
        self.second = second.map { Text(verbatim: $0) }
        self.value = value
        self.systemImage = systemImage
        self.showsChevron = showsChevron
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(colors.text)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                title
                    .typeStyle(titleStyle ?? (second == nil ? .body : .rowTitle))
                    .foregroundStyle(Theme.ink)
                if let second {
                    second
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(verbatim: value)
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
            }
            if showsChevron { RowChevron() }
        }
        .padding(.vertical, 8)
        .frame(minHeight: second == nil ? 54 : 62)
        .contentShape(.rect)
    }
}

extension View {
    /// A row of a `List` that looks like the rest of the app: no line, no fill, the side margin of the screen. Use it on
    /// every row of a list with `.listStyle(.plain)`; holding to move, swiping and tapping stay as the system does them.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: Theme.Spacing.margin, bottom: 0, trailing: Theme.Spacing.margin))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}
