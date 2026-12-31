import SwiftUI

/// One row of ``PlanReorderList``.
struct PlanReorderRow: Identifiable {
    let id: UUID
    let visual: ExerciseVisual?
    let name: String
    let second: String
    let colors: WorkoutColors
}

/// The mode "Change the order" (drawing 51c): rows with the system's handles; swiping and tapping are off. At the
/// accessibility text sizes the handles become two buttons, Move up and Move down.
///
/// Identifiers: `<prefix>.<index>`, at large text `<prefix>.<index>.up` and `.down`.
struct PlanReorderList<Footer: View>: View {
    typealias Row = PlanReorderRow

    let rows: [Row]
    let identifierPrefix: String
    let onMove: (IndexSet, Int) -> Void
    @ViewBuilder let footer: () -> Footer

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        List {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                view(row, at: index)
                    .plainRow()
                    .deleteDisabled(true)
            }
            .onMove(perform: dynamicTypeSize.isAccessibilitySize ? nil : onMove)
            footer()
                .plainRow()
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.page)
        .environment(\.editMode, .constant(dynamicTypeSize.isAccessibilitySize ? .inactive : .active))
    }

    @ViewBuilder
    private func view(_ row: Row, at index: Int) -> some View {
        let identifier = "\(identifierPrefix).\(index)"
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                label(row)
                    .accessibilityIdentifier(identifier)
                HStack(spacing: Theme.Spacing.s) {
                    RoundButton("Move \(row.name) up", systemImage: "arrow.up", size: 60) { move(index, by: -1) }
                        .disabled(index == 0)
                        .opacity(index == 0 ? 0.35 : 1)
                        .accessibilityIdentifier("\(identifier).up")
                    RoundButton("Move \(row.name) down", systemImage: "arrow.down", size: 60) { move(index, by: 1) }
                        .disabled(index == rows.count - 1)
                        .opacity(index == rows.count - 1 ? 0.35 : 1)
                        .accessibilityIdentifier("\(identifier).down")
                }
            }
            .padding(.vertical, Theme.Spacing.xs)
        } else {
            label(row)
                .accessibilityIdentifier(identifier)
        }
    }

    private func label(_ row: Row) -> some View {
        Group {
            if let visual = row.visual {
                ExerciseRow(visual, name: row.name, second: row.second, pictureSize: 52, minHeight: 64, padding: 6) {
                    EmptyView()
                }
            } else {
                FactRow(verbatim: row.name, second: row.second, showsChevron: false)
            }
        }
        .workoutColors(row.colors)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(row.name), \(row.second)"))
    }

    private func move(_ index: Int, by offset: Int) {
        onMove(IndexSet(integer: index), offset < 0 ? index - 1 : index + 2)
    }
}
