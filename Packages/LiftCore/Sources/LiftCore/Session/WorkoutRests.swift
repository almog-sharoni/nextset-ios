import Foundation

// Session: every exercise has its own rest (docs/DECISIONS.md, D-540 to D-542).
//
// A rest is not a stored countdown. It follows from the workout itself: it starts when the last logged set of its
// exercise was completed (``SetRecord/completedAt``) and lasts the rest time of the exercise. So logging one exercise
// cannot touch the rest of another one, a corrected time moves the rest with it, Undo brings back the rest before, and
// nothing has to be saved for it: a restart, a reboot and a workout from an older version all give the same rest.
//
// Saved with the open workout (``WorkoutLog/rests``) is only what does not follow from the sets:
// - the order in which the sets were logged. The clock can be changed, and two sets can have the same time;
// - what was changed about a rest by hand (``RestAdjustment``);
// - the two exercises that take turns today (``TurnTaking``);
// - whether the newest set was probably done earlier than it was logged (``LateLog``).
//
// The exercises of a superset share one rest, as before (RestTimerRules.swift).

/// What was changed about the rest after one set by hand.
public struct RestAdjustment: Codable, Hashable, Sendable {
    /// The length in seconds from the end of the set, instead of the rest time of the exercise.
    public var seconds: TimeInterval?
    /// The rest was over and got more time at this moment: the countdown is shown from here.
    public var restartedAt: Date?
    /// The rest was ended by hand at this moment. Nothing sounds for such a rest.
    public var endedAt: Date?

    public init(seconds: TimeInterval? = nil, restartedAt: Date? = nil, endedAt: Date? = nil) {
        self.seconds = seconds
        self.restartedAt = restartedAt
        self.endedAt = endedAt
    }

    var isEmpty: Bool { self == RestAdjustment() }
}

/// Two exercises that take turns, one set each, because they were logged that way: A, B, A. Only for this workout; the
/// plan knows nothing of it. Each keeps its own rest.
public struct TurnTaking: Codable, Hashable, Sendable {
    /// The exercise that was logged twice, then the one between (``WorkoutExerciseRecord/id``).
    public var firstID: UUID
    public var secondID: UUID
    /// The set that made it so. Undo of this set takes it back.
    public var causedBy: UUID

    public init(firstID: UUID, secondID: UUID, causedBy: UUID) {
        self.firstID = firstID
        self.secondID = secondID
        self.causedBy = causedBy
    }

    /// The other one of the two; `nil` for any other exercise.
    public func partner(of entryID: UUID) -> UUID? {
        entryID == firstID ? secondID : entryID == secondID ? firstID : nil
    }

    var pair: Set<UUID> { [firstID, secondID] }
}

/// What is saved about the rests of the open workout; see the top of this file.
public struct WorkoutRests: Codable, Hashable, Sendable {
    /// The newest logged set, as long as its time can be corrected.
    struct Newest: Codable, Hashable, Sendable {
        var setID: UUID
        /// The moment it was logged: ``SetRecord/completedAt`` before any correction.
        var loggedAt: Date
        /// What was chosen for its rest before it was logged.
        var planned: RestAdjustment?
        /// The rest of the set before goes on (``LateLog/Choice/keepRest``).
        var keepsRest = false
    }

    /// The logged sets in the order in which they were logged.
    var order: [UUID] = []
    /// By ``SetRecord/id``. A set that is not logged yet can have one: the rest it will start.
    var adjustments: [UUID: RestAdjustment] = [:]
    var newest: Newest?
    var turns: TurnTaking?
    /// Pairs that were told to stop: they do not start again in this workout.
    var stoppedPairs: [Set<UUID>] = []
    var lateLog: LateLog?
    /// The kinds of ``LateLog`` that were shown once and not used: not shown again in this workout.
    var ignoredReasons: Set<LateLog.Reason> = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case order, adjustments, newest, turns, stoppedPairs, lateLog, ignoredReasons
    }

    /// Every part is optional: one that is missing or cannot be read is left out, so nothing of this can stand in the way
    /// of the workout.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys) -> T? { (try? container.decodeIfPresent(T.self, forKey: key)) ?? nil }
        order = read(.order) ?? []
        adjustments = read(.adjustments) ?? [:]
        newest = read(.newest)
        turns = read(.turns)
        stoppedPairs = read(.stoppedPairs) ?? []
        lateLog = read(.lateLog)
        ignoredReasons = read(.ignoredReasons) ?? []
    }

    mutating func setAdjustment(_ adjustment: RestAdjustment?, of setID: UUID) {
        adjustments[setID] = adjustment.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The set was taken back: its rest, its corrections and what it was asked are gone.
    mutating func forget(_ setID: UUID) {
        order.removeAll { $0 == setID }
        setAdjustment(newest?.setID == setID ? newest?.planned : nil, of: setID)
        if newest?.setID == setID { newest = nil }
        if lateLog?.setID == setID { lateLog = nil }
    }
}

