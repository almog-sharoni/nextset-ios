import BodyMapKit
import LiftCore
import LiftData
import SwiftUI

/// Exercise settings (docs/DESIGN.md 6.2, drawing 54). Every change is saved at once. Reached from "…" of one
/// exercise, and from the menu of a picture in the library.
///
/// Identifiers for UI tests: `screen.library.exercise`, `libraryExercise.name`, `libraryExercise.muscles`,
/// `libraryExercise.menu` with `libraryExercise.edit`, `.archive`, `.restore`, `.delete`, `libraryExercise.picture`,
/// `exerciseEditor.repMin`, `.repMax`, `.rest`, `.step`, `.machine`, `.loadType`, `.floor`, `.notes`, `.video`,
/// `.openVideo`, `libraryExercise.planUse.<uuid>`, `libraryExercise.notInPlan`, `libraryExercise.archived`,
/// `libraryExercise.missing`.
struct LibraryExerciseView: View {
    let exerciseID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var exercise: ExerciseRecord?
    @State private var planUses: [ExercisePlanUse] = []
    @State private var hasHistory = true
    @State private var hasLoaded = false
    @State private var isClosing = false
    @State private var loadFailure: (any Error)?
    @State private var saveError: String?
    @State private var prompt: TextPrompt?
    @State private var isEditingName = false
    @State private var isPickingLoadType = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let loadFailure {
                    ErrorState(loadFailure) { load() }
                } else if let exercise {
                    content(exercise)
                } else if hasLoaded {
                    EmptyHint("This exercise is no longer there")
                        .accessibilityIdentifier("libraryExercise.missing")
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("screen.library.exercise")
        .background(Theme.page)
        .workoutColors(.plain)
        .navigationTitle(Text("Exercise settings", comment: "Menu of one exercise"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let exercise {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        menuItems(exercise)
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel(Text("More", comment: "VoiceOver: the button with further actions"))
                    .accessibilityIdentifier("libraryExercise.menu")
                }
            }
        }
        .task(id: Reload(changes: services.changes)) {
            load()
        }
        .sheet(isPresented: $isEditingName) {
            if let exercise {
                OwnExerciseSheet(editing: exercise)
                    .onDisappear { load() }
            }
        }
        .sheet(isPresented: $isPickingLoadType) {
            if let exercise {
                WeightMeansSheet(selection: exercise.loadType) { loadType in
                    change { $0.loadType = loadType }
                }
            }
        }
        .textPrompt($prompt)
        .planSaveErrorAlert($saveError)
    }

