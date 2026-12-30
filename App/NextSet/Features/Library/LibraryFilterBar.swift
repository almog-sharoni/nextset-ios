import LiftCore
import SwiftUI

/// A row of chips that narrows a list to one muscle group: "All" and one chip per group, scrolling
/// sideways. One tap chooses a group; a second tap on it, or "All", shows every group again.
///
/// The chosen chip is filled and carries the selected trait. Identifiers for UI tests:
/// `<prefix>.all` and `<prefix>.<raw value of the group>`.
struct MuscleGroupChips: View {
    /// The groups to offer, in display order.
    let groups: [MuscleGroup]
    @Binding var selection: MuscleGroup?
    /// The first part of the chips' accessibility identifiers.
    let identifierPrefix: String

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Spacing.xs) {
                Chip("All", isSelected: selection == nil) {
                    selection = nil
                }
                .accessibilityLabel(Text("All muscle groups", comment: "VoiceOver: the filter chip that shows every muscle group"))
                .accessibilityIdentifier("\(identifierPrefix).all")

                ForEach(groups, id: \.self) { group in
                    Chip(verbatim: group.displayName(), isSelected: selection == group) {
                        selection = selection == group ? nil : group
                    }
                    .accessibilityIdentifier("\(identifierPrefix).\(group.rawValue)")
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
        }
        .scrollIndicators(.hidden)
    }
}

/// The filters of the exercise library: muscle group chips, an equipment menu and a switch that shows
/// archived exercises. An active filter is filled and names its value; "Clear filters" appears as soon
/// as one is active.
///
/// Identifiers for UI tests: `library.filter.muscle.<all|raw value>`, `library.filter.equipment`,
/// `library.filter.archived`, `library.filter.clear`.
struct LibraryFilterBar: View {
    @Binding var filter: LibraryFilter
    /// The muscle groups to offer.
    let muscleGroups: [MuscleGroup]
    /// The equipment to offer.
    let equipment: [Equipment]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            MuscleGroupChips(groups: muscleGroups, selection: $filter.muscleGroup, identifierPrefix: "library.filter.muscle")

            ScrollView(.horizontal) {
                HStack(spacing: Theme.Spacing.xs) {
                    equipmentMenu

                    Chip(
                        "Archived",
                        systemImage: filter.showsArchived ? "checkmark" : "archivebox",
                        isSelected: filter.showsArchived
                    ) {
                        filter.showsArchived.toggle()
                    }
                    .accessibilityLabel(Text("Show archived exercises", comment: "VoiceOver: the filter chip that adds archived exercises to the library list"))
                    .accessibilityIdentifier("library.filter.archived")

                    if filter.hasFilters {
                        Button {
                            filter.muscleGroup = nil
                            filter.equipment = nil
                            filter.showsArchived = false
                        } label: {
                            Text("Clear filters", comment: "Library: button that removes every filter")
                                .font(.subheadline)
                                .padding(.horizontal, Theme.Spacing.xs)
                                .frame(minHeight: Theme.Size.minHitTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("library.filter.clear")
                    }
                }
                .padding(.horizontal, Theme.Spacing.m)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, Theme.Spacing.xs)
    }

    private var equipmentMenu: some View {
        Menu {
            Picker(selection: $filter.equipment) {
                Text("All equipment", comment: "Library: the choice of the equipment filter that shows every kind")
                    .tag(Equipment?.none)
                ForEach(equipment, id: \.self) { kind in
                    Text(verbatim: kind.displayName())
                        .tag(Equipment?.some(kind))
                }
            } label: {
                Text("Equipment", comment: "Exercise editor and library filter: what an exercise is done with")
            }
        } label: {
            MenuChipLabel(
                title: filter.equipment.map { Text(verbatim: $0.displayName()) }
                    ?? Text("Equipment", comment: "Exercise editor and library filter: what an exercise is done with"),
                isSelected: filter.equipment != nil
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Equipment", comment: "Exercise editor and library filter: what an exercise is done with"))
        .accessibilityValue(
            filter.equipment.map { Text(verbatim: $0.displayName()) }
                ?? Text("All equipment", comment: "Library: the choice of the equipment filter that shows every kind")
        )
        .accessibilityIdentifier("library.filter.equipment")
    }
}

/// The label of a menu that looks like a ``Chip``: the title with a small arrow, filled when a value
/// is chosen. (The design system has no chip that opens a menu.)
private struct MenuChipLabel: View {
    let title: Text
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            title
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .font(.subheadline.weight(isSelected ? .semibold : .regular))
        .padding(.horizontal, Theme.Spacing.m)
        .frame(minWidth: Theme.Size.minHitTarget, minHeight: Theme.Size.minHitTarget)
        .foregroundStyle(isSelected ? Theme.onInk : Theme.ink)
        .background(isSelected ? Theme.ink : Theme.fill, in: Capsule())
        .contentShape(Capsule())
    }
}

#Preview("Library filters") {
    @Previewable @State var filter = LibraryFilter(muscleGroup: .chest, equipment: .machine)
    LibraryFilterBar(filter: $filter, muscleGroups: MuscleGroup.allCases, equipment: Equipment.allCases)
}
