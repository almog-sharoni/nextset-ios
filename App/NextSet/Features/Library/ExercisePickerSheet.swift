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
/// The sheet brings its own `NavigationStack` and closes itself after a choice or **Cancel**; `onPick`
/// is called once, before it closes.
///
/// What it shows: the exercises that are not archived and not excluded. Without a search text they
/// are grouped by muscle group, sorted by name, with the exercises trained most recently in a section
/// of their own on top; chips narrow the list to one muscle group. A search text (Hebrew or English,
/// letter case and accents ignored) gives one flat list: exercises found by name first, then those
/// found by muscle group or equipment. **New exercise** (in the bar and below the list) opens the
/// form for a custom exercise; the exercise it adds is the choice.
///
/// Identifiers for UI tests: `exercisePicker` (the list), `exercisePicker.cancel`, one row per exercise
/// `exercisePicker.row.<exercise UUID>` whose label starts with the exercise name,
/// `exercisePicker.empty`, `exercisePicker.create` (bar), `exercisePicker.createRow` (below the list),
/// `exercisePicker.filter.<all|raw value of the muscle group>`.
struct ExercisePickerSheet: View {
    private let title: LocalizedStringResource
    private let excluded: Set<UUID>
    private let onPick: (ExerciseRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var filter = LibraryFilter()
    @State private var exercises: [ExerciseRecord] = []
    @State private var recentIDs: [UUID] = []
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var isCreating = false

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
                    text: $filter.search,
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
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            isCreating = true
                        } label: {
                            Label {
                                Text("New exercise", comment: "Title of the form that creates a custom exercise, and of the button that opens it")
                            } icon: {
                                Image(systemName: "plus")
                            }
                        }
                        .accessibilityIdentifier("exercisePicker.create")
                    }
                }
                .navigationDestination(isPresented: $isCreating) {
                    NewExerciseView(
                        name: LibraryList.newExerciseName(search: filter.search, hasMatches: !shown.isEmpty),
                        muscleGroup: filter.muscleGroup
                    ) { created in
                        pick(created)
                    }
                }
        }
        // Reads when the sheet appears and when the library or the history changed.
        .task(id: Reload(library: services.changes.exercises, history: services.changes.history)) {
            load()
        }
    }

    /// The exercises the search and the muscle group leave, in the order they are listed.
    private var shown: [ExerciseRecord] {
        LibraryList.exercises(exercises, matching: filter)
    }

    @ViewBuilder
    private var content: some View {
        if let failure {
            ErrorState(failure) { load() }
        } else {
            list
        }
    }

    private var list: some View {
        let matches = shown
        return List {
            MuscleGroupChips(
                groups: LibraryList.muscleGroups(in: exercises, keeping: filter.muscleGroup),
                selection: $filter.muscleGroup,
                identifierPrefix: "exercisePicker.filter"
            )
            .padding(.vertical, Theme.Spacing.xs)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if hasLoaded, matches.isEmpty {
                noMatches
            } else if filter.isSearching {
                // One flat list in search order; the caption names the muscle group.
                Section {
                    ForEach(matches) { exercise in
                        row(exercise, showsMuscleGroup: true)
                    }
                }
            } else {
                let recent = Self.recent(recentIDs, among: matches)
                if filter.muscleGroup == nil, !recent.isEmpty {
                    Section {
                        ForEach(recent) { exercise in
                            row(exercise, showsMuscleGroup: true)
                        }
                    } header: {
                        Text("Recent", comment: "Exercise picker: header of the exercises trained most recently")
                    }
                }
                ForEach(LibraryList.sections(of: matches)) { section in
                    Section {
                        ForEach(section.exercises) { exercise in
                            row(exercise, showsMuscleGroup: false)
                        }
                    } header: {
                        Text(verbatim: section.muscleGroup.displayName())
                    }
                }
            }

            if hasLoaded {
                Section {
                    Button {
                        isCreating = true
                    } label: {
                        Label {
                            Text("Create new exercise", comment: "Exercise picker: row below the list that opens the form for a custom exercise")
                        } icon: {
                            Image(systemName: "plus.circle")
                        }
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("exercisePicker.createRow")
                }
            }
        }
        .listStyle(.plain)
        .accessibilityIdentifier("exercisePicker")
    }

    private func row(_ exercise: ExerciseRecord, showsMuscleGroup: Bool) -> some View {
        Button {
            pick(exercise)
        } label: {
            LibraryExerciseRow(exercise: exercise, showsMuscleGroup: showsMuscleGroup)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("exercisePicker.row.\(exercise.id.uuidString)")
    }

    /// Shown in the list when the search and the muscle group leave nothing.
    private var noMatches: some View {
        ContentUnavailableView {
            Label {
                Text("No exercises found", comment: "Exercise picker: the search matched nothing")
            } icon: {
                Image(systemName: "magnifyingglass")
            }
        } description: {
            if filter.isSearching {
                Text("Check the spelling or search for part of the name.", comment: "Exercise picker: hint under 'No exercises found'")
            }
        }
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("exercisePicker.empty")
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

    private func load() {
        do {
            exercises = try Self.candidates(search: "", excluding: excluded, in: services.exercises)
            recentIDs = LibraryList.recentExerciseIDs(in: try services.workouts.history())
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    /// What the list depends on.
    private struct Reload: Equatable {
        var library: Int
        var history: Int
    }
}

#Preview("Exercise picker") {
    ExercisePickerSheet(title: "Add exercise") { _ in }
        .shellPreviewEnvironment()
}
