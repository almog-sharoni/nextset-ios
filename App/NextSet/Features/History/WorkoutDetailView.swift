import LiftCore
import LiftData
import SwiftUI

/// One finished workout (docs/DESIGN.md 4.3): when it was, the header figures (duration, sets, volume,
/// records), the records it set, its notes, every exercise with all its sets and its cardio. The
/// toolbar menu edits, repeats or deletes the workout.
///
/// The view is pushed on a `NavigationStack` by whoever lists workouts (History, the calendar, an
/// exercise's sessions):
///
/// ```swift
/// .navigationDestination(for: HistoryRoute.self) { route in
///     WorkoutDetailView(workoutID: route.workoutID)
/// }
/// ```
///
/// - **Edit** presents `WorkoutRootView(workoutID:)` full screen; a finished workout opens it in edit
///   mode, where every change is saved at once. The detail reads the workout again when it changes.
/// - **Repeat** starts a new open workout from this one (`WorkoutStore.repeatWorkout`) and brings it in
///   front through the `ActiveWorkoutCoordinator`. When a workout is open already, an alert says so and
///   offers to go back to it.
/// - **Delete** removes the workout through the undo service (the shell shows the Undo toast) and pops
///   back to the list.
///
/// Identifiers for UI tests: `screen.workoutDetail` (the list), `workoutDetail.missing`,
/// `workoutDetail.date`, `workoutDetail.time`, the tiles `workoutDetail.duration`, `.sets`, `.volume`,
/// `.records`, one row per exercise `workoutDetail.exercise.<workout exercise UUID>`, one per set
/// `workoutDetail.set.<set UUID>`, `workoutDetail.notes`, one per cardio entry
/// `workoutDetail.cardio.<cardio UUID>`, the menu `workoutDetail.menu` with `workoutDetail.edit`,
/// `workoutDetail.repeat` and `workoutDetail.delete`.
struct WorkoutDetailView: View {
    /// The workout (`WorkoutRecord.id`).
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: Snapshot?
    @State private var failure: (any Error)?
    /// The workout that is being edited in the cover; `nil` while the cover is closed.
    @State private var edited: EditedWorkout?
    /// Whether the alert "a workout is already open" is shown.
    @State private var isOpenWorkoutAlertShown = false
    /// Why Repeat or Delete failed; `nil` when none did. Shown in an alert.
    @State private var actionFailure: String?
    /// `true` from the moment the workout was deleted here: the screen is on its way out and keeps
    /// showing the workout instead of "not found" while it leaves.
    @State private var isLeaving = false

