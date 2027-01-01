import Foundation

// Session: changing the rests of the open workout. Everything returns the workout with its log; nothing here can take a
// logged set away.

extension LoggedWorkout {
    /// What follows from a set that was logged just now: its place in the order of logging, whether two exercises take turns,
    /// and whether it was probably done earlier.
    mutating func noteLogged(_ setID: UUID, before: LoggedWorkout, now: Date) {
        if let unused = log.rests.lateLog { log.rests.ignoredReasons.insert(unused.reason) }
        log.rests.order.removeAll { $0 == setID }
        log.rests.order.append(setID)
        let planned = log.rests.adjustments[setID]
        log.rests.newest = WorkoutRests.Newest(setID: setID, loggedAt: now, planned: planned)
        // A chosen length counts from the end of the set. Nothing else can be known before.
        log.rests.setAdjustment(planned?.seconds.map { RestAdjustment(seconds: $0) }, of: setID)
        noteTurns(setID)
        log.rests.lateLog = lateLog(ofSet: setID, before: before, now: now)
    }

    /// A, B, A: from here on the two take turns. Warm-ups do not count, exercises of a superset have their own order, and
    /// there must be something left to do in B. A set of a third exercise, or two in a row of the same one, ends it.
    private mutating func noteTurns(_ setID: UUID) {
        guard let entry = entry(ofSet: setID), entry.sets.first(where: { $0.id == setID })?.type != .warmup else { return }
        // The last three, looked for from the end: each look goes through all sets of the workout.
        var last: [WorkoutExerciseRecord] = []
        for id in log.rests.order.reversed() where last.count < 3 {
            guard let owner = self.entry(ofSet: id), let set = owner.sets.first(where: { $0.id == id }), set.isDone, set.type != .warmup
            else { continue }
            last.insert(owner, at: 0)
        }
        let ids = last.map(\.id)
        if let turns = log.rests.turns, turns.partner(of: entry.id) == nil || (ids.count > 1 && ids[ids.count - 2] == entry.id) {
            log.rests.turns = nil
        }
        guard log.rests.turns == nil, ids.count == 3, ids[0] == ids[2], ids[1] != ids[0], !last[1].notDoneSets.isEmpty,
              last.allSatisfy({ RestTimerRules.supersetMembers(of: $0.id, in: workout).count == 1 }),
              !log.rests.stoppedPairs.contains(Set(ids))
        else { return }
        log.rests.turns = TurnTaking(firstID: ids[0], secondID: ids[1], causedBy: setID)
    }

    /// The rest after a set as if it had not been ended by hand.
    func restoringRest(afterSet setID: UUID) -> LoggedWorkout {
        guard var adjustment = log.rests.adjustments[setID] else { return self }
        adjustment.endedAt = nil
        var result = self
        result.log.rests.setAdjustment(adjustment, of: setID)
        return result
    }

    /// Undo of a corrected time: the time of the set and its rest as they were.
    mutating func restoreTime(of step: WorkoutUndoStep, now: Date) {
        guard let time = step.set.completedAt, let timing = step.timing else { return }
        workout = WorkoutEditor.updateSet(step.setID, in: workout, now: now) { $0.completedAt = time }
        log.moveCompletion(ofSet: step.setID, to: time)
        log.rests.setAdjustment(timing.adjustment, of: step.setID)
        if log.rests.newest?.setID == step.setID {
            log.rests.newest?.keepsRest = timing.keepsRest
            log.rests.lateLog = timing.lateLog
        }
    }

    /// Undo of a logged set.
    mutating func takeBack(_ step: WorkoutUndoStep) {
        log.rests.forget(step.setID)
        log.rests.turns = step.turns.flatMap { log.rests.stoppedPairs.contains($0.pair) ? nil : $0 }
    }
}

extension WorkoutEditor {
    // MARK: Done earlier than logged

    /// Takes a choice of ``LateLog``: corrects the time of the set, and with it the rest. Nothing changes when the choice is not
    /// (or no longer) offered. One step for Undo.
    /// - Parameter rest: The rest timer as it is before the tap.
    public static func setEnded(_ choice: LateLog.Choice, in logged: LoggedWorkout, rest: RestTimerState? = nil, now: Date) -> LoggedWorkout {
        guard let late = logged.log.rests.lateLog, let option = late.options.first(where: { $0.choice == choice }) else { return logged }
        return setEnded(at: option.completedAt, keepsRest: choice == .keepRest, in: logged, rest: rest, now: now)
    }

