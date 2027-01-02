import Foundation

// Session: logging with one question at a time and with Undo step by step (docs/DESIGN.md 5.2–5.4).
//
// - Logging a set saves it at once and opens the question "How many more reps could you do?" for it. A
//   question that was still open is left behind: its set stays without an answer.
// - The question stays until it is answered, skipped, or the next set is logged. Warm-ups, sets to failure and sets
//   without a single rep ask nothing (``SetRecord/isAskedAbout``). When the newest set is corrected to one that is asked
//   about, its question opens.
// - Every logged set, answer, skipped question and change of a logged set is one step, and so are "Start now" and a
//   corrected time. Undo takes back the newest step, up to ``WorkoutLog/maximumSteps`` of them.
// - A step remembers the set as it was, the question that was open and the rest that ran. What was changed
//   on other sets in between stays as it is.
// - The first logged set of an exercise, a warm-up too, moves it in front of the exercises that nobody has started:
//   directly after the last started one before it. They follow in their order. A superset moves as a whole, and counts
//   as started with the first set of any of its exercises. What has started never moves by itself, and a finished
//   workout is never put in another order. Undo of that set moves the exercise back, unless the list was changed since.
//
// The log is state of the open workout on this iPhone. It is saved with the workout, but it is not part of
// ``WorkoutRecord`` and not of a backup.

/// An exercise was logged before the ones in front of it were started, so it moved ahead of them by itself.
public struct ExerciseMove: Codable, Hashable, Sendable {
    /// The exercises that moved (``WorkoutExerciseRecord/id``), in order: one, or a whole superset.
    public var movedIDs: [UUID]
    /// All exercises of the workout in their order before and after the move.
    public var before: [UUID]
    public var after: [UUID]

    /// The skipped exercises, in order: they stood in front and come next now.
    public var skippedIDs: [UUID] {
        guard let last = before.lastIndex(where: movedIDs.contains), let first = after.firstIndex(where: movedIDs.contains) else { return [] }
        return after[first...].filter { !movedIDs.contains($0) && before[..<last].contains($0) }
    }

    /// The order that Undo brings back in a workout with the exercises `present`; `nil` when the list was changed by hand
    /// since the move: that order stands. An exercise that was taken out or one that was added at the end changes nothing
    /// about the order of the others.
    func orderBefore(in present: [UUID]) -> [UUID]? {
        let left = after.filter(present.contains)
        guard present.starts(with: left), left.count == after.count || left.count == present.count else { return nil }
        return before.filter(present.contains) + present.dropFirst(left.count)
    }
}