    @ViewBuilder
    private func menuItems(_ exercise: ExerciseRecord) -> some View {
        Button {
            isEditingName = true
        } label: {
            Label {
                Text("Change name, muscle, equipment", comment: "Exercise settings menu")
            } icon: {
                Image(systemName: "pencil")
            }
        }
        .accessibilityIdentifier("libraryExercise.edit")
        Button {
            setArchived(!exercise.isArchived)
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
        .accessibilityIdentifier(exercise.isArchived ? "libraryExercise.restore" : "libraryExercise.archive")
        if !hasHistory {
            Divider()
            Button(role: .destructive) {
                delete()
            } label: {
                Label {
                    Text("Delete", comment: "Button: delete something; it can be undone")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .accessibilityIdentifier("libraryExercise.delete")
        }
    }

    @ViewBuilder
    private func content(_ exercise: ExerciseRecord) -> some View {
        let visual = ExerciseVisual(exercise)
        AdaptiveStack(spacing: Theme.Spacing.m) {
            PersonCircle(visual, size: 84)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: exercise.name)
                    .typeStyle(.sheetTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityIdentifier("libraryExercise.name")
                Text(verbatim: Self.muscles(
                    main: exercise.muscleGroup, helping: (visual.focus.main + visual.focus.helping).map(\.group)
                ))
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
                    .accessibilityIdentifier("libraryExercise.muscles")
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, Theme.Spacing.m)

        if exercise.isArchived {
            VStack(alignment: .leading, spacing: 0) {
                Text("Put away. It is not offered when you add an exercise.", comment: "Exercise settings of an exercise that was put away")
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
                    .accessibilityIdentifier("libraryExercise.archived")
                TextButton("Bring back", systemImage: "arrow.uturn.backward") { setArchived(false) }
                    .accessibilityIdentifier("libraryExercise.bringBack")
            }
            .padding(.top, Theme.Spacing.s)
        }

        FormCard {
            ExerciseNumberRows(
                draft: ExerciseDraft(exercise, unit: settings.weightUnit), identifierPrefix: "exerciseEditor",
                change: { change($0) },
                ask: { prompt = $0 }
            )
            RowLine()
            Button {
                ask(String(localized: "Seat or pin", bundle: .appLanguage, comment: "Exercise: the setting of the machine"), exercise.machineSetting) { text, draft in
                    draft.machineSetting = text
                }
            } label: {
                CardValueRow(label: "Seat or pin", value: valueOrAdd(exercise.machineSetting))
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("exerciseEditor.machine")
            RowLine()
            Button {
                isPickingLoadType = true
            } label: {
                CardValueRow(label: "Weight means", value: LibraryText.weightMeans(exercise.loadType), showsChevron: true)
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("exerciseEditor.loadType")
            RowLine()
            Toggle(isOn: Binding(get: { exercise.isFloorExercise }, set: { value in change { $0.isFloorExercise = value } })) {
                Text("On the floor", comment: "Exercise: done on the floor")
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
            }
            .tint(WorkoutColors.plain.plate)
            .frame(minHeight: 52)
            .cardRow()
            .toggleStyle(.nextSet)
            .accessibilityIdentifier("exerciseEditor.floor")
        }
        .padding(.top, Theme.Spacing.l)

        Text("Used in every workout, unless the workout has its own numbers.", comment: "Under the numbers of an exercise")
            .typeStyle(.small)
            .foregroundStyle(Theme.sub)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.top, Theme.Spacing.xs)

        FormCard {
            planRows
            RowLine()
            Button {
                ask(String(localized: "Notes on form", bundle: .appLanguage, comment: "Exercise: notes on how to do it"), exercise.formNotes) { text, draft in
                    draft.formNotes = text
                }
            } label: {
                CardValueRow(label: "Notes on form", value: valueOrAdd(exercise.formNotes))
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("exerciseEditor.notes")
            RowLine()
            Button {
                ask(String(localized: "Video link", bundle: .appLanguage, comment: "Exercise: a web link to a video"), exercise.videoURL) { text, draft in
                    draft.videoLink = text
                }
            } label: {
                CardValueRow(label: "Video link", value: valueOrAdd(exercise.videoURL))
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("exerciseEditor.video")
        }
        .padding(.top, Theme.Spacing.m)

        if let url = ExerciseDraft(exercise, unit: settings.weightUnit).videoURL {
            TextButton("Watch the video", systemImage: "play.rectangle") { openURL(url) }
                .padding(.top, Theme.Spacing.xs)
                .accessibilityIdentifier("exerciseEditor.openVideo")
        }
    }

    @ViewBuilder
    private var planRows: some View {
        if planUses.isEmpty {
            CardValueRow(
                label: "In your plan", value: String(localized: "Not yet", bundle: .appLanguage, comment: "Exercise settings: no workout uses the exercise")
            )
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("libraryExercise.notInPlan")
        } else if let use = planUses.first, planUses.count == 1, use.isActivePlan {
            CardValueRow(label: "In your plan", value: dayAndName(use))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("libraryExercise.planUse.\(use.id.uuidString)")
        } else {
            ForEach(Array(planUses.enumerated()), id: \.element.id) { index, use in
                if index > 0 { RowLine() }
                AdaptiveStack(spacing: Theme.Spacing.xs) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("In your plan", comment: "Library: header of the list of workout days that use an exercise")
                            .typeStyle(.small)
                            .foregroundStyle(Theme.sub)
                        Text(verbatim: use.dayName)
                            .typeStyle(.body)
                            .foregroundStyle(Theme.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: LibraryText.caption(of: use))
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .padding(.vertical, 8)
                .frame(minHeight: 52)
                .cardRow()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("libraryExercise.planUse.\(use.id.uuidString)")
            }
        }
    }

    /// "Upper A, Sunday".
    private func dayAndName(_ use: ExercisePlanUse) -> String {
        guard let weekday = use.weekday else { return use.dayName }
        let day = DateText.weekdayName(weekday, language: .app)
        return day.isEmpty ? use.dayName : "\(use.dayName), \(day)"
    }

    /// "Chest. Also shoulders and arms." in the words of the filters: "Arms" for the biceps, "Thighs" for the quads.
    static func muscles(main: MuscleGroup, helping: [MuscleGroup], language: DisplayLanguage = .app) -> String {
        let first = BodyPart.name(of: main, in: language)
        var others: [String] = []
        for name in helping.map({ BodyPart.name(of: $0, in: language) }) where name != first && !others.contains(name) {
            others.append(name)
        }
        guard !others.isEmpty else { return first + "." }
        // Inside the sentence the names start small in English; Hebrew has no capital letters.
        let locale = language.locale
        let list = others.formatted(.list(type: .and).locale(locale)).lowercased(with: locale)
        return String(
            localized: "\(first). Also \(list).", bundle: language.bundle,
            comment: "The muscles of an exercise: the main one, then the helpers"
        )
    }

    private func valueOrAdd(_ value: String?) -> String {
        if let value, !value.isEmpty { return value }
        return String(localized: "Add", bundle: .appLanguage, comment: "Button: add a text that is still empty")
    }

    // MARK: Reading and storing

    private func load() {
        guard !isClosing else { return }
        do {
            let stored = try services.exercises.exercise(id: exerciseID)
            exercise = stored
            if stored != nil {
                hasHistory = try services.exercises.usage(of: exerciseID).hasHistory
                planUses = LibraryList.planUses(of: exerciseID, in: try services.plans.plans())
            }
            loadFailure = nil
        } catch {
            loadFailure = error
        }
        hasLoaded = true
    }

    private func ask(_ title: String, _ value: String?, apply: @escaping (String, inout ExerciseDraft) -> Void) {
        prompt = TextPrompt(title: title, text: value ?? "") { text in
            change { apply(text, &$0) }
        }
    }

    /// Changes the stored exercise. A value that cannot be stored says why and leaves the old one.
    private func change(_ edit: (inout ExerciseDraft) -> Void) {
        guard let exercise else { return }
        var draft = ExerciseDraft(exercise, unit: settings.weightUnit)
        edit(&draft)
        do {
            let result = try draft.save(to: exerciseID, in: services.exercises, unit: settings.weightUnit, now: services.now())
            self.exercise = result.exercise
            if let problem = result.problems.first {
                saveError = LibraryText.message(for: problem)
            }
        } catch {
            saveError = LibraryText.saveFailure(error)
        }
    }

    private func setArchived(_ isArchived: Bool) {
        do {
            exercise = try LibraryActions.setArchived(isArchived, exercise: exerciseID, services: services)
        } catch {
            saveError = LibraryText.saveFailure(error)
        }
    }

    private func delete() {
        do {
            _ = try services.exercises.remove(exerciseID, now: services.now(), undo: services.undo)
            isClosing = true
            dismiss()
        } catch {
            saveError = LibraryText.saveFailure(error)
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

#Preview("Exercise settings") {
    NavigationStack {
        LibraryExerciseView(exerciseID: UUID())
    }
    .shellPreviewEnvironment()
}
