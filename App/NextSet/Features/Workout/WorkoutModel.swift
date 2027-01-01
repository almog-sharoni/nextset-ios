import Foundation
import LiftCore
import LiftData
import Observation
import SwiftUI
import UIKit

/// The sheets of the workout screen. Goes with the old screen: the new one has one sheet with pages (``WorkoutPage``).
enum WorkoutSheet: Identifiable, Hashable {
    case exercises
    case addExercise
    case swap(entryID: UUID)
    case notes(entryID: UUID?)
    case cardio(cardioID: UUID?)
    case end

    var id: Self { self }
}

/// The open workout: one exercise at a time, one tap per set (docs/DESIGN.md 5).
///
/// Every change is written by the store before it is shown. The model itself keeps only where the user is: the exercise,
/// the chosen set, what is being typed, and the lock after a logged set.
@MainActor
@Observable
final class WorkoutModel {
    enum Phase: Equatable, Sendable {
        case loading
        case ready
        /// The workout is gone: discarded, or never there.
        case gone
        case failed
    }

    /// What the round button does now.
    enum MainAction: Equatable, Sendable {
        case log(number: Int?)
        case typeWeight
        case typeReps
        case next
        case finish
    }

    /// Something was not saved. The alert offers to try again.
    struct Failure: Identifiable {
        let id = UUID()
        let title: String
        let retry: @MainActor () -> Void
    }

    /// The line above the sets.
    enum Line: Equatable, Sendable {
        /// "Set 1 of 3" and the same set last time.
        case position(number: Int?, count: Int, last: String?)
        case question(name: String?)
        /// What was logged or changed last; the tick is left out for a set that was deleted or opened again.
        case result(String, isDone: Bool)
    }

    enum Offer: Equatable, Sendable {
        case goUp(Double)
        case tooHeavy(Double)
        case back(weightKg: Double?, reps: Int?)
        case offTheFloor
    }

    enum Rest: Equatable, Sendable {
        /// Nothing runs. The seconds are the rest that a logged set starts; `nil`: none.
        case waiting(seconds: Int?)
        case running(RestTimerState)
        case over
    }

    let workoutID: UUID
    let services: AppServices

    private(set) var phase: Phase = .loading
    private(set) var workout: WorkoutRecord?
    private(set) var log = WorkoutLog()
    private(set) var library: [UUID: ExerciseRecord] = [:]
    private(set) var loadError: (any Error)?

    /// The exercise on screen.
    private(set) var entryID: UUID?
    private(set) var chosenSetID: UUID?
    /// 1: the next exercise comes in from the trailing side; -1: from the leading side.
    private(set) var direction = 1
    /// The exercise that was left by logging its last set: its result stays readable on the next one.
    private(set) var cameFrom: UUID?
    /// The set that was logged just now moved its exercise ahead of skipped ones. `nil` after the next set, after Undo and
    /// after a restart.
    private(set) var lastMove: ExerciseMove?
    /// The set that was logged just now made two exercises take turns: "Taking turns with …", said once. `nil` after the next
    /// set, after Undo and after a restart; ``turns`` stays.
    private(set) var newTurns: TurnTaking?

    var sheet: WorkoutSheet?
    /// Asked for while the sheet before was still closing.
    private var nextSheet: WorkoutSheet?
    /// From the moment a sheet appears until it has closed completely.
    private var isSheetUp = false
    /// The list of exercises is open: the only sheet of the new screen. Its pages lie in it, so no sheet has to wait for
    /// another one. Open it at a page with ``openPage(_:)``.
    var isListOpen = false {
        didSet {
            guard isListOpen != oldValue else { return }
            restEndedBehind()
            if isListOpen { WorkoutHints.note(.listOpened, for: self) } else { listPath = [] }
        }
    }
    /// The pages on top of the list, the front one last.
    var listPath: [WorkoutPage] = []
    /// A finger is on the screen: a rest that ends meanwhile waits for it before the next set comes (contract 4.8). Set it to
    /// `false` only when what the finger did is stored.
    var isTouched = false {
        didSet {
            guard isTouched != oldValue else { return }
            if isTouched { noteRest() } else { isHeld = false }
        }
    }
    private(set) var typing: Typing? {
        didSet { if (typing == nil) != (oldValue == nil) { restEndedBehind() } }
    }
    private(set) var changing: Changing? {
        didSet { if (changing == nil) != (oldValue == nil) { restEndedBehind() } }
    }
    var asksToDiscard = false
    var showsReason = false
    /// The exercise whose "how to do it" screen is pushed.
    var howTo: UUID?
    var failure: Failure?
    private(set) var finished: FinishedWorkout?

    @ObservationIgnored private var history: (revision: Int, workouts: [WorkoutRecord])?
    @ObservationIgnored private var libraryRevision: Int?
    @ObservationIgnored private var floorEntries: Set<UUID> = []
    @ObservationIgnored private var lockedUntil: TimeInterval = 0
    @ObservationIgnored private var answersLockedUntil: TimeInterval = 0
    @ObservationIgnored private var slide: Task<Void, Never>?
    @ObservationIgnored private var slideTarget: UUID?
    /// Where the dial stands, by ``SetRecord/id``, for the sets whose number was moved or saved. Forgotten when the app ends.
    private var dialNumbers: [UUID: Int] = [:]
    /// How the set that is open now came: after "Start now" or after Undo.
    private var arrival = PrintPhase.Arrival.nothing
    /// The set that was saved here just now: its number is printed. An older rest that comes back prints nothing.
    private var printedNow: UUID?
    /// The set that was saved last, as long as the exercise on screen follows from it: its number stands on the page, also when
    /// the rest that runs is the one of the exercise it takes turns with.
    private var savedSetID: UUID?
    /// The motion of the print lasts until then, whatever the rest does.
    private var printEnds: Date?
    /// The exercise on screen was opened by hand, so what stands there is its own.
    private var isOpenedByHand = false
    /// The rest that runs on this screen, or ran here last and was not followed by anything yet.
    private var shownRest: RestTimerState?
    /// A finger came down while ``shownRest`` was running, and is still there.
    private var isHeld = false
    /// Counts the rests and prints that ended while the screen was looked at: nothing else changes in that moment.
    private var endedRests = 0
    @ObservationIgnored private var restEnd: Task<Void, Never>?
    @ObservationIgnored private var bestsCache: (workout: WorkoutRecord, sets: Set<UUID>)?

    // MARK: Times (5.2)

    /// No second tap within this time after a logged set.
    static let lockTime: TimeInterval = 0.8
    static let answerLockTime: TimeInterval = 0.25
    static let slideDelay: TimeInterval = 0.4
    static let slideTime: TimeInterval = 0.38
    /// A set without a rest stands printed this long.
    static let printTime: TimeInterval = 0.9

    @ObservationIgnored var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored var isVoiceOverOn: () -> Bool = { UIAccessibility.isVoiceOverRunning }

    init(workoutID: UUID, services: AppServices) {
        self.workoutID = workoutID
        self.services = services
    }

    private var store: WorkoutStore { services.workouts }
    var unit: WeightUnit { services.settings.weightUnit }

    // MARK: Reading