/// The set that is waiting because its rest has been over for a while and nothing was logged.
public struct WaitingSet: Hashable, Sendable {
    public var next: UpcomingSet
    /// Since when it could have been done: the end of the rest.
    public var since: Date
}

/// Limits of a rest that is chosen in the workout.
public enum RestLimits {
    /// 15 seconds to 10 minutes.
    public static let seconds = 15...600
    /// One tap of plus or minus.
    public static let step = 15

    public static func clamped(_ value: Int) -> Int { min(max(value, seconds.lowerBound), seconds.upperBound) }
}

// MARK: - Reading

extension LoggedWorkout {
    /// A rest has been over for this long before its set counts as waiting: about the time to walk back and do it.
    public static let waitingAfter: TimeInterval = 60
    /// The clock may run this far behind the time of a set. A set further in the future was logged before the clock was set
    /// back: how much of its rest has passed is not known, so it is over.
    public static let clockTolerance: TimeInterval = 5

    /// The rest of an exercise at `now`: running, over or ended by hand; `nil` when none was started. The exercises of a
    /// superset share the rest of their round.
    /// - Parameter name: The name of an exercise, for the Lock Screen.
    public func rest(
        of entryID: UUID, now: Date, name: (WorkoutExerciseRecord) -> String = { _ in "" }
    ) -> RestTimerState? {
        guard workout.isOpen, let last = newestSet(in: RestTimerRules.supersetMembers(of: entryID, in: workout)),
              let done = last.set.completedAt, done.timeIntervalSince(now) <= Self.clockTolerance,
              let seconds = restLength(afterSet: last.set.id)
        else { return nil }
        let adjustment = log.rests.adjustments[last.set.id]
        var rest = RestTimerState(
            startDate: max(done, adjustment?.restartedAt ?? done), endDate: done.addingTimeInterval(seconds), exerciseName: name(last.entry),
            exerciseID: last.entry.exerciseID, workoutID: workout.id, workoutExerciseID: last.entry.id, setID: last.set.id
        )
        if let ended = adjustment?.endedAt, ended <= rest.endDate {
            rest.endDate = ended
            rest.startDate = min(rest.startDate, ended)
            rest.wasSkipped = true
        }
        return rest
    }

    /// The seconds of rest after a set, done or not: what was chosen for it, else the rest time of the exercise (of the
    /// superset). `nil`: that set starts no rest.
    public func restLength(afterSet setID: UUID) -> TimeInterval? {
        let chosen = log.rests.adjustments[setID]?.seconds
        switch RestTimerRules.decision(afterCompletingSet: setID, in: workout) {
        case .continueSuperset: return nil
        case .start(let seconds): return chosen ?? TimeInterval(seconds)
        case .noRest: return chosen.flatMap { $0 > 0 ? $0 : nil }
        }
    }

    /// The one rest that has the notification, the sound and the Live Activity: the rest the person waits for.
    ///
    /// 1. The rest of the exercise `entryID` (on screen, or next after a set): what the screen shows is what will sound.
    /// 2. `entryID` was not in play yet and the exercise that was just logged is finished: the rest after its last set.
    /// 3. Otherwise what was shown before goes on, unless it belongs to `entryID`, its superset or its partner: with those,
    ///    nothing is left to wait for.
    /// - Parameters:
    ///   - loggedSetID: The set that was logged just now, if any.
    ///   - current: What is shown now.
    /// - Returns: A running rest, or `nil`: nothing has to be waited for.
    public func restToShow(
        on entryID: UUID, afterLogging loggedSetID: UUID? = nil, instead current: RestTimerState?, now: Date,
        name: (WorkoutExerciseRecord) -> String = { _ in "" }
    ) -> RestTimerState? {
        guard workout.isOpen, workout.exercises.contains(where: { !$0.notDoneSets.isEmpty }) else { return nil }
        func running(_ id: UUID) -> RestTimerState? {
            rest(of: id, now: now, name: name).flatMap { $0.isRunning(at: now) && !$0.wasSkipped ? $0 : nil }
        }
        if let own = running(entryID) { return own }
        let related = Set(RestTimerRules.supersetMembers(of: entryID, in: workout).map(\.id) + [entryID])
            .union(log.rests.turns?.partner(of: entryID).map { [$0] } ?? [])
        if let logged = loggedSetID.flatMap(entry(ofSet:)), !related.contains(logged.id), logged.notDoneSets.isEmpty,
           let rest = running(logged.id) {
            return rest
        }
        guard let setID = current?.setID, current?.workoutID == workout.id, let shown = entry(ofSet: setID),
              !related.contains(shown.id), let rest = running(shown.id), rest.setID == setID
        else { return nil }
        return rest
    }