    /// "Set ended: now, 1, 2, 3 min ago" for the newest set. 0 is the moment it was logged. Never before the set before of the
    /// same exercise and never in the future. One step for Undo.
    public static func setEnded(minutesAgo minutes: Int, in logged: LoggedWorkout, rest: RestTimerState? = nil, now: Date) -> LoggedWorkout {
        guard let newest = logged.log.rests.newest else { return logged }
        let time = minutes > 0 ? now.addingTimeInterval(-60 * TimeInterval(minutes)) : newest.loggedAt
        return setEnded(at: time, keepsRest: false, in: logged, rest: rest, now: now)
    }

    private static func setEnded(
        at time: Date, keepsRest: Bool, in logged: LoggedWorkout, rest: RestTimerState?, now: Date
    ) -> LoggedWorkout {
        guard let newest = logged.log.rests.newest, let earliest = logged.earliestEnd(ofSet: newest.setID), let entry = logged.entry(ofSet: newest.setID),
              entry.sets.contains(where: { $0.id == newest.setID && $0.isDone }), earliest <= max(newest.loggedAt, now)
        else { return logged }
        // The clock may have been set back since the set was logged: that moment is the latest one then.
        let time = max(min(time, max(newest.loggedAt, now)), earliest)
        var result = logged
        result.log.rests.lateLog = nil
        if keepsRest {
            // The rest after the set before goes on as it was, also when it had just been ended by hand.
            let before = entry.doneSets.filter { $0.id != newest.setID && $0.completedAt == time }.last
            let kept = before.flatMap { logged.log.rests.adjustments[$0.id] }
            let seconds = before.flatMap { logged.restLength(afterSet: $0.id) }
            result.log.rests.setAdjustment(RestAdjustment(seconds: seconds, restartedAt: kept?.restartedAt), of: newest.setID)
        } else {
            let own = newest.keepsRest ? newest.planned?.seconds : logged.log.rests.adjustments[newest.setID]?.seconds
            result.log.rests.setAdjustment(RestAdjustment(seconds: own), of: newest.setID)
        }
        result.log.rests.newest?.keepsRest = keepsRest
        guard let index = result.workout.exercises.firstIndex(where: { $0.id == entry.id }),
              let position = result.workout.exercises[index].sets.firstIndex(where: { $0.id == newest.setID })
        else { return logged }
        if result.workout.exercises[index].sets[position].completedAt != time {
            result.workout.exercises[index].sets[position].completedAt = time
            result.workout.exercises[index].sets[position].updatedAt = now
            result.log.moveCompletion(ofSet: newest.setID, to: time)
        }
        // "Just now", and it was: only the offer goes.
        guard result.workout != logged.workout || result.log.rests.adjustments != logged.log.rests.adjustments else { return result }
        var step = WorkoutUndoStep(kind: .timed, setID: newest.setID, in: logged.workout, questionSetID: logged.log.questionSetID, rest: rest)
        step?.timing = WorkoutUndoStep.Timing(
            adjustment: logged.log.rests.adjustments[newest.setID], keepsRest: newest.keepsRest, lateLog: logged.log.rests.lateLog
        )
        result.log.push(step)
        return result
    }

    // MARK: Start now

    /// "Start now": ends the rest after a set by hand, silently. Nothing changes when this rest does not run. One step for
    /// Undo: the rest is then where it would be without it.
    public static func endRest(afterSet setID: UUID, in logged: LoggedWorkout, now: Date) -> LoggedWorkout {
        guard let entry = logged.entry(ofSet: setID), let rest = logged.rest(of: entry.id, now: now), rest.setID == setID, rest.isRunning(at: now)
        else { return logged }
        var adjustment = logged.log.rests.adjustments[setID] ?? RestAdjustment()
        adjustment.endedAt = now
        var result = logged
        result.log.rests.setAdjustment(adjustment, of: setID)
        result.log.push(WorkoutUndoStep(kind: .restEnded, setID: setID, in: logged.workout, questionSetID: logged.log.questionSetID, rest: rest))
        return result
    }

    // MARK: Taking turns

    /// "Stop": the two exercises are done one after the other again, and do not start taking turns again in this workout.
    public static func stopTakingTurns(in logged: LoggedWorkout) -> LoggedWorkout {
        guard let turns = logged.log.rests.turns else { return logged }
        var result = logged
        result.log.rests.turns = nil
        result.log.rests.stoppedPairs.append(turns.pair)
        return result
    }

    // MARK: The length of a rest