/// One thing that Undo takes back.
public struct WorkoutUndoStep: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Hashable, Sendable {
        /// A set was logged.
        case logged
        /// The question was answered.
        case answered
        /// The question was closed without an answer.
        case skipped
        /// "Save" in "change a set".
        case changed
        /// "Not done" in "change a set".
        case reopened
        /// "Delete" in "change a set".
        case deleted
        /// "Start now": the rest after the set was ended by hand.
        case restEnded
        /// The time of the set was corrected: it was done earlier than it was logged.
        case timed
    }

    /// What a corrected time changed besides the set.
    struct Timing: Codable, Hashable, Sendable {
        var adjustment: RestAdjustment?
        var keepsRest = false
        var lateLog: LateLog?
    }

    public var id: UUID
    public var kind: Kind
    /// The exercise entry with the set as it was before the step. Only this set is kept in it.
    public var entry: WorkoutExerciseRecord
    /// The set whose question was open before the step.
    public var questionSetID: UUID?
    /// The rest as it was before the step.
    public var rest: RestTimerState?
    /// Open sets that took the new weight along with a changed set, as they were before.
    public var followers: [SetRecord]
    /// The exercise moved ahead of skipped ones with this set (``Kind/logged`` only). `nil`: the order stayed.
    public var move: ExerciseMove?
    /// The exercises that took turns before the step (``Kind/logged`` only).
    var turns: TurnTaking?
    /// The rest of the set before the step (``Kind/timed`` only).
    var timing: Timing?

    /// The set as it was before the step.
    public var set: SetRecord { entry.sets[0] }
    /// ``SetRecord/id`` of the set.
    public var setID: UUID { self.set.id }

    init?(kind: Kind, setID: UUID, in workout: WorkoutRecord, questionSetID: UUID?, rest: RestTimerState?, id: UUID = UUID()) {
        guard var entry = workout.exercises.first(where: { $0.sets.contains { $0.id == setID } }) else { return nil }
        entry.sets.removeAll { $0.id != setID }
        self.id = id
        self.kind = kind
        self.entry = entry
        self.questionSetID = questionSetID
        self.rest = rest
        followers = []
        move = nil
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decode(Kind.self, forKey: .kind)
        entry = try container.decode(WorkoutExerciseRecord.self, forKey: .entry)
        questionSetID = try container.decodeIfPresent(UUID.self, forKey: .questionSetID)
        rest = try container.decodeIfPresent(RestTimerState.self, forKey: .rest)
        followers = try container.decodeIfPresent([SetRecord].self, forKey: .followers) ?? []
        // Not in logs that were saved before exercises moved by themselves.
        move = try container.decodeIfPresent(ExerciseMove.self, forKey: .move)
        turns = try? container.decodeIfPresent(TurnTaking.self, forKey: .turns)
        timing = try? container.decodeIfPresent(Timing.self, forKey: .timing)
        guard entry.sets.count == 1 else {
            throw DecodingError.dataCorruptedError(forKey: .entry, in: container, debugDescription: "A step holds one set")
        }
    }

    /// Whether Undo has something to put back in this workout. A step whose exercise was taken out or swapped since has not,
    /// and neither has "Start now" once the rest would be over anyway.
    func applies(to logged: LoggedWorkout, now: Date?) -> Bool {
        let owner = logged.entry(ofSet: setID)
        guard kind == .restEnded, let now else { return kind == .deleted ? owner == nil : owner != nil }
        guard let owner, let rest = logged.restoringRest(afterSet: setID).rest(of: owner.id, now: now) else { return false }
        return rest.setID == setID && rest.isRunning(at: now)
    }
}

/// The open question and the steps Undo can take back, saved with the open workout.
public struct WorkoutLog: Codable, Hashable, Sendable {
    /// How many steps are kept.
    public static let maximumSteps = 10

    /// The set the question "How many more reps could you do?" is about; `nil` when none is open.
    public var questionSetID: UUID?
    /// The steps, oldest first.
    public private(set) var steps: [WorkoutUndoStep]
    /// What does not follow from the sets about the rest of each exercise (WorkoutRests.swift).
    public internal(set) var rests = WorkoutRests()
    /// The exercises in the order in which the workout began, once that order was changed; `[]` before. An exercise that is
    /// listed twice is compared block by block with the last time, so its two entries must not be mixed up by a move.
    public private(set) var startOrder: [UUID] = []

    public init(questionSetID: UUID? = nil, steps: [WorkoutUndoStep] = []) {
        self.questionSetID = questionSetID
        self.steps = Array(steps.suffix(Self.maximumSteps))
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        questionSetID = try container.decodeIfPresent(UUID.self, forKey: .questionSetID)
        steps = try container.decodeIfPresent([WorkoutUndoStep].self, forKey: .steps) ?? []
        // Not in logs of older versions. When they cannot be read, the question and the undo steps still stand.
        rests = (try? container.decodeIfPresent(WorkoutRests.self, forKey: .rests)) ?? WorkoutRests()
        startOrder = (try? container.decodeIfPresent([UUID].self, forKey: .startOrder)) ?? []
    }

    /// Call with every change of the open workout: keeps the first order.
    public mutating func noteOrder(from old: WorkoutRecord, to new: WorkoutRecord) {
        if startOrder.isEmpty, Self.isNewOrder(from: old, to: new) { startOrder = old.orderedExercises.map(\.id) }
    }

    /// Whether the exercises that both have stand in another order. One that was added or taken out is no new order.
    public static func isNewOrder(from old: WorkoutRecord, to new: WorkoutRecord) -> Bool {
        let before = old.orderedExercises.map(\.id), after = new.orderedExercises.map(\.id)
        return before.filter(after.contains) != after.filter(before.contains)
    }

    /// The set of the open question, when the workout still has it as a done set.
    public func question(in workout: WorkoutRecord) -> SetRecord? {
        guard let questionSetID else { return nil }
        return workout.exercises.lazy.flatMap(\.sets).first { $0.id == questionSetID && $0.isDone }
    }

