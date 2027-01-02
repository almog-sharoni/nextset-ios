import Foundation
import LiftCore
import LiftData
import Observation
import SwiftUI
import UIKit

/// The open workout: one exercise at a time, one tap per set (docs/DESIGN.md 5).
///
/// Every change is written by the store before it is shown. The model itself keeps only where the user is: the exercise,
/// the chosen set, the number in the dial, what is being typed, and what is printed.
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

    /// Something was not saved. The alert offers to try again.
    struct Failure: Identifiable {
        let id = UUID()
        let title: String
        let retry: @MainActor () -> Void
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
    /// The set that was logged just now moved its exercise ahead of skipped ones. `nil` after the next set, after Undo and
    /// after a restart.
    private(set) var lastMove: ExerciseMove?
    /// The set that was logged just now made two exercises take turns: "Taking turns with …", said once. `nil` after the next
    /// set, after Undo and after a restart; ``turns`` stays.
    private(set) var newTurns: TurnTaking?

    /// The list of exercises is open: the only sheet of the screen. Its pages lie in it, so no sheet has to wait for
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
    /// The keypad that "Done" has closed; its last key may still be on the way.
    private var closedTyping: Typing?
    private(set) var changing: Changing? {
        didSet { if (changing == nil) != (oldValue == nil) { restEndedBehind() } }
    }
    var failure: Failure? {
        didSet {
            guard failure == nil, oldValue != nil, changing != nil, typing == nil, !isChangePageOpen else { return }
            // "Which weight?" could not be saved, or the page was pulled down and that failed. Nothing on the screen shows the
            // set that was being changed any more: the next keypad must not belong to it. "Try again" has its own copy.
            changing = nil
            closedTyping = nil
        }
    }
    private(set) var finished: FinishedWorkout?

    @ObservationIgnored private var history: (revision: Int, workouts: [WorkoutRecord])?
    @ObservationIgnored private var libraryRevision: Int?
    @ObservationIgnored private var floorEntries: Set<UUID> = []
    /// Where the dial stands, by ``SetRecord/id``, for the sets whose number was moved or saved. Forgotten when the app ends.
    /// The services keep them too: the model goes with the screen when the workout is put aside.
    private var dialNumbers: [UUID: Int] = [:] {
        didSet { services.dialNumbers = (workoutID, dialNumbers) }
    }
    /// How the set that is open now came: after "Start now" or after Undo.
    private var arrival = PrintPhase.Arrival.nothing
    /// The set that was saved here just now: its number is printed. An older rest that comes back prints nothing.
    private var printedNow: UUID?
    /// The set that was saved last, as long as the exercise on screen follows from it: its number stands on the page, also when
    /// the rest that runs is the one of the exercise it takes turns with.
    private var savedSetID: UUID?
    /// The motion of the print lasts from the set until then, whatever the rest does. Both ends, because the clock of the phone
    /// can be set back.
    private var printTime: DateInterval?
    private var printEnds: Date? { printTime?.end }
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

    /// A set without a rest stands printed this long.
    static let leastPrintTime: TimeInterval = 0.9

    init(workoutID: UUID, services: AppServices) {
        self.workoutID = workoutID
        self.services = services
        if services.dialNumbers.workoutID == workoutID { dialNumbers = services.dialNumbers.numbers }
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
        if entryID == nil {
            entryID = WorkoutPlace.entry(of: workoutID, in: services.settings.defaults)
        }
        if entryID.flatMap({ id in record.exercises.first { $0.id == id } }) == nil {
            entryID = WorkoutLogic.firstOpenEntry(in: record)?.id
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

    /// The set that a tap on the block saves; `nil` when every set of the exercise is done.
    var currentSet: SetRecord? {
        guard let entry = currentEntry else { return nil }
        if let chosenSetID, let set = entry.sets.first(where: { $0.id == chosenSetID && !$0.isDone }) { return set }
        return entry.orderedSets.first { !$0.isDone }
    }

    /// The set whose numbers are shown: the current one, else the last one of the exercise.
    var shownSet: SetRecord? { currentSet ?? currentEntry?.orderedSets.last }

    var isAllDone: Bool { workout?.isAllDone ?? false }

    func isBodyweight(_ exercise: ExerciseRecord?) -> Bool { exercise?.equipment == .bodyweight }

    var question: WorkoutLogic.SetLocation? {
        guard let workout, let set = log.question(in: workout) else { return nil }
        return WorkoutLogic.location(ofSet: set.id, in: workout)
    }

    /// The newest step that Undo takes back.
    var lastStep: WorkoutUndoStep? { workout.flatMap { log.lastStep(in: $0, now: services.now()) } }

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
        case .offTheFloor: openPage(.swap(entryID: entryID))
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
        // A rest of a set that lies in the future is over: the clock was set back since, as in ``LoggedWorkout/rest(of:now:name:)``.
        guard let state = services.restTimer.state, !state.wasSkipped, state.workoutID == nil || state.workoutID == workoutID,
              state.setID == nil || state.startDate.timeIntervalSince(now) <= LoggedWorkout.clockTolerance, isRestShown(state)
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
        guard let logged, !logged.workout.isDone, let entryID = target ?? entryID else { return }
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
        if let end = printEnds, end <= services.now() { printTime = nil }
        if case .running = rest { return }
        guard shownRest != nil else { return }
        shownRest = nil
        isHeld = false
        arrival = .nothing
        printedNow = nil
    }

    private var isChangePageOpen: Bool {
        isListOpen && listPath.contains { if case .changeSet = $0 { true } else { false } }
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
        if let end = printEnds, end <= services.now() { printTime = nil }
        if isCovered { restEndedBehind() }
        // A rest that is made longer now, on the Lock Screen, comes back without a print.
        if case .lifting = printPhase { printedNow = nil }
        watchRestEnd()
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
        printTime = nil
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
    var lateLog: LateLog? { lateLog(for: LateLog.shownFor) }

    /// The same for another time: with VoiceOver the line has to be found first.
    func lateLog(for seconds: TimeInterval) -> LateLog? { logged?.lateLog(now: services.now(), shownFor: seconds) }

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

    /// The name for "Taking turns with …": the other exercise of the pair, seen from this one.
    func turnsPartnerName(of entryID: UUID) -> String? {
        guard let id = turns?.partner(of: entryID) else { return nil }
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

    // MARK: Saving a set

    /// Saves the current set with this number of repetitions, also without a weight. One step for Undo. After the last set of
    /// an exercise the place moves to the next one at once. When it cannot be saved nothing changes and ``failure`` is set.
    func log(reps: Int) {
        guard let entry = currentEntry, let set = currentSet else { return }
        let exercise = currentExercise, number = entry.number(ofSet: set.id)
        run(notSaved(number)) {
            let now = self.services.now()
            let result = try self.store.logSet(
                set.id, in: self.workoutID, rest: self.services.restTimer.state, isBodyweight: self.isBodyweight(exercise), reps: reps, now: now
            )
            self.chosenSetID = nil
            self.lastMove = result.logged.log.steps.last?.move
            self.newTurns = result.logged.turns.flatMap { $0.causedBy == set.id ? $0 : nil }
            self.show(result.logged)
            let target = WorkoutLogic.entryAfterLogging(
                in: entry.id, wasWarmup: set.type == .warmup, decision: result.restDecision, workout: result.logged.workout,
                turns: result.logged.turns
            )
            self.dialNumbers[set.id] = reps
            self.forgetPrint()
            self.isOpenedByHand = false
            // Nothing is left to rest for after the last set [16].
            self.syncRest(on: target ?? entry.id, afterLogging: set.id, endsMessage: true)
            if let target { self.move(to: target) }
            self.printedNow = set.id
            self.savedSetID = set.id
            if let location = self.location(ofSet: set.id) {
                self.printTime = DateInterval(start: now, duration: max(Self.leastPrintTime, self.printedSet(location).weight.settles))
            }
            self.noteRest()
            self.watchRestEnd()
            WorkoutHints.note(.setSaved, for: self)
            // The block makes the haptics when the number is printed.
            let length = result.logged.restLength(afterSet: set.id)
            self.announce([WorkoutText.saved(set: number, reps: reps, rest: self.isAllDone ? nil : length), self.movedUp(entry)]
                .compactMap(\.self).joined(separator: " "))
        }
    }

    /// "Lat Pulldown moved up to second place", when this set moved its exercise ahead of others.
    private func movedUp(_ entry: WorkoutExerciseRecord) -> String? {
        guard let move = lastMove, move.movedIDs.contains(entry.id), let place = entries.firstIndex(where: { $0.id == entry.id }) else { return nil }
        return WorkoutText.movedUp(exerciseName(entry), to: place + 1) + "."
    }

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
        if let printTime, services.now() >= printTime.start, services.now() < printTime.end, let phase = ended.flatMap(resting) ?? printedOnly { return phase }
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

    // MARK: Undo

    func undo() {
        run(String(localized: "That could not be brought back.", bundle: .appLanguage, comment: "Title of the alert shown when Undo failed")) {
            let result = try self.store.undoLastStep(in: self.workoutID, now: self.services.now())
            guard let undone = result.undone else { return }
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
                // Where the dial stood when it was saved: later corrections are taken back by now.
                self.dialNumbers[undone.step.setID] = self.location(ofSet: undone.step.setID)?.set.reps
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
        guard entry != entryID, workout.exercises.contains(where: { $0.id == entry }) else { return }
        chosenSetID = nil
        entryID = entry
    }

    // MARK: Other exercises

    /// VoiceOver on the name: the exercise before or after.
    func swipe(_ step: Int) {
        let target = currentIndex + step
        guard entries.indices.contains(target) else { return }
        go(to: entries[target].id)
    }

    /// Goes to an exercise by hand.
    func go(to target: UUID) {
        guard target != entryID, entries.contains(where: { $0.id == target }) else { return }
        forgetPrint()
        isOpenedByHand = true
        move(to: target)
        announceExercise()
    }

    private func move(to target: UUID) {
        guard workout?.exercises.contains(where: { $0.id == target }) == true else { return }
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

    func reopen(_ setID: UUID) {
        run(notSaved(nil)) {
            self.show(try self.store.reopenSet(setID, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()))
            // The set holds what was done, also when that was corrected after it was saved: the dial starts there.
            self.dialNumbers[setID] = nil
            self.syncRest()
            self.changing = nil
        }
    }

    func delete(_ setID: UUID) {
        run(notSaved(nil)) {
            self.show(try self.store.deleteSet(setID, in: self.workoutID, rest: self.services.restTimer.state, now: self.services.now()))
            self.syncRest()
            self.changing = nil
        }
    }

    func addSet() {
        guard let entryID else { return }
        run(notSaved(nil)) {
            self.show(try self.store.addSet(toExercise: entryID, in: self.workoutID, type: .working, now: self.services.now()))
        }
    }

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

    /// The weight in the keypad. The repetitions have the dial.
    struct Typing: Equatable {
        var weight: String
        /// The keypad still shows the old number: the first digit replaces it.
        var isUntouched = true
        /// `nil`: the weight of "Change a set".
        var setID: UUID?
        /// The open sets as they were, for the cross after the app was away.
        var before: [SetRecord]
        /// "Change a set" as it was, for the same.
        var draft: SetRecord?
        /// "Which weight?" of a saved set was written when the app went away: the step that did it.
        var keptStep: UUID?
    }

    func openKeypad() {
        closedTyping = nil
        if let changing {
            typing = Typing(weight: WorkoutLogic.weightFieldText(changing.draft.weightKg, unit: unit), setID: nil, before: [], draft: changing.draft)
        } else if let entry = currentEntry, let set = currentSet {
            typing = Typing(weight: WorkoutLogic.weightFieldText(set.weightKg, unit: unit), setID: set.id, before: entry.notDoneSets)
        }
    }

    /// A key was pressed; `text` is all that was typed since the keypad opened. The keys come from another process: one that
    /// was pressed right before "Done" can arrive after it, and still belongs to that number.
    func typed(_ text: String) {
        if let typing {
            guard !typing.isUntouched || text != WorkoutLogic.untouchedField else { return }
            self.typing?.weight = WorkoutLogic.sanitizedDecimal(text)
            self.typing?.isUntouched = false
        } else if var late = closedTyping, text != WorkoutLogic.untouchedField {
            let weight = WorkoutLogic.sanitizedDecimal(text)
            guard weight != late.weight, late.isUntouched || weight.hasPrefix(late.weight) else { return }
            late.weight = weight
            late.isUntouched = false
            keepLate(late)
        }
    }

    /// What the field shows: also while the keypad goes away.
    var typedNumber: String { (typing ?? closedTyping)?.weight ?? "" }

    private func keepLate(_ late: Typing) {
        if late.setID != nil {
            // A set that is done by now keeps its weight: nobody would see it change.
            guard late.setID == currentSet?.id else { return }
            if keep(late) { closedTyping = late }
        } else if changing != nil {
            if keep(late) { closedTyping = late }
        } else if let setID = late.draft?.id {
            // It was written already, without the list.
            openChange(of: setID)
            if keep(late) { closedTyping = late }
            saveChange()
        }
    }

    /// "Done" of the keypad: keeps the numbers. It never logs.
    func finishTyping() {
        guard keepTyped() else { return }
        closedTyping = typing
        typing = nil
    }

    /// The app leaves the screen while numbers are being typed: they are kept, so that nothing is lost when it is closed.
    func keepTypedInBackground() {
        // In the list they wait on the page "Change a set" for its "Done".
        guard keepTyped(), typing?.setID == nil, !isListOpen, let changing, changing.draft != changing.original else { return }
        // "Which weight?" on the page: there is nothing but the keypad, so the saved set takes the weight now.
        do {
            if typing?.keptStep != nil {
                // The app went away before with another weight: for Undo it is one step all the same.
                try takeKeptBack()
                typing?.keptStep = nil
            }
            try write(changing)
            typing?.keptStep = log.steps.last?.id
            if let set = location(ofSet: changing.original.id)?.set {
                self.changing = Changing(entryID: changing.entryID, original: set, draft: set)
            }
        } catch {
            // It still stands in the keypad, and its "Done" says so when it cannot be saved then either.
        }
    }

    /// Takes the weight back that ``keepTypedInBackground()`` wrote, and that of the open sets with it.
    private func takeKeptBack() throws {
        guard let typing, let step = typing.keptStep, let old = typing.draft else { return }
        let now = services.now()
        if step == log.steps.last?.id {
            show(try store.undoLastStep(in: workoutID, now: now).logged)
        } else {
            // Something was done since, which stays: only this set gets its weight again.
            show(try store.changeLoggedSet(old.id, in: workoutID, rest: services.restTimer.state, now: now) { $0.weightKg = old.weightKg })
        }
    }

    private func keepTyped() -> Bool { typing.map(keep) ?? false }

    private func keep(_ typing: Typing) -> Bool {
        guard !typing.isUntouched else { return true }
        let weight = typing.weight.isEmpty ? nil : NumberInput.kilograms(typing.weight, unit: unit)
        guard let setID = typing.setID else {
            changing?.draft.weightKg = weight
            return true
        }
        return run(notSaved(currentEntry?.number(ofSet: setID))) {
            self.show(try self.store.enterWeight(weight, forSet: setID, in: self.workoutID, now: self.services.now()))
        }
    }

    /// The cross of the keypad: the old numbers stand again.
    func cancelTyping() {
        guard let typing else { return }
        if typing.keptStep != nil { run(notSaved(nil)) { try self.takeKeptBack() } }
        self.typing = nil
        closedTyping = nil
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
        guard let typing, let setID = typing.setID, !typing.isUntouched, let workout, let entry = currentEntry,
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
    func cancelChange() { changing = nil }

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
            self.changing = nil
            return
        }
        let number = location(ofSet: changing.original.id)?.number
        run(notSaved(number)) {
            try self.write(changing)
            self.changing = nil
        }
    }

    /// Writes what "Change a set" holds: one step for Undo.
    private func write(_ changing: Changing) throws {
        let new = changing.draft, id = new.id
        let edit: (inout SetRecord) -> Void = {
            $0.type = new.type
            $0.weightKg = new.weightKg
            $0.reps = new.reps
            $0.rir = new.rir
        }
        let rest = services.restTimer.state, now = services.now()
        if changing.onlyThisOne {
            show(try store.changeLoggedSet(id, in: workoutID, rest: rest, now: now, edit))
        } else {
            show(try store.changeLoggedSetAndFollowers(id, in: workoutID, rest: rest, now: now, edit))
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
            // Another exercise than the one on screen: only the list changes, and a rest stays where it is.
            let isCurrent = entryID == self.entryID
            if isCurrent {
                self.chosenSetID = nil
                self.entryID = swap.newWorkoutExerciseID
            }
            self.show(swap.workout)
            // One that was begun is finished now, with the sets it has: its rest goes on over the new one, which is next.
            self.syncRest()
        }
    }

    func leaveOut(_ entryID: UUID) {
        let wasCurrent = entryID == self.entryID
        let next = workout.flatMap { WorkoutLogic.nextOpenEntry(after: entryID, in: $0, turns: turns) }?.id
        run(notSaved(nil)) {
            let result = try self.store.removeExercise(entryID, from: self.workoutID, now: self.services.now(), undo: self.services.undo)
            if wasCurrent {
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
        // Asked for twice ("Train without a plan" and the empty workout itself): it is there.
        guard !isListOpen || listPath.last != page else { return }
        if case .changeSet(let setID) = page { openChange(of: setID) }
        if isListOpen {
            listPath.append(page)
        } else {
            // First the pages: the sheet comes up with them.
            listPath = [page]
            isListOpen = true
        }
    }

    /// Whether there is anything to save.
    var hasSomethingToSave: Bool {
        guard let workout else { return false }
        return workout.doneSetCount > 0 || !workout.cardio.isEmpty
    }

    func finish() {
        run(String(localized: "The workout was not saved", bundle: .appLanguage, comment: "Title of an error message")) {
            let now = self.services.now()
            // A forgotten workout ended with its last set, not when it was found.
            let end = try self.store.workout(id: self.workoutID).flatMap { WorkoutTimes.suggestedEnd(for: $0, now: now) }
            let result = try self.store.finish(self.workoutID, now: now, endedAt: end)
            if result.workout.notFeelingWell { self.services.isEasyDay = false }
            self.services.restTimer.clear()
            WorkoutPlace.clear(in: self.services.settings.defaults)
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
        let keepsUndo = hasSomethingToSave
        run(String(localized: "The workout was not deleted", bundle: .appLanguage, comment: "Title of an error message")) {
            try self.store.discard(self.workoutID, now: self.services.now(), undo: keepsUndo ? self.services.undo : nil)
            self.services.restTimer.clear(ifWorkout: self.workoutID)
            self.services.isEasyDay = false
            WorkoutPlace.clear(in: self.services.settings.defaults)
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
