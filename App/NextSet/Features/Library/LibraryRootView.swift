import LiftCore
import LiftData
import SwiftUI

/// Where the rows of the library lead.
enum LibraryRoute: Hashable {
    /// The editor of an exercise (`ExerciseRecord.id`).
    case exercise(UUID)
    /// The progress of an exercise (`ExerciseDetailView`).
    case progress(UUID)
}

/// The exercise library (docs/DESIGN.md 4.6): every exercise, grouped by muscle group, with search,
/// filters by muscle group and equipment, a switch for archived exercises and a button that creates a
/// custom exercise. A row opens the exercise (``LibraryExerciseView``).
///
/// The view is pushed on the More tab's `NavigationStack` (`MoreDestination.library`); it sets its own
/// navigation title and keeps the identifier `MoreDestination.library.screenAccessibilityIdentifier`
/// on the list.
///
/// Identifiers for UI tests: `library.add`, one row per exercise `library.row.<exercise UUID>` whose
/// label starts with the exercise name, `library.empty`, `library.empty.clear`, and those of
/// ``LibraryFilterBar``.
struct LibraryRootView: View {
    @Environment(AppServices.self) private var services
    @State private var filter = LibraryFilter()
    @State private var exercises: [ExerciseRecord] = []
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var isCreating = false

    var body: some View {
        content
            .navigationTitle(Text(MoreDestination.library.title))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $filter.search,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: Text("Search exercises", comment: "Prompt of the search field of the exercise picker")
            )
            .toolbar {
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
                    .accessibilityIdentifier("library.add")
                }
            }
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case let .exercise(id): LibraryExerciseView(exerciseID: id)
                case let .progress(id): ExerciseDetailView(exerciseID: id)
                }
            }
            .sheet(isPresented: $isCreating) {
                NewExerciseSheet(
                    name: LibraryList.newExerciseName(
                        search: filter.search,
                        hasMatches: !LibraryList.exercises(exercises, matching: filter).isEmpty
                    ),
                    muscleGroup: filter.muscleGroup
                )
            }
            // Reads when the screen appears and whenever the library changed.
            .task(id: services.changes.exercises) {
                load()
            }
    }

    @ViewBuilder
    private var content: some View {
        if let failure {
            ErrorState(failure) { load() }
        } else if hasLoaded, exercises.isEmpty {
            EmptyState(
                systemImage: "dumbbell",
                title: "No exercises yet",
                message: "Create your own exercise to get started.",
                actionTitle: "New exercise"
            ) {
                isCreating = true
            }
            .accessibilityIdentifier(MoreDestination.library.screenAccessibilityIdentifier)
        } else {
            list
        }
    }

    private var list: some View {
        let shown = LibraryList.exercises(exercises, matching: filter)
        let sections = LibraryList.sections(of: shown)
        let pool = exercises.filter { filter.showsArchived || !$0.isArchived }
        return List {
            LibraryFilterBar(
                filter: $filter,
                muscleGroups: LibraryList.muscleGroups(in: pool, keeping: filter.muscleGroup),
                equipment: LibraryList.equipment(in: pool, keeping: filter.equipment)
            )
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if hasLoaded, sections.isEmpty {
                noMatches
            }

            ForEach(sections) { section in
                Section {
                    ForEach(section.exercises) { exercise in
                        NavigationLink(value: LibraryRoute.exercise(exercise.id)) {
                            LibraryExerciseRow(exercise: exercise)
                        }
                        .accessibilityIdentifier("library.row.\(exercise.id.uuidString)")
                    }
                } header: {
                    Text(verbatim: section.muscleGroup.displayName())
                }
            }
        }
        .listStyle(.plain)
        .accessibilityIdentifier(MoreDestination.library.screenAccessibilityIdentifier)
    }

    /// Shown in the list when the search and the filters leave nothing.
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
            } else {
                Text("No exercise matches these filters.", comment: "Library: hint under 'No exercises found' when only filters are set")
            }
        } actions: {
            if filter.hasFilters {
                SecondaryButton("Clear filters") {
                    filter.muscleGroup = nil
                    filter.equipment = nil
                    filter.showsArchived = false
                }
                .accessibilityIdentifier("library.empty.clear")
            }
        }
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("library.empty")
    }

    private func load() {
        do {
            exercises = try services.exercises.exercises(archived: .all)
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }
}

#Preview("Library") {
    NavigationStack {
        LibraryRootView()
    }
    .shellPreviewEnvironment()
}

#Preview("Library, Hebrew") {
    NavigationStack {
        LibraryRootView()
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