    /// What Undo would take back now: for VoiceOver ("Undo the answer", "Undo set 1").
    /// - Parameter now: Leaves "Start now" out once its rest would be over.
    public func lastStep(in workout: WorkoutRecord, now: Date? = nil) -> WorkoutUndoStep? {
        let logged = LoggedWorkout(workout: workout, log: self)
        return steps.last { $0.applies(to: logged, now: now) }
    }

    mutating func push(_ step: WorkoutUndoStep?) {
        guard let step else { return }
        steps.append(step)
        steps.removeFirst(max(steps.count - Self.maximumSteps, 0))
    }

    mutating func setFollowersOfLastStep(_ followers: [SetRecord]) {
        guard !steps.isEmpty else { return }
        steps[steps.count - 1].followers = followers
    }

    /// The time of a done set was corrected: Undo of a change of that set must not bring the old time back. Only the steps
    /// that corrected a time keep the one before.
    mutating func moveCompletion(ofSet setID: UUID, to date: Date) {
        for index in steps.indices where steps[index].setID == setID && steps[index].set.isDone && steps[index].kind != .timed {
            steps[index].entry.sets[0].completedAt = date
        }
    }

    /// Removes and gives the newest step that still applies; newer ones that do not are dropped.
    mutating func popStep(for workout: WorkoutRecord, now: Date) -> WorkoutUndoStep? {
        let logged = LoggedWorkout(workout: workout, log: self)
        while let step = steps.popLast() {
            if step.applies(to: logged, now: now) { return step }
        }
        return nil
    }
}

/// A workout together with its log, after a step or after Undo.
public struct LoggedWorkout: Hashable, Sendable {
    public var workout: WorkoutRecord
    public var log: WorkoutLog

    public init(workout: WorkoutRecord, log: WorkoutLog) {
        self.workout = workout
        self.log = log
    }
}

/// What Undo took back, and what the rest timer should show again.
public struct WorkoutUndone: Hashable, Sendable {
    public var step: WorkoutUndoStep
    /// The rest as it was before the step: put it back when it still runs, otherwise stop the timer. Only when the step
    /// changed the rest: a set, "Start now", a corrected time.
    public var rest: RestTimerState?
    /// Whether the exercise went back to its place behind the ones it had moved ahead of.
    public var movedBack = false
    /// Whether the timer goes back to ``rest`` at all.
    public var changesRest: Bool { [.logged, .restEnded, .timed].contains(step.kind) }
}

extension WorkoutEditor {
    /// Marks a set done (``markSetDone(_:in:now:previousCompletion:)``), opens its question and keeps the step. A set that
    /// is done already changes nothing. The first set of an exercise moves it ahead of the ones that were skipped
    /// (``WorkoutUndoStep/move`` of the step says so); in the usual order nothing moves.
    ///
    /// The log also follows the rests (WorkoutRests.swift): the order of logging, two exercises that take turns, and whether
    /// the set was probably done earlier.
    /// - Parameters:
    ///   - rest: The rest timer as it is before the tap.
    ///   - isBodyweight: The exercise needs no weight: a blank weight is saved as a known 0.
    ///   - reps: The repetitions that were done; `nil`: as many as the set holds. They are written in the same step, so one
    ///     Undo opens the set again with its plan. The sets after it keep theirs.
    ///
    /// An answer that the open set still has from before it was reopened goes: it was for other repetitions.
    public static func logSet(
        _ setID: UUID, in logged: LoggedWorkout, rest: RestTimerState?, isBodyweight: Bool = false, reps: Int? = nil, now: Date
    ) -> (logged: LoggedWorkout, restDecision: RestDecision) {
        let entered = updateSet(setID, in: logged.workout, now: now) { set in
            guard !set.isDone else { return }
            if isBodyweight, set.weightKg == nil { set.weightKg = 0 }
            if let reps { set.reps = max(reps, 0) }
            // "Not done" keeps the answer for its Undo. Nobody has answered for the set that is done now.
            set.rir = nil
        }
        let completion = markSetDone(setID, in: entered, now: now)
        guard completion.workout != logged.workout else { return (logged, .noRest) }
        var log = logged.log
        var step = WorkoutUndoStep(kind: .logged, setID: setID, in: logged.workout, questionSetID: log.questionSetID, rest: rest)
        step?.move = moveAhead(withSet: setID, in: logged.workout)
        step?.turns = log.rests.turns
        log.push(step)
        log.questionSetID = completion.workout.set(setID)?.isAskedAbout == true ? setID : nil
        let workout = step?.move.map { reorderExercises(in: completion.workout, order: $0.after, now: now) } ?? completion.workout
        log.noteOrder(from: logged.workout, to: workout)
        var result = LoggedWorkout(workout: workout, log: log)
        result.noteLogged(setID, before: logged, now: now)
        // The rest that was chosen for this set beforehand.
        let seconds = result.restLength(afterSet: setID).map { RestDecision.start(seconds: Int($0.rounded())) }
        return (result, seconds ?? completion.restDecision)
    }

