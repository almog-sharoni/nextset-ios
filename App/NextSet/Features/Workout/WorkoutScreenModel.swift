import Foundation
import LiftCore
import LiftData
import Observation
import SwiftUI

/// A sheet of the workout screen.
enum WorkoutSheet: Identifiable, Hashable {
    /// The set editor of one set.
    case setEditor(setID: UUID)
    /// The swap list of one exercise entry.
    case swap(entryID: UUID)
    /// The exercise picker: add an exercise that is not in the plan.
    case addExercise
    /// The drag list that reorders the exercises.
    case reorder
    /// The notes of the workout.
    case workoutNotes
    /// The notes of one exercise entry.
    case exerciseNotes(entryID: UUID)
    /// The machine or seat setting of one exercise entry.
    case machine(entryID: UUID)
    /// A cardio entry: `nil` adds a new one.
    case cardio(cardioID: UUID?)
    /// The finish summary.
    case finish

    var id: String {
        switch self {
        case .setEditor(let setID): "setEditor-\(setID.uuidString)"
        case .swap(let entryID): "swap-\(entryID.uuidString)"
        case .addExercise: "addExercise"
        case .reorder: "reorder"
        case .workoutNotes: "workoutNotes"
        case .exerciseNotes(let entryID): "exerciseNotes-\(entryID.uuidString)"
        case .machine(let entryID): "machine-\(entryID.uuidString)"
        case .cardio(let cardioID): "cardio-\(cardioID?.uuidString ?? "new")"
        case .finish: "finish"
        }
    }
}

/// The state of the workout screen and everything it does.
///
/// The model holds the workout as the store returned it last and nothing else about its sets: every
/// action is one call of `WorkoutStore` that saves at once, and the record it returns replaces the one
/// on screen. After a relaunch the screen is rebuilt from the store alone.
///
/// The screen is the same for an open workout (logging: rest timer, minimise, finish) and for a
/// finished one (editing: no timer, **Done** closes). The mode is taken from the workout's status when
/// it is first read and then kept, so finishing does not turn the logging screen into the edit screen
/// under the finish summary.
@MainActor
@Observable
final class WorkoutScreenModel {
    /// What the screen is for.
    enum Mode: Equatable, Sendable {
        /// An open workout is logged.
        case logging
        /// A finished workout is edited (History's Edit).
        case editing
    }

    /// What the screen can show.
    enum Phase: Equatable, Sendable {
        /// Nothing was read yet.
        case loading
        /// The workout is on screen.
        case ready
        /// The store has no such workout (any more).
        case missing
        /// The workout could not be read: ``loadError`` says why.
        case failed
    }

    /// What the finish sheet shows after the workout was finished.
    struct Finished: Equatable, Sendable {
        /// The numbers of the workout, computed right before it was finished.
        var summary: FinishSummary
        /// The workout as it was saved.
        var workout: WorkoutRecord
    }

    /// The workout this screen shows.
    let workoutID: UUID
    /// The services of the app.
    let services: AppServices

    /// The workout as the store returned it last; `nil` before the first read and when it is gone.
    private(set) var workout: WorkoutRecord?
    /// The exercise library by id, for names and load types.
    private(set) var library: [UUID: ExerciseRecord] = [:]
    /// What the screen can show.
    private(set) var phase: Phase = .loading
    /// Why the workout could not be read, while ``phase`` is `.failed`.
    private(set) var loadError: (any Error)?
    /// Logging or editing; `nil` until the workout was read once.
    private(set) var mode: Mode?
    /// The technical text of an action that failed, shown in an alert. Nothing fails silently.
    var actionFailure: String?
    /// The sheet that is open.
    var sheet: WorkoutSheet?
    /// The exercise whose history is pushed onto the screen.
    var historyExerciseID: UUID?
    /// The set that was just marked done without RIR: the quick row above the bottom bar asks for it.
    private(set) var rirPromptSetID: UUID?
    /// Set when this screen finished the workout: the finish sheet shows its success state.
    private(set) var finished: Finished?
    /// `true` after this screen discarded the workout.
    private(set) var wasDiscarded = false
    /// The exercise entry the list should scroll to (one that was just added).
    var scrollTarget: UUID?

    /// The library revision (`StoreChanges.exercises`) the library was read at.
    @ObservationIgnored private var libraryRevision: Int?
    /// The last tap that marked a set done, to tell a double tap from a wish to undo.
    @ObservationIgnored private var lastDoneTap: (setID: UUID, uptime: TimeInterval)?
    /// The completion times of sets un-ticked while a finished workout is edited.
    @ObservationIgnored private var untickedTimes: [UUID: Date] = [:]

