import LiftCore
import LiftData
import SwiftUI

/// Changing a past workout (docs/DESIGN.md 6.3, drawing 37b). Every change is stored at once; the cross puts the
/// workout back as it was, **Done** keeps it. No timer, no question.
///
/// Identifiers for UI tests: `screen.workoutEdit`, `workoutEdit.cancel`, `workoutEdit.done`, `workoutEdit.date`,
/// `workoutEdit.start`, `workoutEdit.end`, `workoutEdit.tick.<set id>`, `workoutEdit.set.<set id>`,
/// `workoutEdit.addSet.<exercise id>`, `workoutEdit.swap.<exercise id>`, `workoutEdit.takeOut.<exercise id>`,
/// `workoutEdit.addExercise`.
struct WorkoutEditView: View {
    let workoutID: UUID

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
    @State private var saveFailed = false

    private var workout: WorkoutRecord? { snapshot?.workout }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let workout {
                    content(workout)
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
                        if openSets.isEmpty { dismiss() } else { asksToDrop = true }
                    } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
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
                Button(role: .destructive) { dropOpenSets() } label: {
                    Text("Done", comment: "Button: close a sheet or dismiss a message")
                }
                Button(role: .cancel) {} label: {
                    Text("Not now", comment: "Button: close a message without doing anything")
                }
            }
        }
        .interactiveDismissDisabled()
        .sheet(item: $picking) { picking in
            ExercisePickerSheet(
                title: picking.id == nil
                    ? LocalizedStringResource("Add exercise", comment: "Button")
                    : LocalizedStringResource("Swap", comment: "Button: replace an exercise"),
                excluding: Set(workout?.exercises.map(\.exerciseID) ?? [])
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
                // Another day or start keeps the length of the workout.
                let end = workout.endedAt.map { $0.addingTimeInterval(newValue.timeIntervalSince(workout.startedAt)) }
                setTimes(newValue, end)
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
                        Text("to", comment: "Between the start and the end of a workout").foregroundStyle(Theme.sub)
                        DatePicker(
                            selection: Binding(get: { ended }, set: { setTimes(workout.startedAt, max($0, workout.startedAt)) }),
                            displayedComponents: .hourAndMinute
                        ) {
                            Text("End", comment: "Time a workout ended")
                        }
                        .labelsHidden()
                        .accessibilityIdentifier("workoutEdit.end")
                    }
                }
            }
            .frame(minHeight: 52)
        }
        .typeStyle(.body)
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Theme.Spacing.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous))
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
                    if let possible = WorkoutWords.answer(set.rir) {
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
        let done = workout?.endedAt ?? services.now()
        change {
            _ = try services.workouts.updateSet(set.id, in: workoutID, now: services.now()) {
                $0.completedAt = set.isDone ? nil : done
            }
        }
    }

    private func setTimes(_ start: Date, _ end: Date?) {
        change { _ = try services.workouts.setTimes(startedAt: start, endedAt: end, in: workoutID, now: services.now()) }
    }

    private func dropOpenSets() {
        let ids = openSets
        change {
            for id in ids {
                _ = try services.workouts.removeSet(id, in: workoutID, now: services.now())
            }
        }
        dismiss()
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
