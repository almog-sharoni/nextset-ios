import LiftCore
import LiftData
import SwiftUI

/// A sheet to choose one exercise of the library: a searchable list of the exercises that are not
/// archived. Used wherever an exercise is added or swapped (plan editor, open workout).
///
/// ```swift
/// .sheet(isPresented: $isAdding) {
///     ExercisePickerSheet(title: "Add exercise", excluding: Set(day.items.map(\.exerciseID))) { exercise in
///         add(exercise)
///     }
/// }
/// ```
///
/// The sheet brings its own `NavigationStack` and closes itself after a choice or **Cancel**; `onPick`
/// is called once, before it closes.
///
/// Identifiers for UI tests: `exercisePicker` (the list), `exercisePicker.cancel`, one row per exercise
/// `exercisePicker.row.<exercise UUID>` whose label starts with the exercise name.
///
/// **Seam.** A small working picker. The Library feature replaces the inside (filters by muscle group
/// and equipment, "create exercise") and keeps the type name, `init(title:excluding:onPick:)` and the
/// identifier `exercisePicker`.
struct ExercisePickerSheet: View {
    private let title: LocalizedStringResource
    private let excluded: Set<UUID>
    private let onPick: (ExerciseRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var exercises: [ExerciseRecord] = []
    @State private var failure: (any Error)?
    @State private var hasLoaded = false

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
            content
                .navigationTitle(Text(title))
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
                        .accessibilityIdentifier("exercisePicker.cancel")
                    }
                }
        }
        // Reads when the sheet appears, when the search text changes and when the library changed.
        .task(id: Query(search: search, library: services.changes.exercises)) {
            load()
        }
    }

    @ViewBuilder
    private var content: some View {
        if let failure {
            ErrorState(failure) { load() }
        } else if exercises.isEmpty, hasLoaded {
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
            .accessibilityIdentifier("exercisePicker.empty")
        } else {
            List(exercises) { exercise in
                Button {
                    onPick(exercise)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        // An exercise name is data: shown as typed, in any language.
                        Text(verbatim: exercise.name)
                            .font(.body)
                            .foregroundStyle(.primary)
                        Text(verbatim: Self.caption(of: exercise))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("exercisePicker.row.\(exercise.id.uuidString)")
            }
            .listStyle(.plain)
            .accessibilityIdentifier("exercisePicker")
        }
    }

    /// "Chest · Machine": the muscle group and the equipment of an exercise.
    static func caption(of exercise: ExerciseRecord, language: DisplayLanguage = .app) -> String {
        "\(exercise.muscleGroup.displayName(in: language)) · \(exercise.equipment.displayName(in: language))"
    }

    /// The exercises the picker offers for a search text: not archived, not excluded, sorted by name.
    static func candidates(
        search: String,
        excluding excluded: Set<UUID>,
        in store: ExerciseStore
    ) throws(StoreError) -> [ExerciseRecord] {
        try store.exercises(search: search).filter { !excluded.contains($0.id) }
    }

    private func load() {
        do {
            exercises = try Self.candidates(search: search, excluding: excluded, in: services.exercises)
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    /// What the list depends on.
    private struct Query: Equatable {
        var search: String
        var library: Int
    }
}

#Preview("Exercise picker") {
    ExercisePickerSheet(title: "Add exercise") { _ in }
        .shellPreviewEnvironment()
}