    /// Reads the workout: when the screen opens, and again whenever the store changed.
    func load() {
        do {
            if libraryRevision != services.changes.exercises {
                library = try services.exercises.exercisesByID()
                libraryRevision = services.changes.exercises
            }
            guard let loaded = try store.workout(id: workoutID) else {
                phase = .gone
                return
            }
            if history?.revision != services.changes.history {
                history = (services.changes.history, try store.history())
            }
            if loaded.isDone {
                if finished?.workout != loaded {
                    finished = FinishedWorkout.make(loaded, services: services, library: library, history: history?.workouts ?? [])
                }
                workout = loaded
            } else {
                finished = nil
                show(loaded, log: try store.log(of: workoutID))
                floorEntries = loaded.notFeelingWell
                    ? Set(try store.floorExercises(in: workoutID).filter { !$0.hasDoneSets }.map(\.workoutExerciseID)) : []
                // After a restart, after a button of the Lock Screen and after Undo of a rest time.
                syncRest()
            }
            phase = .ready
        } catch {
            if workout == nil {
                loadError = error
                phase = .failed
            }
        }
    }

    private func show(_ record: WorkoutRecord, log newLog: WorkoutLog? = nil) {
        if workout != record { workout = record }
        if let newLog, log != newLog { log = newLog }
        let isFirst = entryID == nil
        if entryID == nil {
            entryID = WorkoutPlace.entry(of: workoutID, in: services.settings.defaults)
        }
        if entryID.flatMap({ id in record.exercises.first { $0.id == id } }) == nil {
            entryID = WorkoutLogic.firstOpenEntry(in: record)?.id
        }
        if isFirst {
            // After a restart the result of the set before stays readable, also when it belongs to the exercise before.
            cameFrom = log.lastStep(in: record)?.entry.id
        }
        if let chosenSetID, currentEntry?.sets.contains(where: { $0.id == chosenSetID && !$0.isDone }) != true {
            self.chosenSetID = nil
        }
        rememberPlace()
    }

    private func show(_ logged: LoggedWorkout) { show(logged.workout, log: logged.log) }

    private func rememberPlace() {
        guard let entryID else { return }
        WorkoutPlace.save(entryID, of: workoutID, in: services.settings.defaults)
    }

    // MARK: What is on screen

    var entries: [WorkoutExerciseRecord] { workout?.orderedExercises ?? [] }

    var currentEntry: WorkoutExerciseRecord? { workout?.exercises.first { $0.id == entryID } }

    var currentIndex: Int { entries.firstIndex { $0.id == entryID } ?? 0 }

    var currentExercise: ExerciseRecord? { currentEntry.flatMap(exercise) }

    func exercise(_ entry: WorkoutExerciseRecord) -> ExerciseRecord? { library[entry.exerciseID] }

    /// The set that the round button logs; `nil` when every set of the exercise is done.
    var currentSet: SetRecord? {
        guard let entry = currentEntry else { return nil }
        if let chosenSetID, let set = entry.sets.first(where: { $0.id == chosenSetID && !$0.isDone }) { return set }
        return entry.orderedSets.first { !$0.isDone }
    }

    /// The set whose numbers are shown: the current one, else the last one of the exercise.
    var shownSet: SetRecord? { currentSet ?? currentEntry?.orderedSets.last }

    var isAllDone: Bool { workout?.isAllDone ?? false }

    /// The exercise that comes after this one, for "Next"; `nil`: every other exercise is done.
    var nextEntry: WorkoutExerciseRecord? {
        guard let workout, let entryID else { return nil }
        return WorkoutLogic.nextOpenEntry(after: entryID, in: workout, turns: turns)
    }

    func isBodyweight(_ exercise: ExerciseRecord?) -> Bool { exercise?.equipment == .bodyweight }

    var mainAction: MainAction {
        if isAllDone { return .finish }
        guard let entry = currentEntry, let set = currentSet else { return .next }
        if set.weightKg == nil, !isBodyweight(currentExercise) { return .typeWeight }
        if set.reps == nil { return .typeReps }
        return .log(number: entry.number(ofSet: set.id))
    }

    var question: WorkoutLogic.SetLocation? {
        guard let workout, let set = log.question(in: workout) else { return nil }
        return WorkoutLogic.location(ofSet: set.id, in: workout)
    }

    /// The newest step that Undo takes back.
    var lastStep: WorkoutUndoStep? { workout.flatMap { log.lastStep(in: $0, now: services.now()) } }

    var line: Line {
        guard let workout, let entry = currentEntry else { return .position(number: nil, count: 0, last: nil) }
        if let question {
            return .question(name: question.entry.id == entry.id ? nil : exercise(question.entry)?.name)
        }
        if let step = lastStep, showsResult(of: step) {
            let isElsewhere = step.entry.id != entry.id
            switch step.kind {
            case .deleted:
                let sets = workout.exercises.first { $0.id == step.entry.id }?.countedSets ?? []
                let number = sets.count { $0.order < step.set.order } + 1
                return .result(WorkoutWords.deleted(number: step.set.type == .warmup ? nil : number), isDone: false)
            case .reopened:
                return .result(WorkoutWords.reopened(number: workout.exercises.first { $0.id == step.entry.id }?.number(ofSet: step.setID)), isDone: false)
            case .logged, .answered, .skipped, .changed, .restEnded, .timed:
                if let location = WorkoutLogic.location(ofSet: step.setID, in: workout) {
                    return .result(
                        WorkoutWords.setLine(location, exercise: exercise(location.entry), showsName: isElsewhere, unit: unit),
                        isDone: location.set.isDone
                    )
                }
            }
        }
        let number = shownSet.flatMap { entry.number(ofSet: $0.id) }
        return .position(number: number, count: entry.countedSets.count, last: number.flatMap { lastTime(of: entry, number: $0) })
    }

    /// Whether Undo stands in the line above the sets.
    var canUndo: Bool {
        guard let step = lastStep else { return false }
        return question != nil || showsResult(of: step)
    }

    private func showsResult(of step: WorkoutUndoStep) -> Bool {
        step.entry.id == entryID || step.entry.id == cameFrom
    }

    /// "Undo the answer", "Undo set 1".
    var spokenUndo: String {
        guard let step = lastStep, let workout else { return String(localized: "Undo", bundle: .appLanguage, comment: "Button: take the last step back") }
        switch step.kind {
        case .answered, .skipped:
            return String(localized: "Undo the answer", bundle: .appLanguage, comment: "VoiceOver: takes back the answer to the question after a set")
        case .logged:
            guard let number = WorkoutLogic.location(ofSet: step.setID, in: workout)?.number else {
                return String(localized: "Undo the warm-up", bundle: .appLanguage, comment: "VoiceOver: a warm-up is open again")
            }
            return String(localized: "Undo set \(number)", bundle: .appLanguage, comment: "VoiceOver: the set is open again")
        case .restEnded:
            return WorkoutText.spokenBackToRest()
        case .changed, .reopened, .deleted, .timed:
            return String(localized: "Undo the change", bundle: .appLanguage, comment: "VoiceOver: takes back a change of a set")
        }
    }

    /// The same set of the last time, as text; `nil` when the exercise was never done.
    private func lastTime(of entry: WorkoutExerciseRecord, number: Int) -> String? {
        guard let result = lastResult(of: entry), !result.sets.isEmpty else { return nil }
        let set = result.sets[min(number, result.sets.count) - 1]
        guard set.weightKg != nil || set.reps != nil else { return nil }
        return WorkoutWords.result(
            weightKg: set.weightKg, reps: set.reps, isBodyweight: isBodyweight(exercise(entry)),
            isHelp: exercise(entry)?.loadType == .assistance, unit: unit
        )
    }

    private func lastResult(of entry: WorkoutExerciseRecord) -> LastResult? {
        guard let workout, let history else { return nil }
        return History.lastResult(
            of: entry.exerciseID, planDayID: workout.planDayID, loadType: exercise(entry)?.loadType ?? .total,
            in: history.workouts, before: workout.startedAt, includeDeloads: false
        )
    }

    // MARK: Why this weight, and offers

    var reason: String? {
        guard let entry = currentEntry else { return nil }
        return WorkoutWords.reason(entry, exercise: currentExercise, otherWorkout: otherWorkout(of: entry))
    }

