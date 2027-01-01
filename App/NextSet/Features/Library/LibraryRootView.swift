import LiftCore
import LiftData
import SwiftUI

/// The screens of the library.
enum LibraryRoute: Hashable {
    /// One exercise: the same screen as everywhere (drawing 32).
    case exercise(UUID)
    /// Its settings (drawing 54).
    case settings(UUID)
}

/// All exercises (`AppDestination.library`, drawing 53): ``ExerciseBrowser``, and **+** for an own exercise.
///
/// Identifiers for UI tests: `screen.library`, `library.add`, those of ``ExerciseBrowser`` with `library`, and
/// `library.row.settings` in the menu of a picture.
struct LibraryRootView: View {
    @State private var filter = LibraryFilter()
    @State private var creating: NewExercise?

    private struct NewExercise: Identifiable {
        let id = UUID()
        let name: String
        let muscleGroup: MuscleGroup?
    }

    var body: some View {
        ExerciseBrowser(prefix: "library", headline: "All exercises", filter: $filter) { name in
            creating = NewExercise(name: name, muscleGroup: LibraryList.onlyGroup(of: filter.part))
        }
        .workoutColors(.petrol)
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    creating = NewExercise(
                        name: LibraryList.newExerciseName(search: filter.search, hasMatches: false),
                        muscleGroup: LibraryList.onlyGroup(of: filter.part)
                    )
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("New exercise", comment: "Title of the form that creates a custom exercise, and of the button that opens it"))
                .accessibilityIdentifier("library.add")
            }
        }
        .navigationDestination(for: LibraryRoute.self) { route in
            switch route {
            case let .exercise(id): ExerciseDetailView(exerciseID: id)
            case let .settings(id): LibraryExerciseView(exerciseID: id)
            }
        }
        .sheet(item: $creating) { request in
            OwnExerciseSheet(name: request.name, muscleGroup: request.muscleGroup) { _ in
                filter.search = ""
            }
        }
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