    /// A second tap on the done button within this many seconds of the first is ignored: it is the
    /// end of a double tap, not a wish to take the set back.
    static let doubleTapGuard: TimeInterval = 0.7
    /// The clock of the double-tap guard; tests hold it still.
    @ObservationIgnored var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }

    /// Creates the model of one workout. Nothing is read before ``load()``.
    init(workoutID: UUID, services: AppServices) {
        self.workoutID = workoutID
        self.services = services
    }

    // MARK: Reading

    private var store: WorkoutStore { services.workouts }

    /// The unit weights are shown in.
    var unit: WeightUnit { services.settings.weightUnit }

    /// `true` while a finished workout is edited.
    var isEditing: Bool { mode == .editing }

    /// `true` when an open workout that this screen was logging is gone or finished without this
    /// screen having done it (a restore from a backup, a delete elsewhere): the screen has to close.
    var hasEndedElsewhere: Bool {
        guard mode == .logging, finished == nil, !wasDiscarded else { return false }
        return phase == .missing || workout?.isDone == true
    }

    /// Reads the workout, and the library when it changed. Called when the screen appears and whenever
    /// the store reports a change (an undo, a restore, an edit made elsewhere).
    func load() {
        do {
            let revision = services.changes.exercises
            if libraryRevision != revision {
                let exercises = try services.exercises.exercisesByID()
                if library != exercises {
                    library = exercises
                }
                libraryRevision = revision
            }
            guard let loaded = try store.workout(id: workoutID) else {
                // Discarded from this screen: it is closing, and keeps showing what it had until then.
                if wasDiscarded { return }
                workout = nil
                phase = .missing
                rirPromptSetID = nil
                return
            }
            show(loaded)
            if mode == nil {
                mode = loaded.isOpen ? .logging : .editing
            }
            phase = .ready
        } catch {
            if workout == nil {
                loadError = error
                phase = .failed
            } else {
                actionFailure = String(describing: error)
            }
        }
    }

    /// Puts a record the store returned on screen. An equal record changes nothing, so no view updates.
    private func show(_ record: WorkoutRecord) {
        if workout != record {
            workout = record
        }
        if let setID = rirPromptSetID {
            let set = WorkoutLogic.location(ofSet: setID, in: record)?.set
            if set == nil || set?.isDone == false || set?.rir != nil {
                rirPromptSetID = nil
            }
        }
    }

    /// Runs one store call that returns the changed workout and shows the result or the error.
    private func apply(_ work: () throws -> WorkoutRecord) {
        do {
            show(try work())
        } catch {
            actionFailure = String(describing: error)
        }
    }

    /// The exercise of an entry, when the library still has it.
    func exercise(of entry: WorkoutExerciseRecord) -> ExerciseRecord? {
        library[entry.exerciseID]
    }

    /// The name of an entry's exercise. An exercise that is no longer in the library has no name to show.
    func name(of entry: WorkoutExerciseRecord) -> String {
        library[entry.exerciseID]?.name
            ?? String(localized: "Exercise not found", comment: "Shown instead of the name of an exercise that is not in the library")
    }

    /// The set and its place in the workout on screen.
    func location(ofSet setID: UUID) -> WorkoutLogic.SetLocation? {
        workout.flatMap { WorkoutLogic.location(ofSet: setID, in: $0) }
    }

    /// The exercise entry with this id.
    func entry(_ entryID: UUID) -> WorkoutExerciseRecord? {
        workout?.exercises.first { $0.id == entryID }
    }

    /// The set the bottom bar offers next.
    var nextSet: WorkoutLogic.SetLocation? {
        workout.flatMap { WorkoutLogic.nextUndoneSet(in: $0) }
    }

    /// The set the quick RIR row asks about.
    var rirPrompt: WorkoutLogic.SetLocation? {
        rirPromptSetID.flatMap { location(ofSet: $0) }
    }

    // MARK: Sets

    /// The tap on the done button of the bottom bar. The bar shows the next set in the same place,
    /// so the second half of a double tap must not log that one too, whichever set it is.
    func toggleDoneFromBar(setID: UUID) {
        if let tap = lastDoneTap, uptime() - tap.uptime < Self.doubleTapGuard {
            return
        }
        toggleDone(setID: setID)
    }

    /// The tap on the done button of a set row.
    ///
    /// - A set that is not done and has weight and reps is logged at once.
    /// - A set with a blank weight or blank reps opens the set editor instead.
    /// - A done set is taken back (its values stay), unless the tap is the second half of a double tap.
    func toggleDone(setID: UUID) {
        guard let location = location(ofSet: setID) else { return }
        if location.set.isDone {
            markUndone(setID: setID)
        } else if WorkoutLogic.canLogWithOneTap(location.set) {
            markDone(setID: setID)
        } else {
            sheet = .setEditor(setID: setID)
        }
    }

    /// Marks a set done, whatever it holds, and starts the rest the store decided on.
    /// - Returns: `false` when it could not be saved: ``actionFailure`` says why.
    @discardableResult
    func markDone(setID: UUID) -> Bool {
        guard let location = location(ofSet: setID), !location.set.isDone else { return true }
        do {
            let completion = try store.markSetDone(
                setID, in: workoutID, now: services.now(), previousCompletion: untickedTimes[setID]
            )
            lastDoneTap = (setID, uptime())
            let asksForRIR = location.set.rir == nil && location.set.type != .warmup
            rirPromptSetID = asksForRIR ? setID : nil
            show(completion.workout)
            var restSeconds: Int?
            if mode == .logging {
                // Supersets are LiftCore's business: the decision says whether a rest starts now.
                let started = services.restTimer.start(
                    completion.restDecision,
                    exerciseName: name(of: location.entry),
                    exerciseID: location.entry.exerciseID,
                    workoutID: workoutID,
                    workoutExerciseID: location.entry.id,
                    setID: setID
                )
                restSeconds = started ? completion.restDecision.seconds : nil
            }
            Haptics.play(.setDone, settings: services.settings)
            announce(location, isDone: true, restSeconds: restSeconds)
            return true
        } catch {
            actionFailure = String(describing: error)
            return false
        }
    }

    /// Takes a done set back. Its weight, reps and RIR stay; a rest that this set started ends.
    func markUndone(setID: UUID) {
        guard let location = location(ofSet: setID), location.set.isDone else { return }
        if let tap = lastDoneTap, tap.setID == setID,
           uptime() - tap.uptime < Self.doubleTapGuard {
            return
        }
        untickedTimes[setID] = location.set.completedAt
        apply { try store.markSetUndone(setID, in: workoutID, now: services.now()) }
        if services.restTimer.state?.setID == setID {
            services.restTimer.clear()
        }
        if rirPromptSetID == setID {
            rirPromptSetID = nil
        }
        Haptics.play(.selection, settings: services.settings)
        announce(location, isDone: false, restSeconds: nil)
    }

    /// Tells VoiceOver what the tap did: "Set 2, done, Rest 2 minutes".
    private func announce(_ location: WorkoutLogic.SetLocation, isDone: Bool, restSeconds: Int?) {
        var parts = [
            location.set.type.spokenName(number: location.number),
            isDone
                ? String(localized: "done", comment: "VoiceOver: state of a set that is marked done")
                : String(localized: "not done", comment: "VoiceOver: state of a set that is not marked done"),
        ]
        if let restSeconds {
            let rest = String(localized: "Rest", comment: "VoiceOver label of the time left on the rest timer")
            parts.append("\(rest) \(DurationText.spokenCountdown(TimeInterval(restSeconds)))")
        }
        AccessibilityNotification.Announcement(parts.joined(separator: ", ")).post()
    }

    /// Stores a weight in kg; `nil` for "not recorded".
    func setWeight(_ weightKg: Double?, forSet setID: UUID) {
        apply { try store.setWeight(weightKg, forSet: setID, in: workoutID, now: services.now()) }
    }

    /// Stores the reps; `nil` for "not recorded".
    func setReps(_ reps: Int?, forSet setID: UUID) {
        apply { try store.setReps(reps, forSet: setID, in: workoutID, now: services.now()) }
    }

    /// Stores the RIR; `nil` for "not recorded".
    func setRIR(_ rir: Double?, forSet setID: UUID) {
        apply { try store.setRIR(rir, forSet: setID, in: workoutID, now: services.now()) }
        if rirPromptSetID == setID {
            rirPromptSetID = nil
        }
    }

    /// Stores the type of a set.
    func setType(_ type: SetType, forSet setID: UUID) {
        apply { try store.setType(type, forSet: setID, in: workoutID, now: services.now()) }
    }

    /// One tap on − or + of the weight in the set editor.
    func stepWeight(up: Bool, forSet setID: UUID) {
        guard let location = location(ofSet: setID) else { return }
        let next = WorkoutLogic.steppedWeight(
            location.set.weightKg,
            up: up,
            stepKg: location.entry.stepKg,
            unit: unit
        )
        setWeight(next, forSet: setID)
        Haptics.play(.selection, settings: services.settings)
    }

    /// One tap on − or + of the reps in the set editor.
    func stepReps(up: Bool, forSet setID: UUID) {
        guard let location = location(ofSet: setID) else { return }
        setReps(WorkoutLogic.steppedReps(location.set.reps, up: up, repMin: location.entry.repMin), forSet: setID)
        Haptics.play(.selection, settings: services.settings)
    }

    /// The answer to the quick "Reps in reserve?" row.
    func answerRIRPrompt(_ rir: Double) {
        guard let setID = rirPromptSetID else { return }
        setRIR(rir, forSet: setID)
        rirPromptSetID = nil
        Haptics.play(.selection, settings: services.settings)
    }

    /// Closes the quick RIR row without an answer.
    func dismissRIRPrompt() {
        rirPromptSetID = nil
    }

    /// Adds a set that copies the last one of the exercise.
    func addSet(toEntry entryID: UUID) {
        apply { try store.addSet(toExercise: entryID, in: workoutID, now: services.now()) }
    }

    /// Deletes a set. The undo service offers to bring it back.
    func removeSet(_ setID: UUID) {
        apply { try store.removeSet(setID, in: workoutID, now: services.now(), undo: services.undo) }
    }

    // MARK: Exercises

    /// Adds an exercise that is not in the plan to the end of the workout. The plan is not changed.
    func addExercise(_ exerciseID: UUID) {
        do {
            let addition = try store.addExercise(exerciseID, to: workoutID, now: services.now())
            show(addition.workout)
            scrollTarget = addition.workoutExerciseID
        } catch {
            actionFailure = String(describing: error)
        }
    }

    /// Replaces the exercise of an entry. An entry with done sets stays, and the new one follows it.
    /// - Returns: `false` when it could not be saved: ``actionFailure`` says why.
    @discardableResult
    func swap(entryID: UUID, with exerciseID: UUID) -> Bool {
        do {
            guard let swap = try store.swapExercise(entryID, with: exerciseID, in: workoutID, now: services.now()) else {
                return true
            }
            show(swap.workout)
            scrollTarget = swap.newWorkoutExerciseID
            return true
        } catch {
            actionFailure = String(describing: error)
            return false
        }
    }

    /// Moves an exercise one place up or down.
    func move(entryID: UUID, up: Bool) {
        guard let workout, let index = workout.orderedExercises.firstIndex(where: { $0.id == entryID }) else { return }
        let target = index + (up ? -1 : 1)
        guard workout.orderedExercises.indices.contains(target) else { return }
        apply { try store.moveExercise(entryID, toIndex: target, in: workoutID, now: services.now()) }
    }

    /// Moves exercises the way the drag list reports it.
    func moveExercises(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        apply { try store.moveExercises(fromOffsets: offsets, toOffset: destination, in: workoutID, now: services.now()) }
    }

    /// Removes an exercise with its sets. The undo service offers to bring it back.
    func removeExercise(_ entryID: UUID) {
        apply { try store.removeExercise(entryID, from: workoutID, now: services.now(), undo: services.undo) }
        if services.restTimer.state?.workoutExerciseID == entryID {
            services.restTimer.clear()
        }
    }

    /// Stores the notes of an exercise entry.
    func setNotes(_ notes: String, forEntry entryID: UUID) {
        apply { try store.setNotes(notes, forExercise: entryID, in: workoutID, now: services.now()) }
    }

    /// Stores the machine or seat setting of an exercise entry; the store remembers it on the exercise
    /// when the workout is finished.
    func setMachine(_ machine: String, forEntry entryID: UUID) {
        let trimmed = machine.trimmingCharacters(in: .whitespacesAndNewlines)
        apply {
            try store.setMachine(trimmed.isEmpty ? nil : machine, forExercise: entryID, in: workoutID, now: services.now())
        }
    }

    /// Writes the suggested weight into the open working sets and records that it was accepted.
    func applySuggestion(toEntry entryID: UUID) {
        apply { try store.applySuggestion(toExercise: entryID, in: workoutID, now: services.now()) }
        Haptics.play(.selection, settings: services.settings)
    }

    /// Goes back to the previous weight (rule 6) and records that the suggestion was not accepted.
    func acceptAlternative(forEntry entryID: UUID) {
        apply { try store.acceptAlternative(forExercise: entryID, in: workoutID, now: services.now()) }
        Haptics.play(.selection, settings: services.settings)
    }

    // MARK: Workout

    /// Stores the notes of the workout.
    func setWorkoutNotes(_ notes: String) {
        apply { try store.setNotes(notes, in: workoutID, now: services.now()) }
    }

    /// Switches "not feeling well"; the store recomputes the suggestions.
    func setNotFeelingWell(_ isOn: Bool) {
        apply { try store.setNotFeelingWell(isOn, in: workoutID, now: services.now()) }
    }

    // MARK: Cardio

    /// The values of the cardio sheet.
    struct CardioValues: Equatable, Sendable {
        /// A `CardioType` raw value or a custom name.
        var type: String = CardioType.treadmill.rawValue
        /// Minutes; `nil` when not recorded.
        var minutes: Double?
        /// Speed in km/h; `nil` when not recorded.
        var speedKmh: Double?
        /// Incline in percent; `nil` when not recorded.
        var inclinePercent: Double?
    }

    /// The cardio entry of the workout with this id.
    func cardio(_ cardioID: UUID) -> CardioRecord? {
        workout?.cardio.first { $0.id == cardioID }
    }

    /// Adds a cardio entry to the workout, or changes one.
    /// - Returns: `true` when it was saved.
    @discardableResult
    func saveCardio(_ values: CardioValues, cardioID: UUID?) -> Bool {
        do {
            if let cardioID {
                try store.updateCardio(cardioID, now: services.now()) { entry in
                    entry.type = values.type
                    entry.minutes = values.minutes
                    entry.speedKmh = values.speedKmh
                    entry.inclinePercent = values.inclinePercent
                }
            } else {
                try store.addCardio(
                    toWorkout: workoutID,
                    type: values.type,
                    date: services.now(),
                    minutes: values.minutes,
                    speedKmh: values.speedKmh,
                    inclinePercent: values.inclinePercent,
                    now: services.now()
                )
            }
            load()
            return true
        } catch {
            actionFailure = String(describing: error)
            return false
        }
    }

    /// Deletes a cardio entry. The undo service offers to bring it back.
    func removeCardio(_ cardioID: UUID) {
        do {
            try store.removeCardio(cardioID, now: services.now(), undo: services.undo)
            load()
        } catch {
            actionFailure = String(describing: error)
        }
    }

    // MARK: Finishing

    /// The numbers the finish sheet shows before the workout is finished.
    func finishSummary() throws -> FinishSummary {
        try store.finishSummary(of: workoutID, now: services.now())
    }

    /// Finishes the open workout: sets that are not marked done are dropped, machine settings are
    /// remembered, the rest timer ends. The finish sheet then shows its success state.
    func finish() {
        do {
            let now = services.now()
            let summary = try store.finishSummary(of: workoutID, now: now)
            let result = try store.finish(workoutID, now: now)
            finished = Finished(summary: summary, workout: result.workout)
            show(result.workout)
            rirPromptSetID = nil
            services.restTimer.clear()
            Haptics.play(.workoutFinished, settings: services.settings)
        } catch {
            actionFailure = String(describing: error)
        }
    }

    /// Closes the edit of a finished workout: sets that are not marked done are dropped and machine
    /// settings are remembered, as at the first finish. The end time of the workout stays.
    /// - Returns: `true` when the screen can close; `false` also when nothing would be left
    ///   (``wouldSaveEmptyWorkout``): nothing is changed then.
    func finishEditing() -> Bool {
        guard !wouldSaveEmptyWorkout else { return false }
        do {
            let result = try store.finish(workoutID, now: services.now())
            show(result.workout)
            return true
        } catch {
            actionFailure = String(describing: error)
            return false
        }
    }

    /// `true` when closing the edit now would save a workout with nothing in it: no set marked done
    /// and no cardio. The screen then offers to delete the workout or to keep editing.
    var wouldSaveEmptyWorkout: Bool {
        guard let workout else { return false }
        return workout.doneSetCount == 0 && workout.cardio.isEmpty
    }

    /// Deletes the finished workout that is being edited. The undo service offers to bring it back.
    /// - Returns: `true` when it is gone and the screen has to close.
    func deleteEditedWorkout() -> Bool {
        do {
            try store.deleteWorkout(workoutID, now: services.now(), undo: services.undo)
            wasDiscarded = true
            rirPromptSetID = nil
            return true
        } catch {
            actionFailure = String(describing: error)
            return false
        }
    }

    /// Discards the open workout. The undo service offers to bring it back.
    /// - Returns: `true` when the workout is gone and the screen has to close.
    func discard() -> Bool {
        do {
            try store.discard(workoutID, now: services.now(), undo: services.undo)
            wasDiscarded = true
            rirPromptSetID = nil
            services.restTimer.clear(ifWorkout: workoutID)
            Haptics.play(.destructiveConfirm, settings: services.settings)
            return true
        } catch {
            actionFailure = String(describing: error)
            return false
        }
    }
}