    /// The name of the workout the numbers come from, when it is not the same workout of the plan.
    private func otherWorkout(of entry: WorkoutExerciseRecord) -> String? {
        guard let suggestion = entry.suggestion, !suggestion.comparedSameDay, let source = suggestion.basedOnWorkoutID,
              let other = history?.workouts.first(where: { $0.id == source }), other.name != workout?.name
        else { return nil }
        return other.name
    }

    /// Follows what the open sets hold (`holdsIncrease`), not only what was suggested when the workout began.
    var offer: Offer? {
        guard let workout, let entry = currentEntry, entry.doneSets.isEmpty else { return nil }
        if floorEntries.contains(entry.id) { return .offTheFloor }
        guard let suggestion = entry.suggestion, !workout.notFeelingWell else { return nil }
        if entry.suggestionAccepted != nil {
            let before = WorkoutEditor.withdrawOffer(
                forExercise: entry.id, in: workout, history: history?.workouts ?? [], startOrder: log.startOrder, now: services.now()
            )
            let old = before.exercises.first { $0.id == entry.id }?.workingSets.first, set = entry.workingSets.first
            // Not when the lifter went back by hand.
            if old?.weightKg != set?.weightKg || (old?.weightKg == nil && old?.reps != set?.reps) {
                return .back(weightKg: old?.weightKg, reps: old?.reps)
            }
        }
        if let weight = suggestion.weightKg, !entry.holdsIncrease(loadType: exercise(entry)?.loadType ?? .total) { return .goUp(weight) }
        if case .increaseTooHard = suggestion.reason, let weight = suggestion.alternativeWeightKg { return .tooHeavy(weight) }
        return nil
    }

    func take(_ offer: Offer) {
        guard let entryID else { return }
        let now = services.now()
        switch offer {
        case .goUp: change { try self.store.applySuggestion(toExercise: entryID, in: self.workoutID, now: now) }
        case .tooHeavy: change { try self.store.acceptAlternative(forExercise: entryID, in: self.workoutID, now: now) }
        case .back: change { try self.store.withdrawOffer(forExercise: entryID, in: self.workoutID, now: now) }
        case .offTheFloor: openSheet(.swap(entryID: entryID))
        }
        Haptics.play(.selection, settings: services.settings)
    }

    // MARK: Rest

    // Every exercise has its own rest (LiftCore, WorkoutRests.swift). `services.restTimer` holds the one that is shown and
    // sounds; `syncRest` keeps it at the rest of the exercise on screen, or at the last one that is waited for.

    /// The rest of the exercise on screen. The rest after the last set of an exercise goes on over the next one; that of an
    /// exercise that is not finished is seen there only.
    var rest: Rest {
        let now = services.now()
        if let entryID, let own = rest(of: entryID), !own.wasSkipped, own.isRunning(at: now) { return .running(own) }
        guard let state = services.restTimer.state, !state.wasSkipped, state.workoutID == nil || state.workoutID == workoutID,
              isRestShown(state)
        else {
            // After the last set there is nothing to rest for.
            guard !isAllDone else { return .waiting(seconds: nil) }
            guard let set = currentSet else {
                let seconds = currentEntry?.restSeconds ?? 0
                return .waiting(seconds: seconds > 0 ? seconds : nil)
            }
            // `nil` also in the middle of a round of a superset.
            let length = logged?.restLength(afterSet: set.id)
            return .waiting(seconds: length.map { Int($0.rounded()) })
        }
        return state.isFinished(at: now) ? .over : .running(state)
    }

    /// The rest of any exercise: running, over or ended by hand; `nil` when none was started.
    func rest(of entryID: UUID) -> RestTimerState? {
        guard !isAllDone, let own = logged?.rest(of: entryID, now: services.now(), name: exerciseName) else { return nil }
        // What a button did counts at once.
        if let shown = services.restTimer.state, shown.setID == own.setID { return shown }
        return own
    }

    /// Whether the rest that sounds is shown on this exercise too: its own, that of its superset or its partner, or the one
    /// after the last set of a finished exercise.
    private func isRestShown(_ state: RestTimerState) -> Bool {
        guard let entryID, let workout, let entry = workout.exercises.first(where: { $0.id == state.workoutExerciseID }) else { return true }
        return entry.id == entryID || !entry.hasOpenSets || turns?.partner(of: entryID) == entry.id
            || RestTimerRules.supersetMembers(of: entryID, in: workout).contains { $0.id == entry.id }
    }

    private var logged: LoggedWorkout? { workout.map { LoggedWorkout(workout: $0, log: log) } }

    private func exerciseName(_ entry: WorkoutExerciseRecord) -> String { exercise(entry)?.name ?? "" }

    /// Brings the rest that is shown and sounds in line with the workout.
    /// - Parameters:
    ///   - target: The exercise that is next; `nil`: the one on screen, or the one that is about to come.
    ///   - loggedSetID: The set that was logged just now.
    ///   - before: The rest that was shown before the step that was taken back.
    ///   - endsMessage: "Rest over" goes too when nothing runs.
    private func syncRest(
        on target: UUID? = nil, afterLogging loggedSetID: UUID? = nil, instead before: RestTimerState? = nil, endsMessage: Bool = false
    ) {
        guard let logged, !logged.workout.isDone, let entryID = target ?? slideTarget ?? entryID else { return }
        let timer = services.restTimer, now = services.now()
        let next = logged.restToShow(
            on: entryID, afterLogging: loggedSetID, instead: before ?? timer.state, now: now, name: exerciseName
        )
        if let next {
            if next != timer.state { timer.start(next) }
        } else if let shown = timer.state {
            // A rest that belongs to no set is not the business of the workout.
            let isOurs = shown.workoutID == workoutID && shown.setID != nil
            if endsMessage || (isOurs && shown.isRunning(at: now)) { timer.clear() }
        }
        noteRest()
        watchRestEnd()
    }

    /// Keeps the rest that runs on this screen: when it ends nothing else tells how it stood.
    private func noteRest() {
        guard case .running(let state) = rest else { return }
        // It was over, the next set stood there, and it got more time on the Lock Screen: nothing is printed again.
        if let old = shownRest, old.endDate <= services.now(), !isHeld { printedNow = nil }
        if shownRest != state { shownRest = state }
        if isTouched { isHeld = true }
    }

    /// Something lies over the page, or has just gone. A rest that ended behind it changed the page already, without motion:
    /// it must not come with a push when the page is seen again.
    private func restEndedBehind() {
        if let end = printEnds, end <= services.now() { printEnds = nil }
        if case .running = rest { return }
        guard shownRest != nil else { return }
        shownRest = nil
        isHeld = false
        arrival = .nothing
        printedNow = nil
    }

    private var isCovered: Bool { isListOpen || typing != nil || changing != nil }

