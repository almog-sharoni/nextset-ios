import LiftCore
import LiftData
import SwiftUI

/// One exercise of the library (docs/DESIGN.md 4.6): its fields, ready to edit, a link to its progress,
/// the workout days of the plan that use it, and archive, restore and delete.
///
/// Every change is stored at once. A field that cannot be stored (a blank name, a name that is taken,
/// a minimum above the maximum, a weight step that is no number) says so under itself and keeps its
/// stored value until it is right; the other fields are stored all the same.
///
/// **Archive** hides the exercise from the pickers and keeps its history; the Undo toast takes it back.
/// **Delete** is offered only for an exercise without history and goes through the undo service.
///
/// The view is pushed with ``LibraryRoute/exercise(_:)``. Identifiers for UI tests:
/// `screen.library.exercise` (the form), `libraryExercise.archivedNote`, `libraryExercise.progress`,
/// `libraryExercise.planUse.<plan item UUID>`, `libraryExercise.notInPlan`, `libraryExercise.archive`,
/// `libraryExercise.restore`, `libraryExercise.delete`, `libraryExercise.error`, and those of
/// ``ExerciseFormSections``.
struct LibraryExerciseView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The exercise (`ExerciseRecord.id`).
    let exerciseID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var exercise: ExerciseRecord?
    @State private var draft: ExerciseDraft?
    @State private var problems: [ExerciseDraft.Problem] = []
    @State private var hasHistory = false
    @State private var planUses: [ExercisePlanUse] = []
    @State private var loadFailure: (any Error)?
    @State private var saveFailure: (any Error)?
    @State private var hasLoaded = false
    /// `true` once the exercise was deleted here and the screen is on its way out.
    @State private var isClosing = false
    @FocusState private var focus: ExerciseFormSections.Field?

    var body: some View {
        content
            .navigationTitle(Text(verbatim: exercise?.name ?? ""))
            .navigationBarTitleDisplayMode(.inline)
            // Reads when the screen appears and whenever the library, the plans or the workouts changed.
            .task(id: Reload(changes: services.changes)) {
                load()
            }
            .onChange(of: draft) { old, _ in
                // The first value comes from the store; only what the user changes is stored.
                if old != nil {
                    save()
                }
            }
            .onChange(of: settings.weightUnit) { old, new in
                draft?.showStep(in: new, insteadOf: old)
            }
    }

    @ViewBuilder
    private var content: some View {
        if let loadFailure {
            ErrorState(loadFailure) { load() }
        } else if let exercise, draft != nil {
            form(exercise)
        } else if hasLoaded {
            EmptyState(
                systemImage: "questionmark.folder",
                title: "Exercise not found",
                message: "It may have been deleted."
            )
        } else {
            Color.clear
        }
    }

    private func form(_ exercise: ExerciseRecord) -> some View {
        Form {
            if exercise.isArchived {
                Section {
                    ReasonLine(.info, text: "Archived. Hidden from the exercise pickers; the history stays.")
                        .accessibilityIdentifier("libraryExercise.archivedNote")
                }
            }
            if let saveFailure {
                Section {
                    ReasonLine(.warning, verbatim: LibraryText.saveFailure(saveFailure))
                        .accessibilityIdentifier("libraryExercise.error")
                }
            }

            ExerciseFormSections(
                draft: Binding(
                    get: { draft ?? ExerciseDraft(exercise, unit: settings.weightUnit) },
                    set: { draft = $0 }
                ),
                problems: problems,
                unit: settings.weightUnit,
                focus: $focus
            )

            Section {
                NavigationLink(value: LibraryRoute.progress(exercise.id)) {
                    Label {
                        Text("Progress and history", comment: "Library: row of an exercise that opens its progress screen")
                    } icon: {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                    // Without the icon at accessibility sizes, so that no word is broken apart.
                    .labelStyle(AccessibleTitleLabelStyle(titleOnly: dynamicTypeSize.isAccessibilitySize))
                }
                .accessibilityIdentifier("libraryExercise.progress")
            }

            planSection

            actionsSection(exercise)
        }
        .scrollDismissesKeyboard(.interactively)
        .exerciseFormKeyboard(focus: $focus)
        .accessibilityIdentifier("screen.library.exercise")
    }

    private var planSection: some View {
        Section {
            if planUses.isEmpty {
                Text("Not in any workout day", comment: "Library: shown for an exercise that no day of a plan uses")
                    .foregroundStyle(.secondary)
                    .frame(minHeight: Theme.Size.minHitTarget)
                    .accessibilityIdentifier("libraryExercise.notInPlan")
            } else {
                ForEach(planUses) { use in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        PlateBadge(use.dayName, colorHex: use.dayColorHex)
                        Text(verbatim: LibraryText.caption(of: use))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("libraryExercise.planUse.\(use.id.uuidString)")
                }
            }
        } header: {
            Text("In your plan", comment: "Library: header of the list of workout days that use an exercise")
        }
    }

    private func actionsSection(_ exercise: ExerciseRecord) -> some View {
        Section {
            if exercise.isArchived {
                Button {
                    setArchived(false)
                } label: {
                    Label {
                        Text("Restore from archive", comment: "Library: button that makes an archived exercise active again")
                    } icon: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                }
                .accessibilityIdentifier("libraryExercise.restore")
            } else {
                Button {
                    setArchived(true)
                } label: {
                    Label {
                        Text("Archive", comment: "Library: button that archives an exercise")
                    } icon: {
                        Image(systemName: "archivebox")
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                }
                .accessibilityIdentifier("libraryExercise.archive")
            }
            if !hasHistory {
                Button(role: .destructive) {
                    delete()
                } label: {
                    Label {
                        Text("Delete exercise", comment: "Library: button that deletes an exercise without history")
                    } icon: {
                        Image(systemName: "trash")
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                }
                .accessibilityIdentifier("libraryExercise.delete")
            }
        } footer: {
            if hasHistory {
                Text(
                    "An archived exercise is hidden from the exercise pickers. This exercise has history, so it can be archived but not deleted.",
                    comment: "Library: explanation below the archive button of an exercise with history"
                )
            } else {
                Text(
                    "An archived exercise is hidden from the exercise pickers. Deleting also removes it from the plan.",
                    comment: "Library: explanation below the archive and delete buttons of an exercise without history"
                )
            }
        }
    }

    // MARK: Reading and storing

    private func load() {
        guard !isClosing else { return }
        do {
            let stored = try services.exercises.exercise(id: exerciseID)
            exercise = stored
            if let stored {
                hasHistory = try services.exercises.usage(of: exerciseID).hasHistory
                planUses = LibraryList.planUses(of: exerciseID, in: try services.plans.plans())
                if draft == nil {
                    // The draft is made once: later reads must not overwrite what is being typed.
                    let first = ExerciseDraft(stored, unit: settings.weightUnit)
                    problems = try first.problems(in: services.exercises, excluding: exerciseID, unit: settings.weightUnit)
                    draft = first
                }
            }
            loadFailure = nil
        } catch {
            loadFailure = error
        }
        hasLoaded = true
    }

    private func save() {
        guard let draft, exercise != nil else { return }
        do {
            let result = try draft.save(
                to: exerciseID,
                in: services.exercises,
                unit: settings.weightUnit,
                now: services.now()
            )
            exercise = result.exercise
            problems = result.problems
            saveFailure = nil
        } catch {
            saveFailure = error
        }
    }

    private func setArchived(_ isArchived: Bool) {
        do {
            let now = services.now()
            let stored = try services.exercises.setArchived(isArchived, exercise: exerciseID, now: now)
            exercise = stored
            if isArchived {
                // Archiving takes the exercise out of the pickers, so it is offered back like a delete.
                let appServices = services
                let id = exerciseID
                appServices.undo.register(kind: .archivedExercise, snapshots: [.exercise(stored)], now: now) { undoTime in
                    _ = try appServices.exercises.setArchived(false, exercise: id, now: undoTime)
                }
            } else if services.undo.pending?.kind == .archivedExercise,
                      services.undo.pending?.snapshots.first?.recordID == exerciseID {
                // Restored by hand: the toast has nothing left to undo.
                services.undo.dismiss()
            }
            saveFailure = nil
        } catch {
            saveFailure = error
        }
    }

    private func delete() {
        do {
            _ = try services.exercises.remove(exerciseID, now: services.now(), undo: services.undo)
            isClosing = true
            dismiss()
        } catch {
            saveFailure = error
        }
    }

    /// What the screen depends on.
    private struct Reload: Equatable {
        var exercises: Int
        var plans: Int
        var history: Int
        var openWorkout: Int

        @MainActor
        init(changes: StoreChanges) {
            exercises = changes.exercises
            plans = changes.plans
            history = changes.history
            openWorkout = changes.openWorkout
        }
    }
}

#Preview("Exercise of the library") {
    NavigationStack {
        LibraryExerciseView(exerciseID: UUID())
    }
    .shellPreviewEnvironment()
}

/// A label that drops its icon when there is no room for it.
private struct AccessibleTitleLabelStyle: LabelStyle {
    let titleOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if titleOnly {
            configuration.title
        } else {
            Label {
                configuration.title
            } icon: {
                configuration.icon
            }
        }
    }
}
