import LiftCore
import LiftData
import SwiftUI

/// Changing a past workout (docs/DESIGN.md 6.3, drawing 37b). Every change is stored at once; the cross puts the
/// workout back as it was, **Save** keeps it. No timer, no question.
///
/// Identifiers for UI tests: `screen.workoutEdit`, `workoutEdit.cancel`, `workoutEdit.done`, `workoutEdit.date`,
/// `workoutEdit.start`, `workoutEdit.end`, `workoutEdit.tick.<set id>`, `workoutEdit.set.<set id>`,
/// `workoutEdit.addSet.<exercise id>`, `workoutEdit.swap.<exercise id>`, `workoutEdit.takeOut.<exercise id>`,
/// `workoutEdit.addExercise`.
struct WorkoutEditView: View {
    let workoutID: UUID
    /// The exercise (`WorkoutExerciseRecord.id`) the page starts at.
    var scrollTo: UUID? = nil

    private enum Picking: Identifiable {
        case add
        case swap(UUID)

        var id: UUID? {
            if case .swap(let id) = self { id } else { nil }
        }
    }

    private struct EditedSet: Identifiable {
        let id: UUID
    }

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var original: WorkoutRecord?
    @State private var snapshot: WorkoutDetailView.Snapshot?
    @State private var picking: Picking?
    @State private var editedSet: EditedSet?
    @State private var asksToDiscard = false
    @State private var asksToDrop = false
    @State private var asksToDelete = false
    @State private var saveFailed = false

    private var workout: WorkoutRecord? { snapshot?.workout }

