import LiftCore
import LiftData
import SwiftUI

/// One past workout (docs/DESIGN.md 6.3, drawings 37 and 38): the numbers, then every set with what was still
/// possible, the notes and the walks.
///
/// Identifiers for UI tests: `screen.workoutDetail`, `workoutDetail.name`, `workoutDetail.date`,
/// `workoutDetail.duration|sets|volume`, `workoutDetail.exercise.<id>`, `workoutDetail.set.<id of the first set>`
/// (the sets of one exercise, a button to the change page),
/// `workoutDetail.record`, `workoutDetail.notes`, `workoutDetail.cardio.<id>`, `workoutDetail.missing`,
/// `workoutDetail.menu` with `workoutDetail.edit|repeat|note|delete`.
struct WorkoutDetailView: View {
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: Snapshot?
    @State private var failure: (any Error)?
    @State private var edited: EditedWorkout?
    @State private var editedCardio: CardioRecord?
    @State private var openedExercise: UUID?
    @State private var isOpenWorkoutAlertShown = false
    @State private var isNoteShown = false
    @State private var note = ""
    @State private var saveFailed = false
    @State private var isLeaving = false

    init(workoutID: UUID) {
        self.workoutID = workoutID
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure, isWholeScreen: true) { load() }
            } else if let snapshot {
                if let workout = snapshot.workout {
                    content(workout, snapshot: snapshot)
                } else {
                    EmptyHint("Workout not found", more: "It may have been deleted.")
                        .padding(Theme.Spacing.margin)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .accessibilityIdentifier("workoutDetail.missing")
                }
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let workout = snapshot?.workout, workout.isDone, failure == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    menu(workout)
                }
            }
        }
        .navigationDestination(item: $openedExercise) { id in
            ExerciseDetailView(exerciseID: id)
        }
        .task(id: Trigger(
            history: services.changes.history,
            openWorkout: services.changes.openWorkout,
            library: services.changes.exercises
        )) {
            load()
        }
        .fullScreenCover(item: $edited, onDismiss: afterChange) { workout in
            WorkoutEditView(workoutID: workout.id, scrollTo: workout.exercise)
                .undoToastHost()
        }
        .sheet(item: $editedCardio, onDismiss: load) { entry in
            WalkRunSheet(workoutID: workoutID, editing: entry)
        }
        .alert(
            Text("Another workout is open", comment: "A second workout cannot be started"),
            isPresented: $isOpenWorkoutAlertShown
        ) {
            Button {
                coordinator.restore()
            } label: {
                Text("Go there", comment: "Button: go to the open workout")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        }
        .alert(Text("Note", comment: "Body measurement: label of the note field"), isPresented: $isNoteShown) {
            TextField(text: $note) {
                Text("Note", comment: "Body measurement: label of the note field")
            }
            .accessibilityIdentifier("workoutDetail.noteField")
            Button {
                saveNote()
            } label: {
                Text("Save", comment: "Button: store what was entered and close the sheet")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        }
        .saveFailedAlert("Not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $saveFailed) {
            load()
        }
    }

    // MARK: Menu

    private func menu(_ workout: WorkoutRecord) -> some View {
        Menu {
            Button {
                edited = EditedWorkout(id: workoutID)
            } label: {
                Label {
                    Text("Change this workout", comment: "Past workout menu")
                } icon: {
                    Image(systemName: "pencil")
                }
            }
            .accessibilityIdentifier("workoutDetail.edit")

            Button {
                repeatWorkout()
            } label: {
                Label {
                    Text("Do it again", comment: "Past workout menu: start the same workout")
                } icon: {
                    Image(systemName: "repeat")
                }
            }
            .accessibilityIdentifier("workoutDetail.repeat")

            Button {
                note = workout.notes
                isNoteShown = true
            } label: {
                Label {
                    Text("Add a note", comment: "Past workout menu")
                } icon: {
                    Image(systemName: "note.text")
                }
            }
            .accessibilityIdentifier("workoutDetail.note")

            Divider()

            Button(role: .destructive) {
                deleteWorkout()
            } label: {
                Label {
                    Text("Delete workout", comment: "Past workout menu")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .accessibilityIdentifier("workoutDetail.delete")
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Text("More", comment: "VoiceOver: the menu of a screen"))
        .accessibilityIdentifier("workoutDetail.menu")
    }

    // MARK: Content

    private func content(_ workout: WorkoutRecord, snapshot: Snapshot) -> some View {
        let colors = WorkoutColors(hex: workout.colorHex)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(workout)
                figures(workout, snapshot: snapshot)
                    .padding(.top, Theme.Spacing.xl)
                    .padding(.bottom, Theme.Spacing.l)
                if !workout.notes.isEmpty {
                    Text(verbatim: workout.notes)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .padding(.bottom, Theme.Spacing.m)
                        .accessibilityIdentifier("workoutDetail.notes")
                }
                ForEach(workout.orderedExercises) { entry in
                    RowLine()
                    exercise(entry, snapshot: snapshot, colors: colors)
                }
                ForEach(workout.cardio) { entry in
                    RowLine()
                    cardio(entry)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.workoutDetail")
        }
        .workoutColors(colors)
    }

    private func header(_ workout: WorkoutRecord) -> some View {
        let colors = WorkoutColors(hex: workout.colorHex)
        let day = HistoryText.day(workout.startedAt, now: services.now())
        let time = Self.timeRange(workout)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Theme.Spacing.s) {
                WeekPlate(.done, size: 34)
                    .workoutColors(colors)
                    .accessibilityHidden(true)
                Text(verbatim: workout.name)
                    .typeStyle(.innerTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("workoutDetail.name")
            }
            Text(verbatim: "\(day), \(time)")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.ink)
                .accessibilityIdentifier("workoutDetail.date")
            if workout.isDeload {
                Text("Lighter week").typeStyle(.second).foregroundStyle(Theme.sub)
            }
            if workout.notFeelingWell {
                Text("Not feeling well").typeStyle(.second).foregroundStyle(Theme.sub)
            }
            if let heartRate = workout.averageHeartRate, heartRate.isFinite, heartRate > 0 {
                Text("Average heart rate \(Formatting.number(heartRate, maxDecimals: 0))", comment: "Past workout")
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
            }
        }
    }

    /// "9:42 to 10:30".
    static func timeRange(_ workout: WorkoutRecord, language: DisplayLanguage = .app) -> String {
        let start = DateText.time(workout.startedAt, language: language)
        guard let end = workout.endedAt else { return LTR.isolate(start) }
        let last = DateText.time(end, language: language)
        return String(localized: "\(LTR.isolate(start)) to \(LTR.isolate(last))", bundle: language.bundle)
    }

    private func figures(_ workout: WorkoutRecord, snapshot: Snapshot) -> some View {
        let unit = settings.weightUnit
        let minutes = workout.duration.map { HistoryText.minutes($0) }
        // Warm-ups do not count, as everywhere.
        let sets = workout.countedDoneSetCount
        return AdaptiveStack(spacing: Theme.Spacing.l, rowAlignment: .top) {
            figure(
                minutes.map { String($0) } ?? Formatting.blank,
                minutes == 1
                    ? String(localized: "minute", bundle: .appLanguage, comment: "Past workout: under the number 1")
                    : String(localized: "minutes", bundle: .appLanguage, comment: "Past workout: under the number of minutes"),
                "workoutDetail.duration"
            )
            figure(
                String(sets),
                sets == 1
                    ? String(localized: "set", bundle: .appLanguage, comment: "Past workout: under the number 1")
                    : String(localized: "sets", bundle: .appLanguage, comment: "Past workout: under the number of sets"),
                "workoutDetail.sets"
            )
            figure(
                HistoryText.volumeNumber(snapshot.volumeKg, unit: unit),
                String(localized: "\(unit.shortName()) in total", bundle: .appLanguage, comment: "Past workout: under the weight lifted in total"),
                "workoutDetail.volume"
            )
        }
    }

    private func figure(_ value: String, _ caption: String, _ identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value)
                .font(.system(size: 34, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: caption)
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: caption))
        .accessibilityValue(Text(verbatim: value))
        .accessibilityIdentifier(identifier)
    }

    private func exercise(_ entry: WorkoutExerciseRecord, snapshot: Snapshot, colors: WorkoutColors) -> some View {
        let library = snapshot.exercises[entry.exerciseID]
        let unit = settings.weightUnit
        let isHeaviest = snapshot.records.contains {
            $0.exerciseID == entry.exerciseID && $0.kind == .heaviestWeight
        }
        return HStack(alignment: .top, spacing: Theme.Spacing.m) {
            PersonCircle(library.map { ExerciseVisual($0) } ?? ExerciseVisual(group: .chest), size: 46)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Button {
                    openedExercise = entry.exerciseID
                } label: {
                    Text(verbatim: snapshot.exerciseNames[entry.exerciseID] ?? Formatting.blank)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(FadingButtonStyle())
                .disabled(library == nil)
                .accessibilityIdentifier("workoutDetail.exercise.\(entry.id.uuidString)")
                if let library, let caption = WeightCaption.text(library.loadType),
                   entry.sets.contains(where: { $0.isDone && $0.weightKg != nil }) {
                    Text(verbatim: caption).typeStyle(.small).foregroundStyle(Theme.sub)
                }
                if let machine = entry.machine, !machine.isEmpty {
                    Text(verbatim: machine).typeStyle(.second).foregroundStyle(Theme.sub)
                }
                let sets = entry.orderedSets.filter(\.isDone)
                if sets.isEmpty {
                    Text("No sets logged", comment: "Workout detail: an exercise of the workout has no done set")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                if let first = sets.first {
                    // A tap opens the change page at this exercise: correcting a set needs no menu.
                    Button {
                        edited = EditedWorkout(id: workoutID, exercise: entry.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(PastSetWords.groups(sets), id: \.first?.id) { group in
                                setLine(group, of: library, unit: unit)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityHint(Text("Opens this workout for changes", comment: "VoiceOver hint: a tap on the sets of a past workout"))
                    .accessibilityIdentifier("workoutDetail.set.\(first.id.uuidString)")
                }
                if isHeaviest {
                    Text("Heaviest yet", comment: "A new heaviest weight")
                        .typeStyle(.second)
                        .fontWeight(.medium)
                        .foregroundStyle(colors.text)
                        .accessibilityIdentifier("workoutDetail.record")
                }
                if !entry.notes.isEmpty {
                    Text(verbatim: entry.notes).typeStyle(.second).foregroundStyle(Theme.sub)
                }
            }
        }
        .padding(.vertical, Theme.Spacing.m)
    }

    private func setLine(_ group: [SetRecord], of exercise: ExerciseRecord?, unit: WeightUnit) -> some View {
        let values = PastSetWords.line(group, exercise: exercise, unit: unit)
        let possible = PastSetWords.answer(group.first?.rir)
        return AdaptiveStack(spacing: Theme.Spacing.xxs) {
            Text(verbatim: values)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let possible {
                Text(verbatim: possible)
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
            }
        }
    }

    private func cardio(_ entry: CardioRecord) -> some View {
        Button { editedCardio = entry } label: {
            PastRow(title: HistoryText.cardioName(entry), second: HistoryRootView.cardioLine(entry), showsChevron: true) {
                Image(systemName: HistoryCardioSymbol.name(for: entry))
                    .font(.system(size: 20))
                    .foregroundStyle(Theme.sub)
            }
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workoutDetail.cardio.\(entry.id.uuidString)")
    }

    // MARK: Actions

    private func repeatWorkout() {
        do {
            let new = try services.workouts.repeatWorkout(
                past: workoutID,
                notFeelingWell: services.isEasyDay,
                now: services.now()
            )
            // The shell follows the store as well; opening here does not wait for it.
            coordinator.open(workoutID: new.id)
        } catch StoreError.openWorkoutExists {
            isOpenWorkoutAlertShown = true
        } catch {
            saveFailed = true
        }
    }

    private func saveNote() {
        do {
            try services.workouts.setNotes(
                note.trimmingCharacters(in: .whitespacesAndNewlines), in: workoutID, now: services.now()
            )
            load()
        } catch {
            saveFailed = true
        }
    }

    private func deleteWorkout() {
        isLeaving = true
        do {
            try services.workouts.deleteWorkout(workoutID, now: services.now(), undo: services.undo)
            dismiss()
        } catch {
            isLeaving = false
            saveFailed = true
        }
    }

    /// The change can end with the workout deleted: then this page closes as well.
    private func afterChange() {
        load()
        if failure == nil, snapshot?.workout == nil { dismiss() }
    }

    // MARK: Data

    struct Snapshot {
        var workout: WorkoutRecord?
        var exerciseNames: [UUID: String]
        var exercises: [UUID: ExerciseRecord] = [:]
        var loadTypes: [UUID: LoadType] = [:]
        var records: [PersonalRecordEvent] = []
        var volumeKg: Double?
    }

    static func snapshot(
        of workoutID: UUID,
        workouts: WorkoutStore,
        exercises: ExerciseStore
    ) throws(StoreError) -> Snapshot {
        guard let workout = try workouts.workout(id: workoutID) else {
            return Snapshot(workout: nil, exerciseNames: [:])
        }
        let library = try exercises.exercisesByID()
        var names: [UUID: String] = [:]
        var loadTypes: [UUID: LoadType] = [:]
        for entry in workout.exercises {
            names[entry.exerciseID] = library[entry.exerciseID]?.name
            loadTypes[entry.exerciseID] = library[entry.exerciseID]?.loadType
        }
        // A record is judged per exercise, so the load types of this workout's exercises are enough.
        var records: [PersonalRecordEvent] = []
        if workout.isDone {
            let history = try workouts.history()
            records = PersonalRecords.newRecords(in: workout, history: history, loadTypes: loadTypes)
        }
        return Snapshot(
            workout: workout,
            exerciseNames: names,
            exercises: library,
            loadTypes: loadTypes,
            records: records,
            volumeKg: HistoryIndex.volume(of: workout, loadTypes: loadTypes)
        )
    }

    private func load() {
        guard !isLeaving else { return }
        do {
            snapshot = try Self.snapshot(of: workoutID, workouts: services.workouts, exercises: services.exercises)
            failure = nil
        } catch {
            failure = error
        }
    }

    private struct Trigger: Equatable {
        var history: Int
        var openWorkout: Int
        var library: Int
    }

    private struct EditedWorkout: Identifiable {
        let id: UUID
        /// The exercise the change page starts at.
        var exercise: UUID?
    }
}