    /// Where the exercise of `setID` goes when this set is about to be logged; `nil`: it stays.
    /// - Parameter workout: The workout before the set is done.
    private static func moveAhead(withSet setID: UUID, in workout: WorkoutRecord) -> ExerciseMove? {
        let entries = workout.orderedExercises
        guard !workout.isDone, let position = entries.firstIndex(where: { $0.sets.contains { $0.id == setID } }) else { return nil }
        func hasStarted(_ entry: WorkoutExerciseRecord) -> Bool {
            RestTimerRules.supersetMembers(of: entry.id, in: workout).contains { !$0.doneSets.isEmpty }
        }
        guard !hasStarted(entries[position]) else { return nil }
        let moved = RestTimerRules.supersetMembers(of: entries[position].id, in: workout).map(\.id)
        let inFront = entries[..<position].filter { !moved.contains($0.id) }
        let lastStarted = inFront.last(where: hasStarted)?.id
        guard let nearest = inFront.last, nearest.id != lastStarted else { return nil }
        let before = entries.map(\.id)
        var after = before.filter { !moved.contains($0) }
        after.insert(contentsOf: moved, at: lastStarted.flatMap(after.firstIndex).map { $0 + 1 } ?? 0)
        return ExerciseMove(movedIDs: moved, before: before, after: after)
    }

    /// Answers the open question, or closes it without an answer (`nil`). Without an open question nothing changes.
    /// - Parameter rir: How many more reps were possible; 4 means 4 or more.
    public static func answerQuestion(_ rir: Double?, in logged: LoggedWorkout, rest: RestTimerState?, now: Date) -> LoggedWorkout {
        guard let set = logged.log.question(in: logged.workout) else {
            var result = logged
            result.log.questionSetID = nil
            return result
        }
        var result = logged
        result.log.push(WorkoutUndoStep(
            kind: rir == nil ? .skipped : .answered, setID: set.id, in: logged.workout, questionSetID: set.id, rest: rest
        ))
        result.log.questionSetID = nil
        if let rir {
            result.workout = updateSet(set.id, in: logged.workout, now: now) { $0.rir = rir }
        }
        return result
    }

    /// "Save" in "change a set": all fields at once, as one step. The question closes when this set was asked about and has
    /// an answer now.
    public static func changeLoggedSet(
        _ setID: UUID, in logged: LoggedWorkout, rest: RestTimerState?, now: Date, _ edit: (inout SetRecord) -> Void
    ) -> LoggedWorkout {
        step(.changed, setID, in: logged, rest: rest) { updateSet(setID, in: $0, now: now, edit) }
    }

    /// "Not done" in "change a set": the set is open again with its numbers.
    public static func reopenSet(_ setID: UUID, in logged: LoggedWorkout, rest: RestTimerState?, now: Date) -> LoggedWorkout {
        step(.reopened, setID, in: logged, rest: rest) { markSetUndone(setID, in: $0, now: now) }
    }

    /// "Delete" in "change a set".
    public static func deleteSet(_ setID: UUID, in logged: LoggedWorkout, rest: RestTimerState?, now: Date) -> LoggedWorkout {
        step(.deleted, setID, in: logged, rest: rest) { removeSet(setID, in: $0, now: now) }
    }