    /// The set that comes after the rest of `rest`: for the Lock Screen. In a superset it is the next one of the round, not
    /// the next one of the same exercise.
    public func upcomingSet(after rest: RestTimerState) -> UpcomingSet? {
        guard let entryID = rest.workoutExerciseID, let entry = workout.exercises.first(where: { $0.id == entryID }) else {
            return workout.orderedExercises.lazy.compactMap(UpcomingSet.init).first
        }
        let isSuperset = RestTimerRules.supersetMembers(of: entryID, in: workout).count > 1
        // Outside a superset the rest belongs to the exercise that goes on with it.
        if !isSuperset, let own = UpcomingSet(entry) { return own }
        return upcomingSet(afterLoggingIn: entry, set: entry.sets.first { $0.id == rest.setID })
    }

    /// The set that is next in the workout as it was logged so far; `nil` when everything is done.
    public var upcomingSet: UpcomingSet? {
        guard let last = newestSet(in: workout.exercises) else {
            return workout.orderedExercises.lazy.compactMap(UpcomingSet.init).first
        }
        return upcomingSet(afterLoggingIn: last.entry, set: last.set)
    }

    /// The set that waits: its rest has been over for ``waitingAfter`` and nothing was logged since. `nil` before the first
    /// set, while a rest runs and when everything is done.
    public func waitingSet(now: Date) -> WaitingSet? {
        guard workout.isOpen, let last = newestSet(in: workout.exercises), let done = last.set.completedAt, let next = upcomingSet else { return nil }
        // As in ``restToShow(on:afterLogging:instead:now:name:)``: the rest of the exercise that is next, and the one after the
        // last set of a finished exercise.
        let isPair = log.rests.turns?.partner(of: next.workoutExerciseID) == last.entry.id
        let ids = [next.workoutExerciseID] + (last.entry.notDoneSets.isEmpty && !isPair ? [last.entry.id] : [])
        let since = (ids.compactMap { rest(of: $0, now: now)?.endDate } + [done]).max() ?? done
        return now.timeIntervalSince(since) >= Self.waitingAfter ? WaitingSet(next: next, since: since) : nil
    }

    /// The two exercises that take turns, while both have a set to do.
    public var turns: TurnTaking? {
        guard let turns = log.rests.turns, turns.pair.allSatisfy({ id in
            workout.exercises.first { $0.id == id }?.notDoneSets.isEmpty == false
        }) else { return nil }
        return turns
    }

    /// The set that was logged last, in any exercise; `nil` before the first one. By the order of logging, so a corrected time
    /// changes nothing.
    public var lastLoggedSet: SetRecord? { newestSet(in: workout.exercises)?.set }

    // MARK: Internals

    func entry(ofSet setID: UUID) -> WorkoutExerciseRecord? {
        workout.exercises.first { $0.sets.contains { $0.id == setID } }
    }

    /// The set that was logged last among these exercises: by the order of logging. Sets that were logged by an older version
    /// are not in it: they come before, by their time.
    func newestSet(in entries: [WorkoutExerciseRecord]) -> (entry: WorkoutExerciseRecord, set: SetRecord)? {
        let done = entries.flatMap { entry in entry.doneSets.map { (entry: entry, set: $0) } }
        // From the end of the order of logging: it is short to look back to one of these, and the screen asks often.
        let byID = Dictionary(done.map { ($0.set.id, $0) }, uniquingKeysWith: { first, _ in first })
        if let id = log.rests.order.last(where: { byID[$0] != nil }) { return byID[id] }
        return done.max { left, right in
            let a = left.set.completedAt ?? .distantPast, b = right.set.completedAt ?? .distantPast
            return a == b ? left.set.order < right.set.order : a < b
        }
    }

    private func upcomingSet(afterLoggingIn entry: WorkoutExerciseRecord, set: SetRecord?) -> UpcomingSet? {
        let decision = set.map { RestTimerRules.decision(afterCompletingSet: $0.id, in: workout) } ?? .noRest
        let next = WorkoutNext.exercise(
            afterLoggingIn: entry.id, wasWarmup: set?.type == .warmup, decision: decision, workout: workout, turns: turns
        ) ?? entry.id
        return workout.exercises.first { $0.id == next }.flatMap(UpcomingSet.init)
    }
}
