import LiftCore
import LiftData
import SwiftUI

/// The workout screen itself: navigation bar, the list of exercises and cardio, the bottom bar and
/// every sheet. Used for logging an open workout and for editing a finished one
/// (``WorkoutScreenModel/Mode``).
struct WorkoutScreen: View {
    @Bindable var model: WorkoutScreenModel

    @Environment(SharedSettings.self) private var settings
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Asks before the open workout is discarded.
    @State private var confirmsDiscard = false
    /// Asks before the edit of a finished workout drops sets that are not marked done.
    @State private var confirmsEditClose = false
    /// Asks when the edit of a finished workout would leave nothing in it.
    @State private var confirmsDeleteEmptied = false

    var body: some View {
        NavigationStack {
            content
                .screenBackground()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .navigationDestination(item: $model.historyExerciseID) { exerciseID in
                    ExerciseDetailView(exerciseID: exerciseID)
                }
        }
        .sheet(item: $model.sheet, onDismiss: sheetClosed) { sheet in
            // A screen cannot show an alert while its sheet is open, so the sheet shows the failure.
            sheetContent(sheet)
                .modifier(WorkoutFailureAlert(model: model, isActive: true))
        }
        .modifier(WorkoutFailureAlert(model: model, isActive: model.sheet == nil))
        .confirmationDialog(
            Text("Discard this workout?", comment: "Workout: title of the question before the open workout is deleted"),
            isPresented: $confirmsDiscard,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                discard()
            } label: {
                Text("Discard workout", comment: "Button: delete the open workout with everything logged in it")
            }
            .accessibilityIdentifier("workout.discard.confirm")
            Button(role: .cancel) {} label: {
                Text("Keep logging", comment: "Button: go back to the open workout without finishing or discarding it")
            }
        } message: {
            Text(
                "Everything logged in this workout is deleted.",
                comment: "Workout: message of the question before the open workout is deleted"
            )
        }
        .confirmationDialog(
            Text("Sets not marked done", comment: "Edit workout: title of the question before sets that are not done are dropped"),
            isPresented: $confirmsEditClose,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                closeEditing()
            } label: {
                Text("Remove them and close", comment: "Edit workout: drop the sets that are not marked done and close")
            }
            .accessibilityIdentifier("workout.done.confirm")
            Button(role: .cancel) {} label: {
                Text("Keep editing", comment: "Edit workout: go back to the workout")
            }
        } message: {
            NotDoneWarning.text(count: model.workout?.notDoneSetCount ?? 0)
        }
        .alert(
            Text("Nothing is left in this workout", comment: "Edit workout: title of the question when no set is marked done any more"),
            isPresented: $confirmsDeleteEmptied
        ) {
            Button(role: .destructive) {
                if model.deleteEditedWorkout() {
                    dismiss()
                }
            } label: {
                Text("Delete workout", comment: "Edit workout: delete the workout that has no done set left")
            }
            .accessibilityIdentifier("workout.done.delete")
            Button(role: .cancel) {} label: {
                Text("Keep editing", comment: "Edit workout: go back to the workout")
            }
        } message: {
            Text("Mark a set as done to keep the workout.", comment: "Edit workout: explains the question when no set is marked done any more")
        }
        // An open workout that was finished or deleted somewhere else has nothing left to log.
        .onChange(of: model.hasEndedElsewhere, initial: true) { _, hasEnded in
            if hasEnded {
                model.services.restTimer.clear(ifWorkout: model.workoutID)
                coordinator.close()
            }
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .loading:
            Color.clear
        case .missing:
            EmptyState(
                systemImage: "questionmark.folder",
                title: "Workout not found",
                message: "It may have been deleted."
            )
        case .failed:
            if let error = model.loadError {
                ErrorState(error) { model.load() }
            }
        case .ready:
            if let workout = model.workout {
                WorkoutList(model: model, workout: workout, unit: settings.weightUnit)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        WorkoutBottomBar(model: model, workout: workout, unit: settings.weightUnit)
                    }
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            WorkoutTitle(workout: model.workout, isEditing: model.isEditing)
        }
        if model.phase == .ready, let workout = model.workout {
            if model.isEditing {
                ToolbarItem(placement: .topBarLeading) {
                    menu(workout)
                }
                ToolbarItem(placement: .confirmationAction) {
                    doneButton
                }
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    minimiseButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    menu(workout)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        model.sheet = .finish
                    } label: {
                        Text("Finish", comment: "Workout: button in the navigation bar that opens the finish summary")
                    }
                    .accessibilityIdentifier("workout.finish")
                }
            }
        } else if model.mode == .logging || coordinator.openWorkoutID == model.workoutID {
            ToolbarItem(placement: .topBarLeading) {
                minimiseButton
            }
        } else {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    dismiss()
                } label: {
                    Text("Done", comment: "Button: close a sheet or dismiss a message")
                }
                .accessibilityIdentifier("workout.done")
            }
        }
    }

    private var minimiseButton: some View {
        Button {
            coordinator.minimise()
        } label: {
            Label {
                Text("Minimise workout", comment: "Button: hide the open workout and show the tabs")
            } icon: {
                Image(systemName: "chevron.down")
            }
        }
        .accessibilityIdentifier("workout.minimise")
    }

    private var doneButton: some View {
        Button {
            if (model.workout?.notDoneSetCount ?? 0) > 0, !model.wouldSaveEmptyWorkout {
                confirmsEditClose = true
            } else {
                closeEditing()
            }
        } label: {
            Text("Done", comment: "Button: close a sheet or dismiss a message")
        }
        .accessibilityIdentifier("workout.done")
    }

    private func menu(_ workout: WorkoutRecord) -> some View {
        Menu {
            Button {
                model.sheet = .workoutNotes
            } label: {
                Label {
                    Text("Workout notes", comment: "Workout menu: write a note about the whole workout")
                } icon: {
                    Image(systemName: "note.text")
                }
            }
            .accessibilityIdentifier("workout.menu.notes")

            Toggle(isOn: notFeelingWell(workout)) {
                Label {
                    Text("Not feeling well", comment: "Workout menu: switch that makes the suggestions lighter for this workout")
                } icon: {
                    Image(systemName: "bandage")
                }
            }
            .accessibilityIdentifier("workout.menu.notFeelingWell")

            Divider()

            Button {
                model.sheet = .addExercise
            } label: {
                Label {
                    Text("Add exercise", comment: "Button: add an exercise to a workout or a plan day")
                } icon: {
                    Image(systemName: "plus")
                }
            }
            .accessibilityIdentifier("workout.menu.addExercise")

            Button {
                model.sheet = .cardio(cardioID: nil)
            } label: {
                Label {
                    Text("Add cardio", comment: "Workout: add a cardio entry (walk, treadmill) to the workout")
                } icon: {
                    Image(systemName: "figure.run")
                }
            }
            .accessibilityIdentifier("workout.menu.addCardio")

            Button {
                model.sheet = .reorder
            } label: {
                Label {
                    Text("Reorder exercises", comment: "Workout menu: open the list in which exercises are dragged into a new order")
                } icon: {
                    Image(systemName: "arrow.up.arrow.down")
                }
            }
            .disabled(workout.exercises.count < 2)
            .accessibilityIdentifier("workout.menu.reorder")

            if !model.isEditing {
                Divider()
                Button(role: .destructive) {
                    confirmsDiscard = true
                } label: {
                    Label {
                        Text("Discard workout", comment: "Button: delete the open workout with everything logged in it")
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
                .accessibilityIdentifier("workout.menu.discard")
            }
        } label: {
            Label {
                Text("Workout options", comment: "VoiceOver label of the menu button of the workout screen")
            } icon: {
                Image(systemName: "ellipsis")
            }
        }
        .accessibilityIdentifier("workout.menu")
    }

    private func notFeelingWell(_ workout: WorkoutRecord) -> Binding<Bool> {
        Binding(
            get: { workout.notFeelingWell },
            set: { model.setNotFeelingWell($0) }
        )
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: WorkoutSheet) -> some View {
        switch sheet {
        case .setEditor(let setID):
            SetEditorSheet(model: model, setID: setID)
        case .swap(let entryID):
            WorkoutSwapSheet(model: model, entryID: entryID)
        case .addExercise:
            ExercisePickerSheet(
                title: "Add exercise",
                excluding: Set(model.workout?.exercises.map(\.exerciseID) ?? [])
            ) { exercise in
                model.addExercise(exercise.id)
            }
        case .reorder:
            WorkoutReorderSheet(model: model)
        case .workoutNotes:
            WorkoutNoteSheet(
                kind: .workout,
                subject: model.workout?.name ?? "",
                text: model.workout?.notes ?? ""
            ) { text in
                model.setWorkoutNotes(text)
            }
        case .exerciseNotes(let entryID):
            WorkoutNoteSheet(
                kind: .exercise,
                subject: model.entry(entryID).map { model.name(of: $0) } ?? "",
                text: model.entry(entryID)?.notes ?? ""
            ) { text in
                model.setNotes(text, forEntry: entryID)
            }
        case .machine(let entryID):
            WorkoutNoteSheet(
                kind: .machine,
                subject: model.entry(entryID).map { model.name(of: $0) } ?? "",
                text: model.entry(entryID)?.machine ?? ""
            ) { text in
                model.setMachine(text, forEntry: entryID)
            }
        case .cardio(let cardioID):
            WorkoutCardioSheet(model: model, cardioID: cardioID)
        case .finish:
            WorkoutFinishSheet(model: model)
        }
    }

    /// After the finish sheet closed on a finished or discarded workout the screen has nothing left to
    /// show: back to the tabs.
    private func sheetClosed() {
        if model.finished != nil || model.wasDiscarded {
            coordinator.close()
        }
    }

    // MARK: Actions

    private func discard() {
        if model.discard() {
            coordinator.close()
        }
    }

    private func closeEditing() {
        if model.wouldSaveEmptyWorkout {
            confirmsDeleteEmptied = true
        } else if model.finishEditing() {
            dismiss()
        }
    }
}

// MARK: - Failure

/// Shows an action that failed. Nothing fails silently: the text stays in the model until **OK** is
/// tapped, so an alert that could not be shown while a sheet was closing appears after it.
private struct WorkoutFailureAlert: ViewModifier {
    let model: WorkoutScreenModel
    /// `false` while something in front of this view shows the failure instead.
    let isActive: Bool

    func body(content: Content) -> some View {
        content.alert(
            Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
            isPresented: Binding(
                get: { isActive && model.actionFailure != nil },
                set: { _ in }
            )
        ) {
            Button(role: .cancel) {
                model.actionFailure = nil
            } label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: {
            Text(verbatim: model.actionFailure ?? "")
        }
    }
}

// MARK: - Title

/// The title in the navigation bar. While logging: the plate colour and name of the workout and the
/// time since it started. While editing: the date of the workout and its name.
///
/// The elapsed time is computed from the start of the workout every second; nothing counts.
private struct WorkoutTitle: View {
    let workout: WorkoutRecord?
    let isEditing: Bool

    @Environment(AppServices.self) private var services

    var body: some View {
        Group {
            if let workout {
                VStack(spacing: 0) {
                    if isEditing {
                        Text(verbatim: DateText.fullDay(workout.startedAt))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        PlateBadge(workout.name, colorHex: workout.colorHex)
                            .font(.caption)
                            .lineLimit(1)
                    } else {
                        PlateBadge(workout.name, colorHex: workout.colorHex)
                            .lineLimit(1)
                        TimelineView(.periodic(from: workout.startedAt, by: 1)) { _ in
                            Text(verbatim: DurationText.clock(workout.elapsed(at: services.now())))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .accessibilityLabel(Text(
                                    "Duration",
                                    comment: "Caption of the length of a workout"
                                ))
                                .accessibilityValue(Text(verbatim: DurationText.spoken(workout.elapsed(at: services.now()))))
                        }
                    }
                }
            } else {
                Text("Workout", comment: "Title of the open workout when its name is not available")
                    .font(.headline)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("screen.workout")
    }
}

// MARK: - List

/// The scrolling part of the screen: one section per exercise, the cardio entries and the buttons that
/// add more.
private struct WorkoutList: View {
    let model: WorkoutScreenModel
    let workout: WorkoutRecord
    let unit: WeightUnit

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let entries = workout.orderedExercises
        ScrollViewReader { proxy in
            List {
                if workout.notFeelingWell || !workout.notes.isEmpty {
                    Section {
                        if workout.notFeelingWell {
                            ReasonLine(.info, text: "Not feeling well: suggestions stay light today.")
                                .accessibilityIdentifier("workout.notFeelingWell")
                        }
                        if !workout.notes.isEmpty {
                            WorkoutNoteRow(systemImage: "note.text", text: workout.notes, label: "Workout notes") {
                                model.sheet = .workoutNotes
                            }
                            .accessibilityIdentifier("workout.notes")
                        }
                    }
                }

                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    WorkoutExerciseSection(
                        model: model,
                        entry: entry,
                        index: index,
                        count: entries.count,
                        exercise: model.exercise(of: entry),
                        unit: unit,
                        isEditing: model.isEditing,
                        notFeelingWell: workout.notFeelingWell
                    )
                }

                if !workout.cardio.isEmpty {
                    WorkoutCardioSection(model: model, cardio: workout.cardio)
                }

                if entries.isEmpty && workout.cardio.isEmpty {
                    Section {
                        EmptyState(
                            systemImage: "dumbbell",
                            title: "No exercises in this workout",
                            message: "Add an exercise or a cardio entry to start logging."
                        )
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("workout.empty")
                    }
                }

                Section {
                    Button {
                        model.sheet = .addExercise
                    } label: {
                        Label {
                            Text("Add exercise", comment: "Button: add an exercise to a workout or a plan day")
                        } icon: {
                            Image(systemName: "plus")
                        }
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                    .accessibilityIdentifier("workout.addExercise")

                    Button {
                        model.sheet = .cardio(cardioID: nil)
                    } label: {
                        Label {
                            Text("Add cardio", comment: "Workout: add a cardio entry (walk, treadmill) to the workout")
                        } icon: {
                            Image(systemName: "figure.run")
                        }
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                    .accessibilityIdentifier("workout.addCardio")
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.scrollTarget) { _, target in
                guard let target else { return }
                withAnimation(Theme.Motion.standard(reduceMotion: reduceMotion)) {
                    proxy.scrollTo(target, anchor: .top)
                }
                model.scrollTarget = nil
            }
        }
    }
}

/// A row that shows a note (of the workout, of an exercise, a machine setting) and opens its sheet.
struct WorkoutNoteRow: View {
    let systemImage: String
    let text: String
    let label: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                // What the user wrote: shown as typed, in any language.
                Text(verbatim: text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(verbatim: text))
        .accessibilityAddTraits(.isButton)
    }
}

/// The sentence that says how many sets are not marked done and will be lost.
enum NotDoneWarning {
    /// "3 sets are not marked done and will not be saved."
    static func text(count: Int) -> Text {
        if count == 1 {
            return Text(
                "1 set is not marked done and will not be saved.",
                comment: "Finish workout: warning when exactly one set is not marked done"
            )
        }
        return Text(
            "\(count) sets are not marked done and will not be saved.",
            comment: "Finish workout: warning with the number of sets that are not marked done"
        )
    }
}
