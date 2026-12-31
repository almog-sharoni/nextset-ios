import LiftCore
import LiftData
import SwiftUI

/// All exercises (docs/DESIGN.md 6.2, drawing 53): a search field, muscle chips and two pictures per row. The library
/// shows it on a page of its own, and ``ExercisePickerSheet`` as a sheet where a tap chooses.
///
/// Identifiers for UI tests, with `<p>` = `library` or `exercisePicker`: `<p>.search`, `<p>.filter.muscle.<all|raw>`,
/// `<p>.filter.equipment` (the menu at the end of the chips), `<p>.row.<uuid>`, `<p>.empty`, `<p>.empty.add`,
/// `<p>.empty.clear`.
struct ExerciseBrowser: View {
    /// `library` or `exercisePicker`.
    let prefix: String
    /// Exercises that are not offered.
    var excluded: Set<UUID> = []
    /// The large title in the content; `nil` when the navigation bar has one.
    var headline: LocalizedStringResource?
    @Binding var filter: LibraryFilter
    /// The choice of a picker; `nil` in the library, where a tap opens the exercise.
    var onPick: ((ExerciseRecord) -> Void)?
    /// Opens the form of an own exercise, with the name it starts with.
    let onCreate: (String) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var exercises: [ExerciseRecord] = []
    @State private var lastLines: [UUID: String] = [:]
    @State private var recentIDs: [UUID] = []
    @State private var failure: (any Error)?
    @State private var saveError: String?
    @State private var hasLoaded = false
    @FocusState private var isSearchFocused: Bool

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        let shown = LibraryList.exercises(exercises, matching: filter)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let headline {
                    Text(headline)
                        .typeStyle(.innerTitle)
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.bottom, 14)
                }
                searchField
                    .padding(.horizontal, Theme.Spacing.margin)
                chips
                    .padding(.top, 10)

                if let failure {
                    ErrorState(failure) { load() }
                        .padding(.horizontal, Theme.Spacing.margin)
                } else if hasLoaded, shown.isEmpty {
                    nothingFound
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.top, Theme.Spacing.xl)
                } else {
                    grid(shown)
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.top, 14)
                }
            }
            .padding(.bottom, Theme.Spacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.immediately)
        // Coming back from an exercise, the keyboard must not cover the Undo message.
        .onDisappear { isSearchFocused = false }
        .onAppear {
            guard services.undo.pending != nil else { return }
            // The keyboard comes back with the screen; it goes again once the screen has settled.
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                isSearchFocused = false
            }
        }
        .background(Theme.page)
        .accessibilityIdentifier(onPick == nil ? "screen.library" : "exercisePicker")
        .task(id: Stamp(library: services.changes.exercises, history: services.changes.history)) {
            load()
        }
        .planSaveErrorAlert($saveError)
    }

    // MARK: Search and filters

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.sub)
                .accessibilityHidden(true)
            TextField(text: $filter.search) {
                Text("Name or muscle", comment: "Placeholder of the search field of the exercises")
            }
            .typeStyle(.body)
            .foregroundStyle(Theme.ink)
            .typedTextFollowsLayout()
            .autocorrectionDisabled()
            .focused($isSearchFocused)
            .submitLabel(.search)
            .accessibilityAddTraits(.isSearchField)
            .accessibilityIdentifier("\(prefix).search")
            if !filter.search.isEmpty {
                Button {
                    filter.search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.faint)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel(Text("Clear search", comment: "VoiceOver: empties the search field"))
                .accessibilityIdentifier("\(prefix).search.clear")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, filter.search.isEmpty ? 18 : 4)
        .frame(minHeight: 50)
        .background(Theme.soft, in: Capsule())
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(
                    String(localized: "All", comment: "Filter chip: every muscle group"),
                    isSelected: filter.muscleGroup == nil, identifier: "\(prefix).filter.muscle.all"
                ) {
                    filter.muscleGroup = nil
                }
                ForEach(LibraryList.muscleGroups(in: exercises, keeping: filter.muscleGroup), id: \.self) { group in
                    chip(
                        group.displayName(), isSelected: filter.muscleGroup == group,
                        identifier: "\(prefix).filter.muscle.\(group.rawValue)"
                    ) {
                        filter.muscleGroup = filter.muscleGroup == group ? nil : group
                    }
                }
                filterMenu
            }
            .padding(.horizontal, Theme.Spacing.margin)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, isSelected: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .typeStyle(.second)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? WorkoutColors.petrol.text : Theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(isSelected ? WorkoutColors.petrol.tint : Theme.soft, in: Capsule())
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var filterMenu: some View {
        let isActive = filter.equipment != nil || filter.showsArchived
        return Menu {
            Picker(selection: $filter.equipment) {
                Text("All equipment", comment: "Library: the choice of the equipment filter that shows every kind")
                    .tag(Equipment?.none)
                ForEach(LibraryList.equipment(in: exercises, keeping: filter.equipment), id: \.self) { kind in
                    Text(verbatim: kind.displayName()).tag(Equipment?.some(kind))
                }
            } label: {
                Text("Equipment", comment: "Exercise editor and library filter: what an exercise is done with")
            }
            .pickerStyle(.inline)
            if onPick == nil {
                Toggle(isOn: $filter.showsArchived) {
                    Text("Put away", comment: "Library: exercises that are not offered any more")
                }
                .accessibilityIdentifier("\(prefix).filter.archived")
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease")
                if let equipment = filter.equipment {
                    Text(verbatim: equipment.displayName())
                }
            }
            .typeStyle(.second)
            .foregroundStyle(isActive ? WorkoutColors.petrol.text : Theme.ink)
            .padding(.horizontal, 16)
            .frame(minWidth: 44, minHeight: 44)
            .background(isActive ? WorkoutColors.petrol.tint : Theme.soft, in: Capsule())
        }
        .accessibilityLabel(Text("Filter", comment: "VoiceOver: the menu that narrows the list of exercises"))
        .accessibilityValue(Text(verbatim: filter.equipment?.displayName() ?? ""))
        .accessibilityIdentifier("\(prefix).filter.equipment")
    }

    // MARK: The grid

    @ViewBuilder
    private func grid(_ shown: [ExerciseRecord]) -> some View {
        let recent = onPick != nil && !filter.isSearching && filter.muscleGroup == nil && filter.equipment == nil
            ? ExercisePickerSheet.recent(recentIDs, among: shown) : []
        VStack(alignment: .leading, spacing: 14) {
            if !recent.isEmpty {
                sectionTitle(Text("Recently done", comment: "Exercise picker: header of the exercises trained most recently"))
                cells(recent)
                RowLine()
                sectionTitle(Text("All exercises", comment: "Row and title: the list of every exercise"))
            }
            cells(shown)
        }
    }

    private func sectionTitle(_ text: Text) -> some View {
        text
            .typeStyle(.rowTitle)
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func cells(_ list: [ExerciseRecord]) -> some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(list) { exercise in
                cell(exercise)
            }
        }
    }

    @ViewBuilder
    private func cell(_ exercise: ExerciseRecord) -> some View {
        let identifier = "\(prefix).row.\(exercise.id.uuidString)"
        if let onPick {
            Button {
                onPick(exercise)
            } label: {
                tile(exercise)
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: spoken(exercise)))
            .accessibilityIdentifier(identifier)
        } else {
            NavigationLink(value: LibraryRoute.exercise(exercise.id)) {
                tile(exercise)
            }
            .buttonStyle(FadingButtonStyle())
            .contextMenu {
                NavigationLink(value: LibraryRoute.settings(exercise.id)) {
                    Label {
                        Text("Exercise settings", comment: "Menu of one exercise")
                    } icon: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
                .accessibilityIdentifier("library.row.settings")
                Button {
                    do {
                        try LibraryActions.setArchived(!exercise.isArchived, exercise: exercise.id, services: services)
                    } catch {
                        saveError = String(describing: error)
                    }
                    load()
                } label: {
                    Label {
                        if exercise.isArchived {
                            Text("Bring back", comment: "Exercise: offer an exercise that was put away again")
                        } else {
                            Text("Put away", comment: "Library: exercises that are not offered any more")
                        }
                    } icon: {
                        Image(systemName: exercise.isArchived ? "arrow.uturn.backward" : "archivebox")
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Text(verbatim: spoken(exercise)))
            .accessibilityIdentifier(identifier)
        }
    }

    private func tile(_ exercise: ExerciseRecord) -> some View {
        let second = secondLine(exercise)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    PersonCircle(ExerciseVisual(exercise), size: 120, cornerRadius: 30)
                    names(exercise, second: second, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 8) {
                    PersonCircle(ExerciseVisual(exercise), size: 164, cornerRadius: 30)
                    names(exercise, second: second, alignment: .center)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .workoutColors(.petrol)
        .contentShape(.rect)
    }

    private func names(_ exercise: ExerciseRecord, second: String, alignment: TextAlignment) -> some View {
        VStack(alignment: alignment == .center ? .center : .leading, spacing: 2) {
            Text(verbatim: exercise.name)
                .typeStyle(.body)
                .fontWeight(.medium)
                .foregroundStyle(Theme.ink)
            Text(verbatim: second)
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
        }
        .multilineTextAlignment(alignment)
    }

    private func secondLine(_ exercise: ExerciseRecord) -> String {
        let last = lastLines[exercise.id] ?? String(localized: "Not done yet", comment: "Exercise without history")
        guard exercise.isArchived else { return last }
        return String(localized: "Put away", comment: "Library: exercises that are not offered any more") + " · " + last
    }

    private func spoken(_ exercise: ExerciseRecord) -> String {
        "\(exercise.name), \(secondLine(exercise))"
    }

    private var nothingFound: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text("Nothing found. Add it as your own?", comment: "Exercise search: nothing matched")
                .typeStyle(.heading)
                .foregroundStyle(Theme.ink)
                .balanced()
                .accessibilityIdentifier("\(prefix).empty")
            let name = LibraryList.newExerciseName(search: filter.search, hasMatches: false)
            QuietButton(name.isEmpty ? "Your own exercise" : "Add \"\(name)\"", systemImage: "plus") {
                onCreate(name)
            }
            .accessibilityIdentifier("\(prefix).empty.add")
            if filter.hasFilters {
                TextButton("Show all") {
                    filter.muscleGroup = nil
                    filter.equipment = nil
                    filter.showsArchived = false
                }
                .accessibilityIdentifier("\(prefix).empty.clear")
            }
        }
    }

    // MARK: Reading

    private func load() {
        do {
            exercises = try services.exercises.exercises(archived: .all).filter { !excluded.contains($0.id) }
            let history = try services.workouts.history()
            recentIDs = LibraryList.recentExerciseIDs(in: history)
            lastLines = LibraryText.lastLines(of: exercises, history: history, unit: settings.weightUnit)
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    private struct Stamp: Equatable {
        var library: Int
        var history: Int
    }
}

/// Changes to an exercise that more than one screen makes.
@MainActor
enum LibraryActions {
    /// Puts an exercise away or brings it back. Putting away offers Undo, like a delete.
    @discardableResult
    static func setArchived(_ isArchived: Bool, exercise id: UUID, services: AppServices) throws -> ExerciseRecord {
        let now = services.now()
        let stored = try services.exercises.setArchived(isArchived, exercise: id, now: now)
        if isArchived {
            services.undo.register(kind: .archivedExercise, snapshots: [.exercise(stored)], now: now) { undoTime in
                _ = try services.exercises.setArchived(false, exercise: id, now: undoTime)
            }
        } else if services.undo.pending?.kind == .archivedExercise, services.undo.pending?.snapshots.first?.recordID == id {
            // Brought back by hand: the message has nothing left to undo.
            services.undo.dismiss()
        }
        return stored
    }
}
