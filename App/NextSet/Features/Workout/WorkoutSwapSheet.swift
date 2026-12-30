import LiftCore
import LiftData
import SwiftUI

/// The swap list of one exercise of the workout (docs/DESIGN.md 4.2): exercises for the same muscle
/// group first, every candidate with its last result, and a search over the whole library.
///
/// The candidates come from the store (`WorkoutStore.swapCandidates`): exercises already in the workout
/// and archived ones are not offered, and floor exercises are hidden while "not feeling well" is on.
/// The swap changes this workout only; the plan stays as it is. An exercise with sets that are already
/// done is kept, and the new one is added after it.
///
/// Identifiers: `swap` (the list), `swap.row.<exercise uuid>`, `swap.cancel`.
struct WorkoutSwapSheet: View {
    let model: WorkoutScreenModel
    let entryID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var candidates: [SwapCandidate] = []
    @State private var hasLoaded = false
    @State private var failure: (any Error)?
    @State private var search = ""

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("Swap exercise", comment: "Title of the sheet that replaces an exercise of the workout"))
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: $search,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: Text("Search exercises", comment: "Prompt of the search field of the exercise picker")
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Cancel", comment: "Button: close a sheet without changing anything")
                        }
                        .accessibilityIdentifier("swap.cancel")
                    }
                }
        }
        // Reads when the sheet appears and again when the library or the workout changed.
        .task(id: Trigger(library: services.changes.exercises, workout: services.changes.openWorkout, history: services.changes.history)) {
            load()
        }
    }

    @ViewBuilder private var content: some View {
        let shown = candidates.filter { WorkoutLogic.matches(name: $0.exercise.name, search: search) }
        let sameGroup = shown.filter(\.isSameMuscleGroup)
        let others = shown.filter { !$0.isSameMuscleGroup }
        if let failure {
            ErrorState(failure) { load() }
        } else if hasLoaded, shown.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("No exercises found", comment: "Exercise picker: the search matched nothing")
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            } description: {
                if !search.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("Check the spelling or search for part of the name.", comment: "Exercise picker: hint under 'No exercises found'")
                }
            }
            .accessibilityIdentifier("swap.empty")
        } else {
            List {
                Section {
                    notes
                }
                if !sameGroup.isEmpty {
                    Section {
                        ForEach(sameGroup) { candidate in
                            row(candidate)
                        }
                    } header: {
                        Text("Same muscle group", comment: "Swap exercise: header of the exercises that train the same muscle group")
                    }
                }
                if !others.isEmpty {
                    Section {
                        ForEach(others) { candidate in
                            row(candidate)
                        }
                    } header: {
                        Text("Other exercises", comment: "Swap exercise: header of the exercises for other muscle groups")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .accessibilityIdentifier("swap")
        }
    }

    /// What is being replaced, and what the swap does and does not change.
    @ViewBuilder private var notes: some View {
        if let entry = model.entry(entryID) {
            let name = model.name(of: entry)
            ReasonLine(.info, verbatim: String(
                localized: "Instead of \(name), in this workout only. Your plan is not changed.",
                comment: "Swap exercise: explains what is replaced; the placeholder is the exercise name"
            ))
            if entry.sets.contains(where: \.isDone) {
                ReasonLine(.info, text: "The sets you already did stay. The new exercise is added after them.")
            }
        }
        if model.workout?.notFeelingWell == true {
            ReasonLine(.info, text: "Floor exercises are hidden while you are not feeling well.")
                .accessibilityIdentifier("swap.floorHidden")
        }
    }

    private func row(_ candidate: SwapCandidate) -> some View {
        Button {
            if model.swap(entryID: entryID, with: candidate.exercise.id) {
                dismiss()
            }
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: candidate.exercise.name)
                    .font(.body)
                    .foregroundStyle(.primary)
                Text(verbatim: "\(candidate.exercise.muscleGroup.displayName()) \u{00B7} \(candidate.exercise.equipment.displayName())")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                lastResult(candidate.lastResult)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("swap.row.\(candidate.exercise.id.uuidString)")
    }

    /// "40 kg × 12, 12, 11 · RIR 2" and when it was; "First time" for an exercise without history.
    @ViewBuilder
    private func lastResult(_ result: LastResult?) -> some View {
        if let result {
            let text = LastResultPresenter.text(for: result, unit: settings.weightUnit)
            let when = LastResultPresenter.caption(for: result, now: services.now())
            Text(verbatim: "\(text) \u{00B7} \(when)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text(verbatim: "\(LastResultPresenter.spoken(for: result, unit: settings.weightUnit)), \(when)"))
        } else {
            Text("First time", comment: "Shown for an exercise that has no history yet")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func load() {
        do {
            candidates = try services.workouts.swapCandidates(forExercise: entryID, in: model.workoutID)
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    /// What the list depends on.
    private struct Trigger: Equatable {
        var library: Int
        var workout: Int
        var history: Int
    }
}