    /// The rest after a set lasts `seconds` from the end of that set: only this one. For a set that is not done yet: the rest
    /// it will start. A running rest changes at once; when that much time has passed already it is over, as if it had been
    /// ended by hand. A longer time lets it run again.
    /// - Parameter seconds: Held within ``RestLimits/seconds``.
    public static func setRest(_ seconds: Int, afterSet setID: UUID, in logged: LoggedWorkout, now: Date) -> LoggedWorkout {
        guard let set = logged.entry(ofSet: setID)?.sets.first(where: { $0.id == setID }) else { return logged }
        let length = TimeInterval(RestLimits.clamped(seconds))
        var adjustment = RestAdjustment(seconds: length)
        if let end = set.completedAt?.addingTimeInterval(length), end <= now { adjustment.endedAt = end }
        var result = logged
        result.log.rests.setAdjustment(adjustment, of: setID)
        return result
    }

    /// The length after one or more taps of plus or minus. A rest that is longer than the longest choice is not cut by plus.
    public static func restLength(afterSet setID: UUID, changedBy seconds: Int, in logged: LoggedWorkout) -> Int? {
        guard let length = logged.restLength(afterSet: setID).map({ Int($0.rounded()) }) else { return nil }
        let new = RestLimits.clamped(length + seconds)
        return seconds > 0 ? max(new, length) : min(new, length)
    }

    /// The same for good: the rest time of this exercise for all sets of today. Of a superset, whose exercises share the longest
    /// rest, also of the ones that would keep it longer.
    /// - Returns: The workout, and the exercises (``ExerciseRecord/id``) whose rest time changed: the library and the plans
    ///   get it too (`WorkoutStore.setRestForGood`).
    public static func setRestForGood(
        _ seconds: Int, afterSet setID: UUID, in logged: LoggedWorkout, now: Date
    ) -> (logged: LoggedWorkout, exerciseIDs: Set<UUID>) {
        guard let entry = logged.entry(ofSet: setID) else { return (logged, []) }
        let length = RestLimits.clamped(seconds)
        let longer = RestTimerRules.supersetMembers(of: entry.id, in: logged.workout).filter { $0.restSeconds > length }
        let ids = Set(longer.map(\.exerciseID) + [entry.exerciseID])
        var result = setRest(length, afterSet: setID, in: logged, now: now)
        for other in logged.workout.exercises where ids.contains(other.exerciseID) {
            result.workout = updateExercise(other.id, in: result.workout, now: now) { $0.restSeconds = length }
            // What was chosen only for a later set gives way.
            for set in other.notDoneSets { result.log.rests.setAdjustment(nil, of: set.id) }
        }
        return (result, ids)
    }

    /// Undo of ``setRestForGood(_:afterSet:in:now:)``: the rest times and the choices of `old` for these exercises. What was
    /// logged since stays.
    public static func undoRestForGood(
        of exerciseIDs: Set<UUID>, from old: LoggedWorkout, in logged: LoggedWorkout, now: Date
    ) -> LoggedWorkout {
        var result = logged
        for before in old.workout.exercises where exerciseIDs.contains(before.exerciseID) {
            guard let entry = logged.workout.exercises.first(where: { $0.id == before.id }) else { continue }
            result.workout = updateExercise(before.id, in: result.workout, now: now) { $0.restSeconds = before.restSeconds }
            for set in before.sets where entry.sets.first(where: { $0.id == set.id })?.isDone == set.isDone {
                result.log.rests.setAdjustment(old.log.rests.adjustments[set.id], of: set.id)
            }
        }
        return result
    }

    /// Takes over what a button did with the rest that is shown ("+30 s", "Skip", also on the Lock Screen).
    /// - Parameter rest: The rest after the button. Nothing changes when it belongs to no done set of this workout.
    public static func keepRest(_ rest: RestTimerState, in logged: LoggedWorkout) -> LoggedWorkout {
        guard let setID = rest.setID, rest.workoutID == logged.workout.id,
              let done = logged.entry(ofSet: setID)?.sets.first(where: { $0.id == setID })?.completedAt
        else { return logged }
        var adjustment = logged.log.rests.adjustments[setID] ?? RestAdjustment()
        if rest.wasSkipped {
            adjustment.endedAt = rest.endDate
        } else {
            let seconds = rest.endDate.timeIntervalSince(done)
            if seconds != logged.restLength(afterSet: setID) { adjustment.seconds = max(0, seconds) }
            adjustment.restartedAt = rest.startDate > done ? rest.startDate : nil
            adjustment.endedAt = nil
        }
        var result = logged
        result.log.rests.setAdjustment(adjustment, of: setID)
        return result
    }
}
