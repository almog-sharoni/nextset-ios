import LiftCore
import LiftData
import SwiftUI

/// A sheet to choose one exercise of the library. Used wherever an exercise is added or swapped (plan
/// editor, open workout).
///
/// ```swift
/// .sheet(isPresented: $isAdding) {
///     ExercisePickerSheet(title: "Add exercise", excluding: Set(day.items.map(\.exerciseID))) { exercise in
///         add(exercise)
///     }
/// }
/// ```
///
/// The sheet brings its own `NavigationStack` and closes itself after a choice or **Close**; `onPick` is called once
/// with the choice. It is ``ExerciseBrowser``, with what was done recently on top.
///
/// Identifiers for UI tests: `exercisePicker.cancel`, `exercisePicker.create` and those of ``ExerciseBrowser``.
struct ExercisePickerSheet: View {
    private let title: LocalizedStringResource
    private let excluded: Set<UUID>
    private let onPick: (ExerciseRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var filter = LibraryFilter()
    @State private var creating: NewExercise?

    private struct NewExercise: Identifiable {
        let id = UUID()
        let name: String
    }

    /// Creates the picker.
    /// - Parameters:
    ///   - title: The navigation title: what the choice is for ("Add exercise", "Swap exercise").
    ///   - excluding: Exercises (`ExerciseRecord.id`) that are not offered, such as those already in
    ///     the workout. Empty by default.
    ///   - onPick: Called with the chosen exercise; the sheet closes afterwards.
    init(
        title: LocalizedStringResource,
        excluding: Set<UUID> = [],
        onPick: @escaping (ExerciseRecord) -> Void
    ) {
        self.title = title
        self.excluded = excluding
        self.onPick = onPick
    }

    var body: some View {
        NavigationStack {
            ExerciseBrowser(prefix: "exercisePicker", excluded: excluded, filter: $filter, onPick: pick) { name in
                creating = NewExercise(name: name)
            }
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("Close", comment: "Button: close a sheet"))
                    .accessibilityIdentifier("exercisePicker.cancel")
                }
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
        }
        .workoutColors(.petrol)
        .sheet(item: $creating) { request in
            OwnExerciseSheet(name: request.name, muscleGroup: filter.part?.groups.first) { created in
                pick(created)
            }
        }
    }

    // MARK: Logic

    /// "Chest · Machine": the muscle group and the equipment of an exercise.
    static func caption(of exercise: ExerciseRecord, language: DisplayLanguage = .app) -> String {
        "\(exercise.muscleGroup.displayName(in: language)) · \(exercise.equipment.displayName(in: language))"
    }

    /// The exercises the picker offers for a search text: not archived, not excluded. Without a search
    /// text they are sorted by name; with one, exercises found by name come before those found by
    /// muscle group or equipment.
    static func candidates(
        search: String,
        excluding excluded: Set<UUID>,
        in store: ExerciseStore
    ) throws(StoreError) -> [ExerciseRecord] {
        let offered = try store.exercises().filter { !excluded.contains($0.id) }
        return LibrarySearch.results(in: offered, search: search)
    }

    /// The exercises trained most recently that are among those offered, most recent first.
    static func recent(_ recentIDs: [UUID], among offered: [ExerciseRecord]) -> [ExerciseRecord] {
        let byID = Dictionary(offered.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return recentIDs.compactMap { byID[$0] }
    }

    private func pick(_ exercise: ExerciseRecord) {
        onPick(exercise)
        dismiss()
    }
}

#Preview("Exercise picker") {
    ExercisePickerSheet(title: "Add exercise") { _ in }
        .shellPreviewEnvironment()
}
