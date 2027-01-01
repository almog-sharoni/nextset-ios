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
/// **Adding several** (``init(adding:excluding:onAdd:)``): a tap marks an exercise with its place in the order, and
/// one button at the bottom adds them all. **Swapping** (`replacing`): the title names the exercise that goes, its
/// part of the body is chosen and exercises of the same muscle stand first.
///
/// Identifiers for UI tests: `exercisePicker.cancel`, `exercisePicker.create`, `exercisePicker.addSelected` and those
/// of ``ExerciseBrowser``.
struct ExercisePickerSheet: View {
    private let title: LocalizedStringResource
    private let excluded: Set<UUID>
    private let replacing: ExerciseRecord?
    private let onPick: ((ExerciseRecord) -> Void)?
    private let onAdd: (([ExerciseRecord]) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var filter: LibraryFilter
    @State private var creating: NewExercise?
    /// The marked exercises of a choice of several, in the order they were marked.
    @State private var marked: [ExerciseRecord] = []

    private struct NewExercise: Identifiable {
        let id = UUID()
        let name: String
    }

    /// Creates the picker.
    /// - Parameters:
    ///   - title: The navigation title: what the choice is for ("Add exercise", "Swap exercise").
    ///   - excluding: Exercises (`ExerciseRecord.id`) that are not offered, such as those already in
    ///     the workout. Empty by default.
    ///   - replacing: The exercise that is swapped: it is not offered, and the sheet is titled after it.
    ///   - onPick: Called with the chosen exercise; the sheet closes afterwards.
    init(
        title: LocalizedStringResource,
        excluding: Set<UUID> = [],
        replacing: ExerciseRecord? = nil,
        onPick: @escaping (ExerciseRecord) -> Void
    ) {
        self.title = title
        self.excluded = excluding.union(replacing.map { [$0.id] } ?? [])
        self.replacing = replacing
        self.onPick = onPick
        self.onAdd = nil
        _filter = State(initialValue: LibraryFilter(part: replacing.flatMap { BodyPart.of($0.muscleGroup) }))
    }

    /// A picker for several exercises.
    /// - Parameters:
    ///   - title: The navigation title.
    ///   - excluding: Exercises that are not offered.
    ///   - onAdd: Called once with the marked exercises, in the order they were marked; never with none.
    init(
        adding title: LocalizedStringResource,
        excluding: Set<UUID> = [],
        onAdd: @escaping ([ExerciseRecord]) -> Void
    ) {
        self.title = title
        self.excluded = excluding
        self.replacing = nil
        self.onPick = nil
        self.onAdd = onAdd
        _filter = State(initialValue: LibraryFilter())
    }

    var body: some View {
        NavigationStack {
            ExerciseBrowser(
                prefix: "exercisePicker", excluded: excluded, filter: $filter, onPick: pick,
                marks: onAdd == nil ? nil : marked.map(\.id), preferred: replacing?.muscleGroup
            ) { name in
                creating = NewExercise(name: name)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !marked.isEmpty {
                    addButton
                }
            }
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if replacing != nil {
                    ToolbarItem(placement: .principal) {
                        // One line, cut in the middle: both ends of a machine's name tell it apart.
                        heading
                            .font(.headline)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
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
            OwnExerciseSheet(name: request.name, muscleGroup: LibraryList.onlyGroup(of: filter.part)) { created in
                if onAdd == nil { pick(created) } else { toggleMark(created) }
            }
        }
    }

    private var heading: Text {
        guard let replacing else { return Text(title) }
        return Text(verbatim: Self.swapTitle(replacing.name))
    }

    private var addButton: some View {
        MainButton("Add \(marked.count)") {
            onAdd?(marked)
            dismiss()
        }
        .accessibilityIdentifier("exercisePicker.addSelected")
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.vertical, Theme.Spacing.xs)
        .background(Theme.page)
    }

    private func toggleMark(_ exercise: ExerciseRecord) {
        if let index = marked.firstIndex(where: { $0.id == exercise.id }) {
            marked.remove(at: index)
        } else {
            marked.append(exercise)
        }
    }

    // MARK: Logic

    /// "Instead of Chest Press Machine".
    static func swapTitle(_ name: String, language: DisplayLanguage = .app) -> String {
        let isolated = LTR.isolate(name)
        return String(localized: "Instead of \(isolated)", bundle: language.bundle, locale: language.locale)
    }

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
        guard let onPick else {
            toggleMark(exercise)
            return
        }
        onPick(exercise)
        dismiss()
    }
}

#Preview("Exercise picker") {
    ExercisePickerSheet(title: "Add exercise") { _ in }
        .shellPreviewEnvironment()
}