    /// The exercise that is swapped: the picker is titled after it and shows its part of the body first.
    private func replaced(by picking: Picking) -> ExerciseRecord? {
        guard let entry = workout?.exercises.first(where: { $0.id == picking.id }) else { return nil }
        return snapshot?.exercises[entry.exerciseID]
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    if let workout {
                        content(workout)
                    }
                }
                .task(id: workout?.id) {
                    guard let scrollTo, workout != nil else { return }
                    // The rows have to be laid out before they can be scrolled to.
                    try? await Task.sleep(for: .milliseconds(100))
                    proxy.scrollTo(scrollTo, anchor: .top)
                }
            }
            .screenBackground()
            .workoutColors(WorkoutColors(hex: workout?.colorHex ?? ""))
            .navigationTitle(Text("Change this workout", comment: "Past workout menu"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if workout != original { asksToDiscard = true } else { dismiss() }
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("Close", comment: "Button: close a sheet; what was entered stays saved"))
                    .accessibilityIdentifier("workoutEdit.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let workout, PastWorkoutRules.isNothingLeft(of: workout) {
                            asksToDelete = true
                        } else if openSets.isEmpty {
                            finish()
                        } else {
                            asksToDrop = true
                        }
                    } label: {
                        Text("Save", comment: "Button: store what was entered and close the sheet")
                            .foregroundStyle(WorkoutColors(hex: workout?.colorHex ?? "").text)
                    }
                    .accessibilityIdentifier("workoutEdit.done")
                }
            }
            .confirmationDialog(
                Text("Throw away the changes?", comment: "Changing a past workout: question of the cross"),
                isPresented: $asksToDiscard, titleVisibility: .visible
            ) {
                Button(role: .destructive) { discard() } label: {
                    Text("Throw away", comment: "Changing a past workout: put it back as it was")
                }
                .accessibilityIdentifier("workoutEdit.discard")
            }
            .alert(
                Text("Sets not ticked: \(openSets.count). They will go.", comment: "Changing a past workout: Done with open sets"),
                isPresented: $asksToDrop
            ) {
                Button(role: .destructive) { finish() } label: {
                    Text("Save without these sets", comment: "Changing a past workout: Save while some sets are not ticked")
                }
                Button(role: .cancel) {} label: {
                    Text("Not now", comment: "Button: close a message without doing anything")
                }
            }
            .alert(
                Text("No set is left.", comment: "Changing a past workout: Done with nothing left in it"),
                isPresented: $asksToDelete
            ) {
                Button(role: .destructive) { deleteWorkout() } label: {
                    Text("Delete workout", comment: "Past workout menu")
                }
                Button(role: .cancel) {} label: {
                    Text("Keep editing", comment: "Changing a past workout: do not delete it, go on changing it")
                }
            }
        }
        .interactiveDismissDisabled()
        .sheet(item: $picking) { picking in
            ExercisePickerSheet(
                title: picking.id == nil
                    ? LocalizedStringResource("Add exercise", comment: "Button")
                    : LocalizedStringResource("Swap", comment: "Button: replace an exercise"),
                excluding: Set(workout?.exercises.map(\.exerciseID) ?? []),
                replacing: replaced(by: picking)
            ) { exercise in
                change {
                    if let entry = picking.id {
                        _ = try services.workouts.swapExercise(entry, with: exercise.id, in: workoutID, now: services.now())
                    } else {
                        _ = try services.workouts.addExercise(exercise.id, to: workoutID, now: services.now())
                    }
                }
            }
        }
        .sheet(item: $editedSet, onDismiss: load) { set in
            PastSetSheet(workoutID: workoutID, setID: set.id)
        }
        .saveFailedAlert("Not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $saveFailed) {
            load()
        }
        .task(id: services.changes.history) { load() }
    }

    private var openSets: [UUID] {
        workout?.exercises.flatMap(\.sets).filter { !$0.isDone }.map(\.id) ?? []
    }

    private func content(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            times(workout)
                .padding(.bottom, Theme.Spacing.m)
            ForEach(workout.orderedExercises) { entry in
                RowLine()
                exercise(entry)
                    .id(entry.id)
            }
            RowLine()
            TextButton("Add exercise", systemImage: "plus") { picking = .add }
                .padding(.vertical, Theme.Spacing.s)
                .accessibilityIdentifier("workoutEdit.addExercise")
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.bottom, Theme.Spacing.xxl)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.workoutEdit")
    }

    private func times(_ workout: WorkoutRecord) -> some View {
        let start = Binding(
            get: { workout.startedAt },
            set: { newValue in
                setTimes(PastWorkoutRules.times(movingStartOf: workout, to: newValue, now: services.now()))
            }
        )
        return VStack(spacing: 0) {
            DatePicker(selection: start, in: ...services.now(), displayedComponents: .date) {
                Text("Date", comment: "Name of the date of something")
            }
            .frame(minHeight: 52)
            .accessibilityIdentifier("workoutEdit.date")
            RowLine()
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                Text("Time", comment: "Changing a past workout: start and end")
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Theme.Spacing.xs) {
                    DatePicker(selection: start, displayedComponents: .hourAndMinute) {
                        Text("Start", comment: "Time a workout started")
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("workoutEdit.start")
                    if let ended = workout.endedAt {
                        Text("to", comment: "Between the start and the end of a workout")
                            .foregroundStyle(Theme.sub)
                            .fixedSize()
                        DatePicker(
                            selection: Binding(get: { ended }, set: { picked in
                                let end = PastWorkoutRules.end(
                                    at: picked, start: workout.startedAt, now: services.now(), calendar: .current
                                )
                                setTimes(PastWorkoutRules.Times(start: workout.startedAt, end: end))
                            }),
                            displayedComponents: .hourAndMinute
                        ) {
                            Text("End", comment: "Time a workout ended")
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("workoutEdit.end")
                    }
                }
                // The word between the times keeps its room; the label gives way.
                .layoutPriority(1)
            }
            .frame(minHeight: 52)
        }
        .typeStyle(.body)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Theme.Spacing.m)
        .cardBackground()
        .padding(.top, Theme.Spacing.s)
    }

    private func exercise(_ entry: WorkoutExerciseRecord) -> some View {
        let library = snapshot?.exercises[entry.exerciseID]
        return VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            HStack(spacing: Theme.Spacing.m) {
                PersonCircle(library.map { ExerciseVisual($0) } ?? ExerciseVisual(group: .chest), size: 46)
                    .accessibilityHidden(true)
                Text(verbatim: library?.name ?? Formatting.blank)
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(entry.orderedSets) { set in
                setRow(set, of: library)
            }
            AdaptiveStack(spacing: Theme.Spacing.l) {
                TextButton("Add set", systemImage: "plus") {
                    change { _ = try services.workouts.addSet(toExercise: entry.id, in: workoutID, now: services.now()) }
                }
                .accessibilityIdentifier("workoutEdit.addSet.\(entry.id.uuidString)")
                TextButton("Swap", systemImage: "arrow.right.arrow.left", kind: .neutral) { picking = .swap(entry.id) }
                    .accessibilityIdentifier("workoutEdit.swap.\(entry.id.uuidString)")
                TextButton("Take out", systemImage: "trash", kind: .neutral) {
                    change {
                        _ = try services.workouts.removeExercise(
                            entry.id, from: workoutID, now: services.now(), undo: services.undo
                        )
                    }
                }
                .accessibilityIdentifier("workoutEdit.takeOut.\(entry.id.uuidString)")
            }
        }
        .padding(.vertical, Theme.Spacing.m)
    }

    private func setRow(_ set: SetRecord, of exercise: ExerciseRecord?) -> some View {
        let values = WorkoutWords.result(of: set, exercise: exercise, unit: settings.weightUnit)
        return HStack(spacing: Theme.Spacing.s) {
            Button {
                toggle(set)
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(WorkoutColors(hex: workout?.colorHex ?? "").text)
                    .opacity(set.isDone ? 1 : 0)
                    .frame(width: 34, height: 34)
                    .background(set.isDone ? Theme.soft : .clear, in: Circle())
                    .overlay(Circle().strokeBorder(set.isDone ? .clear : Theme.soft2, lineWidth: 2))
                    .minimumHitTarget()
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityLabel(Text("Workout or set is done", comment: "State, not a button: under a plate of the week, and VoiceOver for the tick of a set"))
            .accessibilityAddTraits(set.isDone ? .isSelected : [])
            .accessibilityIdentifier("workoutEdit.tick.\(set.id.uuidString)")
            Button {
                editedSet = EditedSet(id: set.id)
            } label: {
                HStack(spacing: Theme.Spacing.s) {
                    Text(verbatim: values)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let possible = PastSetWords.answer(set.rir) {
                        Text(verbatim: possible)
                            .typeStyle(.second)
                            .foregroundStyle(Theme.sub)
                    }
                    Image(systemName: "pencil")
                        .foregroundStyle(Theme.sub)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 46)
                .contentShape(.rect)
            }
            .buttonStyle(FadingButtonStyle())
            .accessibilityIdentifier("workoutEdit.set.\(set.id.uuidString)")
        }
    }

    private func toggle(_ set: SetRecord) {
        let done = PastWorkoutRules.tickTime(of: set.id, original: original, workout: workout, now: services.now())
        change {
            _ = try services.workouts.updateSet(set.id, in: workoutID, now: services.now()) {
                $0.completedAt = set.isDone ? nil : done
            }
        }
    }

    private func setTimes(_ times: PastWorkoutRules.Times) {
        change {
            _ = try services.workouts.setTimes(
                startedAt: times.start, endedAt: times.end, in: workoutID, now: services.now()
            )
        }
    }

    /// Sets without a tick go, and with them the exercises that have none left.
    private func finish() {
        do {
            for id in openSets {
                _ = try services.workouts.removeSet(id, in: workoutID, now: services.now())
            }
            if let left = try services.workouts.workout(id: workoutID) {
                for id in PastWorkoutRules.emptied(in: left, original: original) {
                    _ = try services.workouts.removeExercise(id, from: workoutID, now: services.now())
                }
            }
            dismiss()
        } catch {
            saveFailed = true
            load()
        }
    }

    /// Deletes the workout as it was before the change: Undo brings all of it back.
    private func deleteWorkout() {
        do {
            if let original { _ = try services.workouts.restoreWorkout(original) }
            try services.workouts.deleteWorkout(workoutID, now: services.now(), undo: services.undo)
            dismiss()
        } catch {
            saveFailed = true
            load()
        }
    }

    private func discard() {
        guard let original else { return dismiss() }
        do {
            _ = try services.workouts.restoreWorkout(original)
            // What was taken out is back; its message must not bring it back a second time.
            dismiss()
        } catch {
            saveFailed = true
        }
    }

    private func change(_ body: () throws -> Void) {
        do {
            try body()
        } catch {
            saveFailed = true
        }
        load()
    }

    private func load() {
        do {
            let new = try WorkoutDetailView.snapshot(of: workoutID, workouts: services.workouts, exercises: services.exercises)
            snapshot = new
            if original == nil { original = new.workout }
        } catch {
            saveFailed = true
        }
    }
}