    /// Tells ``printPhase`` that the print or the rest is over: nothing in the store or the timer changes then.
    private func watchRestEnd() {
        restEnd?.cancel()
        restEnd = nil
        let now = services.now()
        let rest = services.restTimer.state.flatMap { $0.wasSkipped ? nil : $0.endDate }
        guard let next = [rest, printEnds].compactMap(\.self).filter({ $0 > now }).min() else { return }
        restEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(next.timeIntervalSince(now) + 0.05))
            guard !Task.isCancelled, let self else { return }
            self.restEnd = nil
            self.restHasEnded()
        }
    }

    /// The moment in which a rest or a print is over, with the screen in front.
    private func restHasEnded() {
        endedRests += 1
        if isCovered { restEndedBehind() }
        // A rest that is made longer now, on the Lock Screen, comes back without a print.
        if case .lifting = printPhase { printedNow = nil }
        watchRestEnd()
    }

    /// For the widgets and the Lock Screen only; the new screen has the window of the rest.
    func addRest() {
        services.restTimer.extend(by: 30)
        readLog()
        noteRest()
        watchRestEnd()
    }

    func skipRest() {
        services.restTimer.skip()
        readLog()
    }

    /// The set whose rest the clock shows, as long as it stands there. Mostly it is the printed one. While two exercises take
    /// turns the clock is the one of the exercise that comes next: changes of the length belong to this set.
    var restSetID: UUID? {
        if case .running(let state) = rest { return state.setID }
        return shownRest?.setID
    }

    /// "Start now": the rest ends without a sound, and the next set comes with a small push. One step for Undo.
    func startNow() {
        run(notSaved(nil)) {
            if case .running(let state) = self.rest, let setID = state.setID {
                self.show(try self.store.endRest(afterSet: setID, in: self.workoutID, now: self.services.now()))
                if self.services.restTimer.state?.setID == setID { self.services.restTimer.skip() }
                self.readLog()
            }
            self.forgetPrint()
            self.arrival = .startedEarly
            self.watchRestEnd()
        }
    }

    /// Nothing is printed, no rest stands here.
    private func forgetPrint() {
        shownRest = nil
        isHeld = false
        printedNow = nil
        printEnds = nil
        savedSetID = nil
        arrival = .nothing
    }

    private func readLog() {
        if let stored = try? store.log(of: workoutID), stored != log { log = stored }
    }

    // MARK: The length of the rest

    /// What the window of the rest is about: the rest after one set. Keep the set while the window is open.
    struct RestSetting: Equatable, Sendable {
        /// The set whose rest it is; not done yet: the rest it will start.
        var setID: UUID
        var exerciseID: UUID
        /// For "Always for …".
        var exerciseName: String
        /// The length now.
        var seconds: Int
        /// The rest after that set; `nil` while the set is not done.
        var rest: RestTimerState?
    }

    /// For a tap on the time: the rest that runs or is over, else the one that the next set starts. `nil`: there is none, for
    /// example in the middle of a round of a superset.
    var restSetting: RestSetting? {
        switch rest {
        case .running(let state): state.setID.flatMap(restSetting(afterSet:))
        case .over: services.restTimer.state?.setID.flatMap(restSetting(afterSet:))
        case .waiting: isAllDone ? nil : currentSet.flatMap { restSetting(afterSet: $0.id) }
        }
    }

    func restSetting(afterSet setID: UUID) -> RestSetting? {
        guard let workout, let entry = WorkoutLogic.location(ofSet: setID, in: workout)?.entry,
              let seconds = logged?.restLength(afterSet: setID)
        else { return nil }
        let last = self.rest(of: entry.id)
        return RestSetting(
            setID: setID, exerciseID: entry.exerciseID, exerciseName: exerciseName(entry), seconds: Int(seconds.rounded()),
            rest: last?.setID == setID ? last : nil
        )
    }

    /// A quick choice of the window: a running rest changes at once, counted from the end of the set. 15 seconds to 10 minutes
    /// (`RestLimits`).
    /// - Parameter always: "Always for …": also the exercise, its other sets today and the plans; the message at the bottom
    ///   offers Undo. `false`: only this rest.
    func setRest(_ seconds: Int, afterSet setID: UUID, always: Bool) {
        run(notSaved(nil)) {
            let now = self.services.now()
            if always {
                self.show(try self.store.setRestForGood(
                    seconds, afterSet: setID, in: self.workoutID, now: now, undo: self.services.undo
                ))
            } else {
                self.show(try self.store.setRest(seconds, afterSet: setID, in: self.workoutID, now: now))
            }
            self.syncRest(endsMessage: true)
        }
    }

    /// Plus or minus: `RestLimits.step` seconds, or any other number.
    func changeRest(by seconds: Int, afterSet setID: UUID, always: Bool) {
        guard let logged, let length = WorkoutEditor.restLength(afterSet: setID, changedBy: seconds, in: logged) else { return }
        setRest(length, afterSet: setID, always: always)
    }

    // MARK: Done earlier than logged

    /// The set that was logged just now was probably done earlier. Shown for 10 seconds beside the rest; `nil` otherwise.
    var lateLog: LateLog? { logged?.lateLog(now: services.now()) }

    /// Takes a choice of ``lateLog``.
    func setEnded(_ choice: LateLog.Choice) {
        run(notSaved(nil)) {
            self.show(try self.store.setEnded(choice, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()))
            self.syncRest(endsMessage: true)
        }
    }

    /// "Set ended: now, 1, 2, 3 min ago" in the window of the rest: the numbers that are possible for the newest set.
    var minutesSinceSet: [Int] { logged?.minutesSinceSet(now: services.now()) ?? [] }

    func setEnded(minutesAgo minutes: Int) {
        run(notSaved(nil)) {
            self.show(try self.store.setEnded(
                minutesAgo: minutes, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()
            ))
            self.syncRest(endsMessage: true)
        }
    }

    // MARK: Taking turns

    /// Two exercises that were logged A, B, A go on in turns; `nil` when nothing takes turns.
    var turns: TurnTaking? { logged?.turns }

    /// The name for "Taking turns with …": the other exercise of the pair, seen from the one on screen.
    var turnsPartnerName: String? {
        guard let turns, let entryID, let id = turns.partner(of: entryID) else { return nil }
        return workout?.exercises.first { $0.id == id }.map(exerciseName)
    }

    /// Ends it for this workout.
    func stopTurns() {
        run(notSaved(nil)) {
            self.show(try self.store.stopTakingTurns(in: self.workoutID))
            self.newTurns = nil
            self.syncRest()
        }
    }

    // MARK: The set that waits

    /// The set whose rest has been over for a minute while nothing was logged; `nil` when nothing waits. For other places:
    /// `services.workouts.logged(id).waitingSet(now:)`.
    var waitingSet: WaitingSet? { logged?.waitingSet(now: services.now()) }

    // MARK: Logging (5.2)

    var isLocked: Bool { uptime() < lockedUntil }

    /// The round button.
    func pressMain() {
        guard !isLocked else { return }
        switch mainAction {
        case .log: logCurrentSet(reps: nil)
        case .typeWeight: openKeypad(.weight)
        case .typeReps: openKeypad(.reps)
        case .next: goToNextOpen()
        case .finish: finish()
        }
    }

    /// - Parameter reps: The number of the dial; `nil`: the old button, which logs what the set holds and slides to the next
    ///   exercise. With a number the place moves at once.
    private func logCurrentSet(reps: Int?) {
        guard let entry = currentEntry, let set = currentSet else { return }
        let exercise = currentExercise, number = entry.number(ofSet: set.id)
        run(notSaved(number)) {
            let now = self.services.now()
            let result = try self.store.logSet(
                set.id, in: self.workoutID, rest: self.services.restTimer.state, isBodyweight: self.isBodyweight(exercise), reps: reps, now: now
            )
            self.lockedUntil = self.uptime() + Self.lockTime
            self.answersLockedUntil = self.uptime() + Self.answerLockTime
            self.chosenSetID = nil
            self.lastMove = result.logged.log.steps.last?.move
            self.newTurns = result.logged.turns.flatMap { $0.causedBy == set.id ? $0 : nil }
            self.show(result.logged)
            let target = WorkoutLogic.entryAfterLogging(
                in: entry.id, wasWarmup: set.type == .warmup, decision: result.restDecision, workout: result.logged.workout,
                turns: result.logged.turns
            )
            if let reps {
                self.dialNumbers[set.id] = reps
                self.forgetPrint()
                self.isOpenedByHand = false
                // Nothing is left to rest for after the last set [16].
                self.syncRest(on: target ?? entry.id, afterLogging: set.id, endsMessage: true)
                if let target {
                    self.cameFrom = entry.id
                    self.move(to: target, direction: 1)
                }
                self.printedNow = set.id
                self.savedSetID = set.id
                if let location = self.location(ofSet: set.id) {
                    self.printEnds = now.addingTimeInterval(max(Self.printTime, self.printedSet(location).weight.settles))
                }
                self.noteRest()
                self.watchRestEnd()
                WorkoutHints.note(.setSaved, for: self)
                // The block makes the haptics when the number is printed.
                let length = result.logged.restLength(afterSet: set.id)
                self.announce(WorkoutText.saved(set: number, reps: reps, rest: self.isAllDone ? nil : length))
                return
            }
            Haptics.play(.setDone, settings: self.services.settings)
            self.announce(number.map { String(localized: "Set \($0) saved", bundle: .appLanguage, comment: "VoiceOver: announced after a set was logged") }
                ?? String(localized: "Warm-up saved", bundle: .appLanguage, comment: "VoiceOver: announced after a warm-up was logged"))
            // Nothing is left to rest for after the last set [16].
            self.syncRest(on: target ?? entry.id, afterLogging: set.id, endsMessage: true)
            if let target { self.slide(to: target) }
        }
    }

    /// Brings the next exercise in after a moment. With VoiceOver only once the question is answered or skipped.
    private func slide(to target: UUID) {
        slide?.cancel()
        slideTarget = target
        if isVoiceOverOn(), question != nil { return }
        lockedUntil = uptime() + Self.slideDelay + Self.slideTime + Self.lockTime
        slide = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.slideDelay))
            guard !Task.isCancelled else { return }
            self?.finishSlide()
        }
    }

    private func finishSlide() {
        guard let target = slideTarget else { return }
        slideTarget = nil
        // Not while something is open: the round button then says "Next".
        guard sheet == nil, typing == nil, changing == nil, howTo == nil, !asksToDiscard else {
            lockedUntil = 0
            return
        }
        cameFrom = entryID
        move(to: target, direction: 1)
        announceExercise()
    }

    private func cancelSlide() {
        slide?.cancel()
        slide = nil
        slideTarget = nil
    }

    /// Tells when the exercise that slides in by itself has arrived; for tests.
    func waitForSlide() async { await slide?.value }

    // MARK: The print block (contract 10)

    /// The repetitions the plan has for the current set; without any the lower end of its range, and without that 10.
    var plannedReps: Int {
        if let reps = currentSet?.reps { return reps }
        let least = currentEntry?.repMin ?? 0
        return least > 0 ? least : 10
    }

    /// The number in the middle of the dial. It holds for the current set only and is kept for it while the app runs; the
    /// next set starts at its plan. Nothing is stored before ``log(reps:)``.
    var dialReps: Int {
        get { currentSet.flatMap { dialNumbers[$0.id] } ?? plannedReps }
        set {
            guard let set = currentSet, newValue != dialReps else { return }
            dialNumbers[set.id] = newValue
            WorkoutHints.note(.dialMoved, for: self)
        }
    }

    /// Saves the current set with this number, also without a weight. One step for Undo. When it cannot be saved nothing
    /// changes and ``failure`` is set.
    func log(reps: Int) {
        guard currentSet != nil else { return }
        logCurrentSet(reps: reps)
    }

    /// Changes the repetitions of a saved set: one step for Undo. With 0 there is no answer either.
    func correct(_ reps: Int, of setID: UUID) {
        guard let location = location(ofSet: setID), location.set.isDone, location.set.reps != reps else { return }
        run(notSaved(location.number)) {
            self.show(try self.store.changeLoggedSet(
                setID, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()
            ) {
                $0.reps = reps
                if reps == 0 { $0.rir = nil }
            })
        }
    }

    /// Answers the question of a saved set, or changes its answer: one step for Undo.
    /// - Parameter rir: 0 to 4, 4 means 4 or more. `nil` closes the open question, or removes an answer.
    func setAnswer(_ rir: Double?, of setID: UUID) {
        guard let location = location(ofSet: setID), location.set.isDone else { return }
        let isOpen = question?.set.id == setID
        guard isOpen || location.set.rir != rir else { return }
        run(String(localized: "The answer was not saved", bundle: .appLanguage, comment: "Title of an error message")) {
            let rest = self.services.restTimer.state, now = self.services.now()
            if isOpen {
                self.show(try self.store.answerQuestion(rir, in: self.workoutID, rest: rest, now: now))
            } else {
                self.show(try self.store.changeLoggedSet(setID, in: self.workoutID, rest: rest, now: now) { $0.rir = rir })
            }
            Haptics.play(.selection, settings: self.services.settings)
        }
    }

    func location(ofSet setID: UUID) -> WorkoutLogic.SetLocation? {
        workout.flatMap { WorkoutLogic.location(ofSet: setID, in: $0) }
    }

    /// The sets of this workout that are better than ever before.
    var bests: Set<UUID> {
        guard let workout, let history else { return [] }
        if let bestsCache, bestsCache.workout == workout { return bestsCache.sets }
        let events = PersonalRecords.newRecords(in: workout, history: history.workouts, loadTypes: library.mapValues(\.loadType))
        let sets = Set(events.map(\.setID))
        bestsCache = (workout, sets)
        return sets
    }

    /// Where the workout stands, for the ``PrintBlock``. It follows from the workout, its rests and the time:
    ///
    /// 1. Nothing is open: the colour stays.
    /// 2. The rest of this screen runs: the number of the set that was saved, and the clock.
    /// 3. Something lies over the page: the next set stands behind it.
    /// 4. The print still moves, or a finger came down before the rest was over: as 2, at 0:00.
    /// 5. The next set, and how it came.
    var printPhase: PrintPhase {
        _ = endedRests
        if isAllDone {
            guard let last = logged?.lastLoggedSet, let location = location(ofSet: last.id) else { return .lifting() }
            return .full(printedSet(location))
        }
        if case .running(let state) = rest, let phase = resting(state) { return phase }
        if isCovered { return .lifting() }
        let ended = endedRest
        if let printEnds, services.now() < printEnds, let phase = ended.flatMap(resting) ?? printedOnly { return phase }
        guard let ended else { return .lifting(after: arrival) }
        if isHeld, let phase = resting(ended) { return phase }
        return .lifting(after: ended.wasSkipped ? .startedEarly : .restOver)
    }

    /// ``shownRest`` as it is now, when it is over and its set is still there.
    private var endedRest: RestTimerState? {
        guard let setID = shownRest?.setID, let location = location(ofSet: setID), let rest = rest(of: location.entry.id), rest.setID == setID
        else { return nil }
        return rest
    }

    private func resting(_ state: RestTimerState) -> PrintPhase? {
        guard let location = printedID(for: state).flatMap(location(ofSet:)), location.set.isDone else { return nil }
        return .resting(printedSet(location), rest: RestSpan(start: state.startDate, end: state.endDate))
    }

    /// A set that started no rest: it is printed, and the next one comes.
    private var printedOnly: PrintPhase? {
        guard let location = savedSetID.flatMap(location(ofSet:)), let done = location.set.completedAt else { return nil }
        return .resting(printedSet(location), rest: RestSpan(start: done, end: done))
    }

    /// The set whose number stands on the page while `state` runs: the one that was saved last. Two exercises that take turns
    /// show the rest of the one that is next.
    private func printedID(for state: RestTimerState) -> UUID? {
        if let savedSetID, location(ofSet: savedSetID)?.set.isDone == true { return savedSetID }
        guard !isOpenedByHand, let entryID, state.workoutExerciseID == entryID, let last = logged?.lastLoggedSet, let owner = location(ofSet: last.id)?.entry,
              turns?.partner(of: entryID) == owner.id
        else { return state.setID }
        return last.id
    }

    private func printedSet(_ location: WorkoutLogic.SetLocation) -> PrintedSet {
        let set = location.set, reps = set.reps ?? 0, isBest = bests.contains(set.id)
        let lacksWeight = set.weightKg == nil && !isBodyweight(exercise(location.entry))
        // The question stands where the word would be.
        let caption: String? = question?.set.id == set.id
            ? nil : isBest ? WorkoutText.newBest() : lacksWeight ? WorkoutText.whichWeight() : WorkoutText.repsUnit(reps)
        return PrintedSet(
            id: set.id, number: reps, caption: caption, isStrongCaption: isBest || lacksWeight,
            weight: isBest ? .best : location.entry.hasOpenSets ? .normal : .lastOfExercise, isNew: printedNow == set.id
        )
    }

    // MARK: The question (5.3)

    /// - Parameter rir: 0 to 4; `nil` skips the question.
    func answer(_ rir: Int?) {
        guard uptime() >= answersLockedUntil, question != nil else { return }
        run(String(localized: "The answer was not saved", bundle: .appLanguage, comment: "Title of an error message")) {
            self.show(try self.store.answerQuestion(
                rir.map(Double.init), in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()
            ))
            Haptics.play(.selection, settings: self.services.settings)
            if let target = self.slideTarget, self.isVoiceOverOn() { self.slide(to: target) }
        }
    }

    func undo() {
        cancelSlide()
        run(String(localized: "That could not be brought back.", bundle: .appLanguage, comment: "Title of the alert shown when Undo failed")) {
            let result = try self.store.undoLastStep(in: self.workoutID, now: self.services.now())
            guard let undone = result.undone else { return }
            self.lockedUntil = 0
            self.lastMove = nil
            self.newTurns = nil
            let entry = undone.step.entry.id
            switch undone.step.kind {
            case .logged:
                self.forgetPrint()
                self.arrival = .undo
                self.isOpenedByHand = false
                self.goBack(to: entry, in: result.logged.workout)
                self.chosenSetID = undone.step.setID
            case .restEnded:
                // The rest stands again where it was: on its exercise, or over the one that comes after its last set.
                self.forgetPrint()
                if let rest = undone.rest, !self.isRestShown(rest) { self.goBack(to: entry, in: result.logged.workout) }
            case .answered, .skipped, .changed, .reopened, .deleted, .timed:
                // What is on the screen stays: after the last set of an exercise the next one is there already.
                break
            }
            self.show(result.logged)
            // The set that was logged is open again: so is the rest before it.
            self.syncRest(instead: undone.changesRest ? undone.rest : nil, endsMessage: undone.changesRest)
            Haptics.play(.selection, settings: self.services.settings)
        }
    }

    private func goBack(to entry: UUID, in workout: WorkoutRecord) {
        guard entry != entryID, let index = workout.orderedExercises.firstIndex(where: { $0.id == entry }) else { return }
        direction = index < currentIndex ? -1 : 1
        chosenSetID = nil
        entryID = entry
    }

    // MARK: Other exercises

    func goToNextOpen() {
        guard let nextEntry else { return }
        go(to: nextEntry.id)
    }

    /// A swipe on the stage, or VoiceOver: the exercise before or after.
    func swipe(_ step: Int) {
        let target = currentIndex + step
        guard entries.indices.contains(target) else { return }
        go(to: entries[target].id)
    }

    /// Goes to an exercise by hand.
    func go(to target: UUID) {
        cancelSlide()
        guard target != entryID, let index = entries.firstIndex(where: { $0.id == target }) else { return }
        cameFrom = nil
        forgetPrint()
        isOpenedByHand = true
        // A tap that was meant for the exercise before must not log a set of this one.
        lockedUntil = max(lockedUntil, uptime() + Self.slideTime)
        move(to: target, direction: index < currentIndex ? -1 : 1)
        announceExercise()
    }

    private func move(to target: UUID, direction: Int) {
        guard workout?.exercises.contains(where: { $0.id == target }) == true else { return }
        self.direction = direction
        chosenSetID = nil
        entryID = target
        shownRest = nil
        rememberPlace()
        syncRest()
    }

    private func announceExercise() {
        if let name = currentExercise?.name { announce(name) }
    }

    // MARK: Sets

    func choose(_ setID: UUID) {
        guard let set = currentEntry?.sets.first(where: { $0.id == setID }) else { return }
        if set.isDone {
            openChange(of: setID)
        } else {
            chosenSetID = setID
        }
    }

    func setType(_ type: SetType, of setID: UUID) {
        guard let workout, let location = WorkoutLogic.location(ofSet: setID, in: workout), location.set.type != type else { return }
        run(notSaved(location.number)) {
            if location.set.isDone {
                self.show(try self.store.changeLoggedSet(
                    setID, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()
                ) { $0.type = type })
            } else {
                self.show(try self.store.setType(type, forSet: setID, in: self.workoutID, now: self.services.now()))
            }
        }
    }

    /// "Change a set" goes away by a tap where the round button stands a moment later: a double tap must not log a set.
    private func closeChange() {
        guard changing != nil else { return }
        changing = nil
        lockedUntil = max(lockedUntil, uptime() + Self.lockTime)
    }

    func reopen(_ setID: UUID) {
        cancelSlide()
        run(notSaved(nil)) {
            self.show(try self.store.reopenSet(setID, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()))
            self.syncRest()
            self.closeChange()
        }
    }

    func delete(_ setID: UUID) {
        cancelSlide()
        run(notSaved(nil)) {
            self.show(try self.store.deleteSet(setID, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()))
            self.syncRest()
            self.closeChange()
        }
    }

    func addSet() {
        guard let entryID else { return }
        cancelSlide()
        run(notSaved(nil)) {
            self.show(try self.store.addSet(toExercise: entryID, in: self.workoutID, type: .working, now: self.services.now()))
        }
    }

    /// Whether the menu of the plus offers "Warm-up first".
    var canAddWarmup: Bool { currentEntry.map { !$0.countedSets.contains(where: \.isDone) } ?? false }

    func addWarmup() {
        guard let entryID else { return }
        run(notSaved(nil)) {
            let result = try self.store.addWarmup(toExercise: entryID, in: self.workoutID, now: self.services.now())
            self.show(result.workout)
            self.chosenSetID = result.setID
        }
    }

    // MARK: Numbers of the current set

    func step(_ field: SetNumbers.Field, by steps: Int) {
        if changing != nil {
            stepChange(field, by: steps)
            return
        }
        guard let entry = currentEntry, let set = currentSet else { return }
        switch field {
        case .weight:
            guard let weight = WorkoutLogic.steppedWeight(set.weightKg, steps: steps, stepKg: entry.stepKg, unit: unit) else { return }
            change { try self.store.enterWeight(weight, forSet: set.id, in: self.workoutID, now: self.services.now()) }
        case .reps:
            guard let reps = WorkoutLogic.steppedReps(set.reps, steps: steps, repMin: entry.repMin) else { return }
            change { try self.store.setReps(reps, forSet: set.id, in: self.workoutID, now: self.services.now()) }
        }
    }

    // MARK: Typing [19]

    struct Typing: Equatable {
        var field: SetNumbers.Field
        var weight: String
        var reps: String
        /// The field still shows the old number: the first digit replaces it.
        var isWeightUntouched = true
        var isRepsUntouched = true
        /// `nil`: the numbers of "change a set".
        var setID: UUID?
        /// The open sets as they were, for the cross after the app was away.
        var before: [SetRecord]
        /// The numbers of "change a set" as they were, for the same.
        var draft: SetRecord?
    }

    func openKeypad(_ field: SetNumbers.Field) {
        if let changing {
            typing = Typing(
                field: field, weight: WorkoutLogic.weightFieldText(changing.draft.weightKg, unit: unit),
                reps: changing.draft.reps.map(String.init) ?? "", setID: nil, before: [], draft: changing.draft
            )
        } else if let entry = currentEntry, let set = currentSet {
            typing = Typing(
                field: field, weight: WorkoutLogic.weightFieldText(set.weightKg, unit: unit), reps: set.reps.map(String.init) ?? "",
                setID: set.id, before: entry.notDoneSets
            )
        }
    }

    /// A key was pressed; `text` is all that was typed since the keypad opened.
    func typed(_ text: String, in field: SetNumbers.Field) {
        guard var typing else { return }
        let isUntouched = field == .weight ? typing.isWeightUntouched : typing.isRepsUntouched
        if isUntouched, text == WorkoutLogic.untouchedField { return }
        switch field {
        case .weight:
            typing.weight = WorkoutLogic.typed(text, isWeight: true)
            typing.isWeightUntouched = false
        case .reps:
            typing.reps = WorkoutLogic.typed(text, isWeight: false)
            typing.isRepsUntouched = false
        }
        self.typing = typing
    }

    func switchTypedField() {
        guard let field = typing?.field else { return }
        typing?.field = field == .weight ? .reps : .weight
    }

    func focusTyped(_ field: SetNumbers.Field) {
        if typing != nil, typing?.field != field { typing?.field = field }
    }

    /// "Done" of the keypad: keeps the numbers. It never logs.
    func finishTyping() {
        guard keepTyped() else { return }
        typing = nil
    }

    /// The app leaves the screen while numbers are being typed: they are kept, so that nothing is lost when it is closed.
    func keepTypedInBackground() { _ = keepTyped() }

    private func keepTyped() -> Bool {
        guard let typing else { return false }
        let weight = typing.weight.isEmpty ? nil : NumberInput.kilograms(typing.weight, unit: unit)
        let reps = typing.reps.isEmpty ? nil : NumberInput.decimal(typing.reps).map { Int($0) }
        guard let setID = typing.setID else {
            if !typing.isWeightUntouched { changing?.draft.weightKg = weight }
            if !typing.isRepsUntouched { changing?.draft.reps = reps }
            return true
        }
        return run(notSaved(currentEntry?.number(ofSet: setID))) {
            if !typing.isWeightUntouched {
                self.show(try self.store.enterWeight(weight, forSet: setID, in: self.workoutID, now: self.services.now()))
            }
            if !typing.isRepsUntouched {
                self.show(try self.store.setReps(reps, forSet: setID, in: self.workoutID, now: self.services.now()))
            }
        }
    }

    /// The cross of the keypad: the old numbers stand again.
    func cancelTyping() {
        guard let typing else { return }
        self.typing = nil
        guard typing.setID != nil else {
            if let draft = typing.draft { changing?.draft = draft }
            return
        }
        let now = services.now()
        change {
            var result = self.workout
            for old in typing.before {
                guard let set = result?.exercises.lazy.flatMap(\.sets).first(where: { $0.id == old.id }),
                      set.weightKg != old.weightKg || set.reps != old.reps
                else { continue }
                result = try self.store.updateSet(old.id, in: self.workoutID, now: now) {
                    $0.weightKg = old.weightKg
                    $0.reps = old.reps
                }
            }
            return result
        }
    }

    /// The numbers of the open sets that take the weight that is being typed.
    var typedTakers: [Int] {
        guard let typing, let setID = typing.setID, !typing.isWeightUntouched, let workout, let entry = currentEntry,
              let weight = NumberInput.kilograms(typing.weight, unit: unit)
        else { return [] }
        return WorkoutEditor.setsTaking(weightKg: weight, from: setID, in: workout)
            .filter { $0.id != setID }.compactMap { entry.number(ofSet: $0.id) }
    }

    // MARK: Change a set [18]

    struct Changing: Equatable {
        let entryID: UUID
        let original: SetRecord
        var draft: SetRecord
        var onlyThisOne = false
    }

    func openChange(of setID: UUID) {
        guard let workout, let location = WorkoutLogic.location(ofSet: setID, in: workout), location.set.isDone else { return }
        changing = Changing(entryID: location.entry.id, original: location.set, draft: location.set)
    }

    /// The cross: nothing is written.
    func cancelChange() { closeChange() }

    func editChange(_ edit: (inout SetRecord) -> Void) {
        guard var changing else { return }
        edit(&changing.draft)
        self.changing = changing
    }

    func changeOnlyThisOne() { changing?.onlyThisOne = true }

    /// The numbers of the open sets that take the changed weight too.
    var changeFollowers: [Int] {
        guard let changing, !changing.onlyThisOne, changing.draft.weightKg != changing.original.weightKg, let workout,
              let entry = workout.exercises.first(where: { $0.id == changing.entryID })
        else { return [] }
        return WorkoutEditor.setsTaking(weightKg: changing.draft.weightKg, from: changing.original.id, in: workout)
            .filter { $0.id != changing.original.id }.compactMap { entry.number(ofSet: $0.id) }
    }

    private func stepChange(_ field: SetNumbers.Field, by steps: Int) {
        guard let changing, let entry = workout?.exercises.first(where: { $0.id == changing.entryID }) else { return }
        editChange { set in
            switch field {
            case .weight:
                if let weight = WorkoutLogic.steppedWeight(set.weightKg, steps: steps, stepKg: entry.stepKg, unit: unit) { set.weightKg = weight }
            case .reps:
                if let reps = WorkoutLogic.steppedReps(set.reps, steps: steps, repMin: entry.repMin) { set.reps = reps }
            }
        }
    }

    func saveChange() {
        guard let changing else { return }
        guard changing.draft != changing.original else {
            closeChange()
            return
        }
        let new = changing.draft, id = new.id
        let edit: (inout SetRecord) -> Void = {
            $0.type = new.type
            $0.weightKg = new.weightKg
            $0.reps = new.reps
            $0.rir = new.rir
        }
        let number = workout.flatMap { WorkoutLogic.location(ofSet: id, in: $0) }?.number
        run(notSaved(number)) {
            let rest = self.services.restTimer.state, now = self.services.now()
            if changing.onlyThisOne {
                self.show(try self.store.changeLoggedSet(id, in: self.workoutID, rest: rest, now: now, edit))
            } else {
                self.show(try self.store.changeLoggedSetAndFollowers(id, in: self.workoutID, rest: rest, now: now, edit))
            }
            self.closeChange()
        }
    }

    // MARK: Exercises of the workout

    func addExercise(_ exerciseID: UUID) {
        run(notSaved(nil)) {
            let addition = try self.store.addExercise(exerciseID, to: self.workoutID, now: self.services.now())
            self.show(addition.workout)
            self.go(to: addition.workoutExerciseID)
        }
    }

    func swap(_ entryID: UUID, with exerciseID: UUID) {
        run(notSaved(nil)) {
            guard let swap = try self.store.swapExercise(entryID, with: exerciseID, in: self.workoutID, now: self.services.now()) else { return }
            self.cancelSlide()
            self.cameFrom = nil
            self.direction = 1
            self.chosenSetID = nil
            self.entryID = swap.newWorkoutExerciseID
            self.show(swap.workout)
        }
    }

    func leaveOut(_ entryID: UUID) {
        cancelSlide()
        let wasCurrent = entryID == self.entryID
        let next = workout.flatMap { WorkoutLogic.nextOpenEntry(after: entryID, in: $0, turns: turns) }?.id
        run(notSaved(nil)) {
            let result = try self.store.removeExercise(entryID, from: self.workoutID, now: self.services.now(), undo: self.services.undo)
            if wasCurrent {
                self.cameFrom = nil
                self.direction = 1
                self.entryID = next == entryID ? nil : next
            }
            self.show(result, log: try self.store.log(of: self.workoutID))
        }
        if services.restTimer.state?.workoutExerciseID == entryID { services.restTimer.clear() }
    }

    func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        change { try self.store.moveExercises(fromOffsets: offsets, toOffset: destination, in: self.workoutID, now: self.services.now()) }
        readLog()
    }

    func move(_ entryID: UUID, up: Bool) {
        guard let index = entries.firstIndex(where: { $0.id == entryID }), entries.indices.contains(index + (up ? -1 : 1)) else { return }
        change { try self.store.moveExercise(entryID, toIndex: index + (up ? -1 : 1), in: self.workoutID, now: self.services.now()) }
        readLog()
    }

    // MARK: Notes, easy day, cardio

    func setNotes(_ notes: String, of entryID: UUID) {
        change { try self.store.setNotes(notes, forExercise: entryID, in: self.workoutID, now: self.services.now()) }
    }

    func setSeat(_ seat: String, of entryID: UUID) {
        let isEmpty = seat.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        change {
            let stored = try self.store.setMachine(isEmpty ? nil : seat, forExercise: entryID, in: self.workoutID, now: self.services.now())
            // An emptied field stays empty: finishing never erases what the exercise remembers.
            if isEmpty, let exerciseID = stored.exercises.first(where: { $0.id == entryID })?.exerciseID,
               try self.services.exercises.exercise(id: exerciseID)?.machineSetting != nil {
                try self.services.exercises.update(exerciseID, now: self.services.now()) { $0.machineSetting = nil }
            }
            return stored
        }
    }

    func setWorkoutNotes(_ notes: String) {
        change { try self.store.setNotes(notes, in: self.workoutID, now: self.services.now()) }
    }

    var isEasyDay: Bool { workout?.notFeelingWell ?? false }

    func setEasyDay(_ isOn: Bool) {
        change { try self.store.setNotFeelingWell(isOn, in: self.workoutID, now: self.services.now()) }
        // The day is over with this workout: "back to normal" also counts for what is started next.
        if !isOn { services.isEasyDay = false }
        load()
    }

    func deleteCardio(_ cardioID: UUID) {
        run(notSaved(nil)) {
            try self.store.removeCardio(cardioID, now: self.services.now(), undo: self.services.undo)
            self.load()
        }
    }

    // MARK: The end [25] [26]

    /// Whether a warm-up is done: it is saved, but not counted.
    var hasDoneWarmup: Bool { (workout?.doneSetCount ?? 0) > countedSets.done }

    var countedSets: (done: Int, all: Int) { (workout?.countedDoneSetCount ?? 0, workout?.countedSetCount ?? 0) }

    /// Opens the list at a page, or puts the page on top of the ones that are open.
    func openPage(_ page: WorkoutPage) {
        if case .changeSet(let setID) = page { openChange(of: setID) }
        if isListOpen {
            listPath.append(page)
        } else {
            // First the pages: the sheet comes up with them.
            listPath = [page]
            isListOpen = true
        }
    }

    /// Opens a sheet. While another one is still closing it waits for that: SwiftUI can drop a sheet that is asked for
    /// in that moment, and the tap would do nothing.
    func openSheet(_ sheet: WorkoutSheet) {
        if isSheetUp { nextSheet = sheet } else { self.sheet = sheet }
    }

    func sheetAppeared() { isSheetUp = true }

    func sheetClosed() {
        isSheetUp = false
        guard let next = nextSheet else { return }
        nextSheet = nil
        sheet = next
    }

    /// "End workout" of the menu: asks only when something would get lost.
    func end() {
        cancelSlide()
        if isAllDone { finish() } else { openSheet(.end) }
    }

    /// Whether there is anything to save.
    var hasSomethingToSave: Bool {
        guard let workout else { return false }
        return workout.doneSetCount > 0 || !workout.cardio.isEmpty
    }

    func finish() {
        cancelSlide()
        run(String(localized: "The workout was not saved", bundle: .appLanguage, comment: "Title of an error message")) {
            let now = self.services.now()
            // A forgotten workout ended with its last set, not when it was found.
            let end = try self.store.workout(id: self.workoutID).flatMap { WorkoutTimes.suggestedEnd(for: $0, now: now) }
            let result = try self.store.finish(self.workoutID, now: now, endedAt: end)
            if result.workout.notFeelingWell { self.services.isEasyDay = false }
            self.services.restTimer.clear()
            WorkoutPlace.clear(in: self.services.settings.defaults)
            self.sheet = nil
            self.nextSheet = nil
            self.isListOpen = false
            // It is saved from here on: nothing below may say that it is not.
            self.finished = FinishedWorkout.make(
                result.workout, services: self.services, library: self.library,
                history: (try? self.store.history()) ?? self.history?.workouts ?? []
            )
            self.workout = result.workout
            Haptics.play(.workoutFinished, settings: self.services.settings)
        }
    }

    /// Deletes the open workout. Undo brings it back, unless there was nothing in it.
    func discard() {
        cancelSlide()
        let keepsUndo = hasSomethingToSave
        run(String(localized: "The workout was not deleted", bundle: .appLanguage, comment: "Title of an error message")) {
            try self.store.discard(self.workoutID, now: self.services.now(), undo: keepsUndo ? self.services.undo : nil)
            self.services.restTimer.clear(ifWorkout: self.workoutID)
            self.services.isEasyDay = false
            WorkoutPlace.clear(in: self.services.settings.defaults)
            self.sheet = nil
            self.nextSheet = nil
            self.isListOpen = false
            self.phase = .gone
            Haptics.play(.destructiveConfirm, settings: self.services.settings)
        }
    }

    // MARK: Writing

    /// Runs a write. When it fails nothing changes on screen, and an alert offers to try it again.
    @discardableResult
    private func run(_ title: String, _ write: @escaping @MainActor () throws -> Void) -> Bool {
        do {
            try write()
            return true
        } catch {
            failure = Failure(title: title) { [weak self] in _ = self?.run(title, write) }
            return false
        }
    }

    private func change(_ write: @escaping @MainActor () throws -> WorkoutRecord?) {
        run(notSaved(nil)) {
            if let workout = try write() { self.show(workout) }
        }
    }

    private func notSaved(_ number: Int?) -> String {
        guard let number else { return String(localized: "That was not saved", bundle: .appLanguage, comment: "Title of an error message") }
        return String(localized: "Set \(number) was not saved", bundle: .appLanguage, comment: "Title of an error message")
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}

/// The exercise that was on screen last, so that the app opens there again after it was closed.
enum WorkoutPlace {
    private static let key = "workoutPlace"

    static func save(_ entryID: UUID, of workoutID: UUID, in defaults: UserDefaults) {
        let value = [workoutID.uuidString, entryID.uuidString]
        if defaults.stringArray(forKey: key) != value { defaults.set(value, forKey: key) }
    }

    static func entry(of workoutID: UUID, in defaults: UserDefaults) -> UUID? {
        guard let value = defaults.stringArray(forKey: key), value.count == 2, value[0] == workoutID.uuidString else { return nil }
        return UUID(uuidString: value[1])
    }

    static func clear(in defaults: UserDefaults) { defaults.removeObject(forKey: key) }
}
