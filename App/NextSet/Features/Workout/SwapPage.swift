import LiftCore
import LiftData
import SwiftUI

/// Another exercise instead of this one: the same muscle first, with the last result. A tap swaps at once and the sheet
/// closes on the new exercise; the plan stays as it is.
struct SwapPage: View {
    let model: WorkoutModel
    let entryID: UUID
    let push: (WorkoutPage) -> Void
    let close: () -> Void

    @State private var candidates: [SwapCandidate] = []

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Same muscles, just for today.")
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                    if model.isEasyDay {
                        HStack(spacing: Theme.Spacing.xs) {
                            Image(systemName: "leaf")
                            Text("Floor exercises are hidden today.", comment: "Swap list on an easy day")
                        }
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .padding(.top, 10)
                    }
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, candidate in
                        Button {
                            model.swap(entryID, with: candidate.id)
                            if model.failure == nil { close() }
                        } label: { row(candidate) }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("swap.\(index + 1)")
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.top, Theme.Spacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            QuietButton("All exercises", systemImage: "magnifyingglass", height: Theme.Size.quietButton) { push(.swapAll(entryID: entryID)) }
                .accessibilityIdentifier("swap.all")
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.xs)
        }
        .screenBackground()
        .navigationTitle(Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            candidates = (try? model.services.workouts.swapCandidates(forExercise: entryID, in: model.workoutID)) ?? []
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("swapSheet")
    }

    private var title: LocalizedStringResource {
        isMachine
            ? LocalizedStringResource("Machine taken?", comment: "Title of the list of other exercises")
            : LocalizedStringResource("Something else today?", comment: "Title of the list of other exercises, for dumbbells, barbell and body weight")
    }

    private var shown: [SwapCandidate] { WorkoutLogic.swapList(candidates) }

    private var isMachine: Bool {
        guard let entry = model.entries.first(where: { $0.id == entryID }), let exercise = model.exercise(entry) else { return true }
        switch exercise.equipment {
        case .machine, .cable, .smithMachine: return true
        default: return false
        }
    }

    private func row(_ candidate: SwapCandidate) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.m) {
            PersonCircle(ExerciseVisual(candidate.exercise), size: 80)
            HStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: LTR.isolate(candidate.exercise.name)).typeStyle(.rowTitle).foregroundStyle(Theme.ink)
                    Text(verbatim: last(candidate)).typeStyle(.second).foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 96)
        .contentShape(.rect)
    }

    private func last(_ candidate: SwapCandidate) -> String {
        guard let set = candidate.lastResult?.sets.first(where: { $0.weightKg != nil || $0.reps != nil }) else {
            return String(localized: "Not done yet", bundle: .appLanguage, comment: "An exercise that was never done")
        }
        let result = WorkoutWords.result(
            weightKg: set.weightKg, reps: set.reps, isBodyweight: candidate.exercise.equipment == .bodyweight,
            isHelp: candidate.exercise.loadType == .assistance, unit: model.unit
        )
        return String(localized: "Last time \(result)", bundle: .appLanguage, comment: "The last result of an exercise: Last time 40 kg × 14")
    }
}

/// All exercises of the library, as a page: to add one, or to swap one for. (`ExercisePickerSheet` brings a stack of its
/// own and cannot lie in the sheet's.)
struct ExerciseChoicePage: View {
    let title: String
    var excluded: Set<UUID> = []
    let onPick: (ExerciseRecord) -> Void

    @State private var filter = LibraryFilter()
    @State private var creating: NewExercise?
    @Environment(\.workoutColors) private var colors

    private struct NewExercise: Identifiable {
        let id = UUID()
        let name: String
    }

    var body: some View {
        ExerciseBrowser(prefix: "exercisePicker", excluded: excluded, filter: $filter, onPick: onPick, colors: colors) { name in
            creating = NewExercise(name: name)
        }
        .navigationTitle(Text(verbatim: title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    creating = NewExercise(name: LibraryList.newExerciseName(search: filter.search, hasMatches: false))
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("New exercise", comment: "Title of the form that creates a custom exercise, and of the button that opens it"))
                .accessibilityIdentifier("exercisePicker.create")
            }
        }
        .sheet(item: $creating) { request in
            OwnExerciseSheet(name: request.name, muscleGroup: LibraryList.onlyGroup(of: filter.part)) { onPick($0) }
        }
    }
}