    /// Creates the screen of one workout.
    init(workoutID: UUID) {
        self.workoutID = workoutID
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let snapshot {
                if let workout = snapshot.workout {
                    list(workout, snapshot: snapshot)
                } else {
                    EmptyState(
                        systemImage: "questionmark.circle",
                        title: "Workout not found",
                        message: "It may have been deleted."
                    )
                    .accessibilityIdentifier("workoutDetail.missing")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(Text(verbatim: snapshot?.workout?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let workout = snapshot?.workout, workout.isDone, failure == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    menu
                }
            }
        }
        // Reads when the screen appears and again when a workout or the library changed.
        .task(id: Trigger(
            history: services.changes.history,
            openWorkout: services.changes.openWorkout,
            library: services.changes.exercises
        )) {
            load()
        }
        .fullScreenCover(item: $edited) { workout in
            WorkoutRootView(workoutID: workout.id)
                .undoToastHost()
        }
        .alert(
            Text("A workout is already open", comment: "Title of the alert shown when Repeat is chosen while a workout is open"),
            isPresented: $isOpenWorkoutAlertShown
        ) {
            Button {
                coordinator.restore()
            } label: {
                Text("Go to the open workout", comment: "Button of the alert shown when Repeat is chosen while a workout is open")
            }
            Button(role: .cancel) {} label: {
                Text("Cancel", comment: "Button: close without doing anything")
            }
        } message: {
            Text(
                "Finish or discard it before you repeat this one.",
                comment: "Message of the alert shown when Repeat is chosen while a workout is open"
            )
        }
        .alert(
            Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
            isPresented: Binding(
                get: { actionFailure != nil },
                set: { isShown in
                    if !isShown {
                        actionFailure = nil
                    }
                }
            )
        ) {
            Button(role: .cancel) {} label: {
                Text("OK", comment: "Button: dismiss an alert")
            }
        } message: {
            Text(verbatim: actionFailure ?? "")
        }
    }

    // MARK: Menu

    private var menu: some View {
        Menu {
            Button {
                edited = EditedWorkout(id: workoutID)
            } label: {
                Label {
                    Text("Edit", comment: "Workout detail menu: change the sets of the finished workout")
                } icon: {
                    Image(systemName: "pencil")
                }
            }
            .accessibilityIdentifier("workoutDetail.edit")

            Button {
                repeatWorkout()
            } label: {
                Label {
                    Text("Repeat", comment: "Workout detail menu: start a new workout with the same exercises")
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .accessibilityIdentifier("workoutDetail.repeat")

            Divider()

            Button(role: .destructive) {
                deleteWorkout()
            } label: {
                Label {
                    Text("Delete", comment: "Button: delete the item, with Undo")
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .accessibilityIdentifier("workoutDetail.delete")
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Text("Workout actions", comment: "VoiceOver: the menu of the workout detail (Edit, Repeat, Delete)"))
        .accessibilityIdentifier("workoutDetail.menu")
    }

    // MARK: Content

    private func list(_ workout: WorkoutRecord, snapshot: Snapshot) -> some View {
        let unit = settings.weightUnit
        let recordSets = Set(snapshot.records.map(\.setID))
        return List {
            Section {
                header(workout)
            }

            Section {
                tiles(workout, snapshot: snapshot, unit: unit)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            if !snapshot.records.isEmpty {
                Section {
                    ForEach(Array(snapshot.records.enumerated()), id: \.offset) { _, event in
                        recordRow(event, snapshot: snapshot, unit: unit)
                    }
                } header: {
                    Text("Records", comment: "Caption of the number of personal records set in a workout")
                        .textCase(nil)
                }
            }

            if !workout.notes.isEmpty {
                Section {
                    // Notes are data: shown as typed.
                    Text(verbatim: workout.notes)
                        .accessibilityIdentifier("workoutDetail.notes")
                } header: {
                    Text("Notes", comment: "Header of the notes of a workout or an exercise")
                        .textCase(nil)
                }
            }

            ForEach(workout.orderedExercises) { entry in
                Section {
                    exerciseRow(entry, name: snapshot.exerciseNames[entry.exerciseID])
                    let sets = entry.orderedSets
                    if sets.isEmpty {
                        Text("No sets logged", comment: "Workout detail: an exercise of the workout has no done set")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(sets) { set in
                            setRow(
                                set,
                                number: Self.workingNumber(of: set, in: sets),
                                record: recordSets.contains(set.id),
                                unit: unit
                            )
                        }
                    }
                }
            }

            if !workout.cardio.isEmpty {
                Section {
                    ForEach(workout.cardio) { entry in
                        cardioRow(entry)
                    }
                } header: {
                    Text("Cardio", comment: "Header of the cardio entries of a workout; also what VoiceOver calls a cardio row")
                        .textCase(nil)
                }
            }
        }
        .accessibilityIdentifier("screen.workoutDetail")
    }

    private func header(_ workout: WorkoutRecord) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            PlateBadge(workout.name, colorHex: workout.colorHex, style: .filled)
            Text(verbatim: DateText.fullDay(workout.startedAt))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("workoutDetail.date")
            Text(verbatim: HistoryText.timeRange(from: workout.startedAt, to: workout.endedAt))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("workoutDetail.time")
            if workout.isDeload {
                ReasonLine(.info, text: "Lighter week")
            }
            if workout.notFeelingWell {
                ReasonLine(.info, text: "Not feeling well")
            }
        }
    }

    private func tiles(_ workout: WorkoutRecord, snapshot: Snapshot, unit: WeightUnit) -> some View {
        VStack(spacing: Theme.Spacing.s) {
            AdaptiveStack {
                StatTile(
                    // A clock, as on the finish screen: "52:10", "1:05:30".
                    value: workout.duration.map { Formatting.duration($0) },
                    caption: "Duration",
                    systemImage: "clock"
                )
                .accessibilityIdentifier("workoutDetail.duration")
                StatTile(value: String(workout.doneSetCount), caption: "Sets", systemImage: "checkmark.circle")
                    .accessibilityIdentifier("workoutDetail.sets")
            }
            AdaptiveStack {
                StatTile(
                    value: snapshot.volumeKg.map { HistoryText.volume($0, unit: unit) },
                    caption: "Volume",
                    systemImage: "scalemass"
                )
                .accessibilityIdentifier("workoutDetail.volume")
                StatTile(value: String(snapshot.records.count), caption: "Records", systemImage: "trophy")
                    .accessibilityIdentifier("workoutDetail.records")
            }
            if let heartRate = workout.averageHeartRate, heartRate.isFinite, heartRate > 0 {
                StatTile(
                    value: Formatting.number(heartRate, maxDecimals: 0),
                    caption: "Average heart rate",
                    systemImage: "heart"
                )
            }
        }
    }

    private func recordRow(_ event: PersonalRecordEvent, snapshot: Snapshot, unit: WeightUnit) -> some View {
        let loadType = snapshot.loadTypes[event.exerciseID] ?? .unknownFallback
        let name = snapshot.exerciseNames[event.exerciseID] ?? Formatting.blank
        let kind = event.kind.displayName(loadType: loadType)
        let value = RecordPresenter.valueText(for: event, unit: unit)
        return HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Image(systemName: Theme.Symbol.record)
                .foregroundStyle(.primary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: name)
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: kind + HistoryText.separator + value)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func exerciseRow(_ entry: WorkoutExerciseRecord, name: String?) -> some View {
        let label = VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            // An exercise name is data: shown as typed, in any language.
            Text(verbatim: name ?? Formatting.blank)
                .font(.headline)
            if let machine = entry.machine, !machine.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xxs) {
                    Text("Machine", comment: "Equipment: a weight machine")
                    Text(verbatim: machine)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            if !entry.notes.isEmpty {
                Text(verbatim: entry.notes)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        if name != nil {
            NavigationLink {
                ExerciseDetailView(exerciseID: entry.exerciseID)
            } label: {
                label
            }
            .accessibilityIdentifier("workoutDetail.exercise.\(entry.id.uuidString)")
        } else {
            label
                .accessibilityIdentifier("workoutDetail.exercise.\(entry.id.uuidString)")
        }
    }

    private func setRow(_ set: SetRecord, number: Int?, record: Bool, unit: WeightUnit) -> some View {
        var spoken = SetPresenter.spoken(of: set, number: number, includesDoneState: !set.isDone, unit: unit)
        if record {
            spoken += ", " + String(localized: "New record", comment: "VoiceOver: the set set a personal record")
        }
        return HStack(alignment: .center, spacing: Theme.Spacing.s) {
            SetTypeBadge(type: set.type, number: number)
            AdaptiveStack(spacing: Theme.Spacing.xxs) {
                Text(verbatim: SetPresenter.summary(weightKg: set.weightKg, reps: set.reps, unit: unit))
                    .font(.numberBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // A RIR that was not written down is shown as "–", never as 0.
                Text(verbatim: LTR.isolate("RIR \(RIRText.value(set.rir))"))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                if !set.isDone {
                    Text("not done", comment: "VoiceOver: state of a set that is not marked done")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if record {
                Image(systemName: Theme.Symbol.record)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("workoutDetail.set.\(set.id.uuidString)")
    }

    private func cardioRow(_ entry: CardioRecord) -> some View {
        let details = HistoryText.cardioDetails(entry)
        return HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Image(systemName: HistoryCardioSymbol.name(for: entry))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: HistoryText.cardioName(entry))
                    .font(.headline)
                Text(verbatim: details.isEmpty ? Formatting.blank : details)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !entry.notes.isEmpty {
                    Text(verbatim: entry.notes)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workoutDetail.cardio.\(entry.id.uuidString)")
    }

    // MARK: Actions

    private func repeatWorkout() {
        do {
            let new = try services.workouts.repeatWorkout(
                past: workoutID,
                notFeelingWell: settings.notFeelingWell,
                now: services.now()
            )
            // The shell follows the store as well; opening here does not wait for it.
            coordinator.open(workoutID: new.id)
        } catch StoreError.openWorkoutExists {
            isOpenWorkoutAlertShown = true
        } catch {
            actionFailure = String(describing: error)
        }
    }

    private func deleteWorkout() {
        isLeaving = true
        do {
            try services.workouts.deleteWorkout(workoutID, now: services.now(), undo: services.undo)
            dismiss()
        } catch {
            isLeaving = false
            actionFailure = String(describing: error)
        }
    }

    // MARK: Data

    /// What the screen shows.
    struct Snapshot {
        /// The workout; `nil` when the store does not have it.
        var workout: WorkoutRecord?
        /// The names of its exercises by `ExerciseRecord.id`, archived ones included.
        var exerciseNames: [UUID: String]
        /// The load types of its exercises by `ExerciseRecord.id`, for the names of the records.
        var loadTypes: [UUID: LoadType] = [:]
        /// The personal records the workout set (LiftCore `PersonalRecords.newRecords`), in the order
        /// of its exercises.
        var records: [PersonalRecordEvent] = []
        /// The volume in kg; `nil` when no set of the workout has a volume: shown as "–", never as 0.
        var volumeKg: Double?
    }

    /// Reads the workout, the names of its exercises, its volume and the records it set.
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
            loadTypes: loadTypes,
            records: records,
            volumeKg: HistoryIndex.volume(of: workout, loadTypes: loadTypes)
        )
    }

    /// The number a working set shows in its badge: its position among the working sets, from 1.
    /// `nil` for the other set types.
    static func workingNumber(of set: SetRecord, in sets: [SetRecord]) -> Int? {
        guard set.type == .working else { return nil }
        return sets.filter { $0.type == .working }.firstIndex { $0.id == set.id }.map { $0 + 1 }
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

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var history: Int
        var openWorkout: Int
        var library: Int
    }

    /// The workout the edit cover shows.
    private struct EditedWorkout: Identifiable {
        let id: UUID
    }
}

#Preview("Workout detail") {
    NavigationStack {
        WorkoutDetailView(workoutID: UUID())
    }
    .shellPreviewEnvironment()
}