    /// Takes the newest step back: an answer first (the question returns), then the set itself (open again, with the
    /// question that was open before it, and its exercise at the place it had).
    /// - Returns: `nil` when there is nothing to take back.
    public static func undoLastStep(in logged: LoggedWorkout, now: Date) -> (logged: LoggedWorkout, undone: WorkoutUndone)? {
        var result = logged
        guard let step = result.log.popStep(for: logged.workout, now: now) else { return nil }
        let before = step.set
        switch step.kind {
        case .deleted:
            result.workout = restoreSet(before, from: step.entry, in: logged.workout, now: now)
        case .restEnded:
            result = result.restoringRest(afterSet: before.id)
        case .timed:
            result.restoreTime(of: step, now: now)
        case .logged, .answered, .skipped, .changed, .reopened:
            if step.kind == .logged { result.takeBack(step) }
            result.workout = updateSet(before.id, in: logged.workout, now: now) { set in
                set.rir = before.rir
                // An answer changed only the answer. Everything else brings back the set as it was.
                guard step.kind != .answered, step.kind != .skipped else { return }
                set.type = before.type
                set.weightKg = before.weightKg
                set.reps = before.reps
                set.completedAt = before.completedAt
            }
        }
        for follower in step.followers {
            result.workout = updateSet(follower.id, in: result.workout, now: now) { set in
                if !set.isDone { set.weightKg = follower.weightKg }
            }
        }
        result.log.questionSetID = step.questionSetID
        var undone = WorkoutUndone(step: step, rest: step.rest)
        if let order = step.move?.orderBefore(in: result.workout.orderedExercises.map(\.id)) {
            result.workout = reorderExercises(in: result.workout, order: order, now: now)
            undone.movedBack = true
        }
        return (result, undone)
    }

    private static func step(
        _ kind: WorkoutUndoStep.Kind, _ setID: UUID, in logged: LoggedWorkout, rest: RestTimerState?, _ change: (WorkoutRecord) -> WorkoutRecord
    ) -> LoggedWorkout {
        let workout = change(logged.workout)
        guard workout != logged.workout else { return logged }
        var log = logged.log
        log.push(WorkoutUndoStep(kind: kind, setID: setID, in: logged.workout, questionSetID: log.questionSetID, rest: rest))
        let isOpen = workout.set(setID).map { $0.isDone && $0.isAskedAbout && $0.rir == nil } ?? false
        if log.questionSetID == setID {
            if !isOpen { log.questionSetID = nil }
        } else if isOpen, log.questionSetID == nil, log.rests.order.last == setID, logged.workout.set(setID)?.isAskedAbout == false {
            // The newest set was none that is asked about, 0 reps by mistake, and is one now.
            log.questionSetID = setID
        }
        return LoggedWorkout(workout: workout, log: log)
    }
}

/// A done set that has no answer to "How many more reps could you do?".
public struct UnansweredSet: Hashable, Sendable, Identifiable {
    /// The exercise entry it belongs to.
    public var workoutExerciseID: UUID
    public var exerciseID: UUID
    /// Its number among the sets that are not warm-ups, from 1.
    public var number: Int
    public var set: SetRecord

    public var id: UUID { self.set.id }
}

extension SetRecord {
    /// Whether "How many more could you do?" makes sense for this set: not for a warm-up, not for a set to failure, which says
    /// it already, and not when not a single rep was done.
    public var isAskedAbout: Bool { type != .warmup && type != .failure && reps != 0 }
}

extension WorkoutExerciseRecord {
    /// The done sets without an answer, in order; only those that are asked about (``SetRecord/isAskedAbout``).
    public var unansweredSets: [UnansweredSet] {
        orderedSets.filter { $0.type != .warmup }.enumerated().compactMap { index, set in
            guard set.isDone, set.rir == nil, set.isAskedAbout else { return nil }
            return UnansweredSet(workoutExerciseID: id, exerciseID: exerciseID, number: index + 1, set: set)
        }
    }
}

extension WorkoutRecord {
    /// The set with this ``SetRecord/id``, done or not.
    public func set(_ setID: UUID) -> SetRecord? { exercises.lazy.flatMap(\.sets).first { $0.id == setID } }

    /// The done sets without an answer, exercise by exercise: they hold the weight back next time, so the finish screen
    /// offers them.
    public var unansweredSets: [UnansweredSet] { orderedExercises.flatMap(\.unansweredSets) }
}
