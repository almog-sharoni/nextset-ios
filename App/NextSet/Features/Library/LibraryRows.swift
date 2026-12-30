import LiftCore
import SwiftUI

/// One exercise in a list of the library or of the picker: the name, a caption with the equipment and
/// how the weight is counted, and marks for a custom and for an archived exercise.
///
/// The marks are an icon with a word, never a colour alone. VoiceOver reads the row as one element that
/// starts with the name.
struct LibraryExerciseRow: View {
    let exercise: ExerciseRecord
    /// `true` where the list is not grouped by muscle group, so that the caption names it.
    var showsMuscleGroup = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            // An exercise name is data: shown as typed, in any language.
            Text(verbatim: exercise.name)
                .font(.body)
                .foregroundStyle(.primary)
            Text(verbatim: LibraryText.caption(of: exercise, showsMuscleGroup: showsMuscleGroup))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if exercise.isCustom || exercise.isArchived {
                AdaptiveStack(spacing: Theme.Spacing.xs) {
                    if exercise.isCustom {
                        LibraryTag(.custom)
                    }
                    if exercise.isArchived {
                        LibraryTag(.archived)
                    }
                }
                .padding(.top, Theme.Spacing.xxs)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A small mark on an exercise: "Custom" or "Archived", with an icon.
struct LibraryTag: View {
    enum Kind: Sendable {
        /// Created by the user.
        case custom
        /// Hidden from the pickers, kept for its history.
        case archived

        var systemImage: String {
            switch self {
            case .custom: "person.fill"
            case .archived: "archivebox.fill"
            }
        }

        var title: LocalizedStringResource {
            switch self {
            case .custom:
                LocalizedStringResource("Custom", comment: "Library: mark on an exercise the user created")
            case .archived:
                LocalizedStringResource("Archived", comment: "Library: mark on an archived exercise, and the filter that shows archived exercises")
            }
        }
    }

    private let kind: Kind

    init(_ kind: Kind) {
        self.kind = kind
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.xxs) {
            Image(systemName: kind.systemImage)
                .imageScale(.small)
                .accessibilityHidden(true)
            Text(kind.title)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, Theme.Spacing.xs)
        .padding(.vertical, Theme.Spacing.xxs)
        .background(Theme.fill, in: Capsule())
    }
}

#Preview("Exercise rows") {
    List {
        LibraryExerciseRow(
            exercise: ExerciseRecord(
                name: "Incline Chest Press Machine", muscleGroup: .chest, equipment: .machine, loadType: .total,
                repMin: 10, repMax: 12, stepKg: 5, restSeconds: 120, updatedAt: .now
            )
        )
        LibraryExerciseRow(
            exercise: ExerciseRecord(
                name: "כפיפות מרפקים בכבל", muscleGroup: .biceps, equipment: .cable, loadType: .perHand,
                repMin: 10, repMax: 12, stepKg: 2.5, restSeconds: 90, isArchived: true, isCustom: true, updatedAt: .now
            ),
            showsMuscleGroup: true
        )
    }
}
