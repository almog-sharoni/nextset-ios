import Foundation

// MARK: - ExerciseSession

/// One exercise in one finished workout: the sets that were done, with the workout they belong to.
///
/// A session exists only for a workout whose status is ``WorkoutStatus/done`` and in which the
/// exercise has at least one set marked done. When the exercise appears more than once in the same
/// workout, the occurrences are merged into one session: the sets of all occurrences in workout
/// order, and the targets (`plannedSets`, rep range, step), machine and notes of the first
/// occurrence (machine: the first that has one; notes: all non-empty notes, one per line).
public struct ExerciseSession: Hashable, Sendable, Identifiable {
    /// The exercise.
    public let exerciseID: UUID
    /// The workout the session is part of.
    public let workoutID: UUID
    /// The plan day the workout was started from, or `nil` for a workout outside the plan.
    public let planDayID: UUID?
    /// The workout's name.
    public let workoutName: String
    /// The workout's colour as a hex string.
    public let colorHex: String
    /// When the workout was started. Sessions are ordered by this instant.
    public let date: Date
    /// `true` when the workout fell in a planned lighter week.
    public let isDeload: Bool
    /// `true` when "not feeling well" was on for the workout.
    public let notFeelingWell: Bool
    /// The number of working sets that were planned in that workout.
    public let plannedSets: Int
    /// Bottom of the rep range that applied in that workout.
    public let repMin: Int
    /// Top of the rep range that applied in that workout.
    public let repMax: Int
    /// The weight step in kg that applied in that workout.
    public let stepKg: Double
    /// The machine or seat setting noted for the exercise, if any.
    public let machine: String?
    /// The notes written for the exercise in that workout.
    public let notes: String
    /// The sets marked done, of every type, in the order they were logged.
    public let sets: [SetRecord]

    /// Creates a session. Normally sessions come from ``History/sessions(of:in:before:)``.
    public init(
        exerciseID: UUID,
        workoutID: UUID,
        planDayID: UUID? = nil,
        workoutName: String = "",
        colorHex: String = "",
        date: Date,
        isDeload: Bool = false,
        notFeelingWell: Bool = false,
        plannedSets: Int,
        repMin: Int,
        repMax: Int,
        stepKg: Double,
        machine: String? = nil,
        notes: String = "",
        sets: [SetRecord]
    ) {
        self.exerciseID = exerciseID
        self.workoutID = workoutID
        self.planDayID = planDayID
        self.workoutName = workoutName
        self.colorHex = colorHex
        self.date = date
        self.isDeload = isDeload
        self.notFeelingWell = notFeelingWell
        self.plannedSets = plannedSets
        self.repMin = repMin
        self.repMax = repMax
        self.stepKg = stepKg
        self.machine = machine
        self.notes = notes
        self.sets = sets.filter(\.isDone)
    }

    /// The session's identity: the id of its workout (an exercise has one session per workout).
    public var id: UUID { workoutID }

    /// The done sets of type ``SetType/working``: the only sets that count towards progression.
    public var workingSets: [SetRecord] { sets.filter { $0.type.countsTowardsProgression } }

    /// The done sets that enter the statistics (top weight, estimated one-rep max, records): type
    /// working, drop or failure, with a recorded weight that is not negative and at least one
    /// recorded rep. Warm-ups and sets with a missing value are left out.
    public var scoredSets: [SetRecord] { sets.filter(History.isScored) }

    /// The reference weight of the session for progression: the heaviest weight among the done
    /// working sets that have a weight. For ``LoadType/assistance`` it is the **lowest** weight
    /// (least assistance). `nil` when no done working set has a weight.
    /// - Parameter loadType: The exercise's load type.
    public func referenceWeightKg(loadType: LoadType) -> Double? {
        History.bestWeight(of: workingSets, loadType: loadType)
    }

    /// The top weight of the session for charts: the heaviest weight among the ``scoredSets``
    /// (least assistance for ``LoadType/assistance``). `nil` when there is no scored set.
    /// - Parameter loadType: The exercise's load type.
    public func topWeightKg(loadType: LoadType) -> Double? {
        History.bestWeight(of: scoredSets, loadType: loadType)
    }

    /// The best estimated one-rep max among the ``scoredSets``, or `nil` when none has one (always
    /// `nil` for ``LoadType/assistance``; see ``E1RM``).
    /// - Parameter loadType: The exercise's load type.
    public func bestE1RMKg(loadType: LoadType) -> Double? {
        scoredSets.compactMap { E1RM.estimate(for: $0, loadType: loadType) }.max()
    }

    /// The volume of the session in kg (see ``Volume``); `nil` for ``LoadType/assistance``.
    /// - Parameter loadType: The exercise's load type.
    public func volumeKg(loadType: LoadType) -> Double? {
        Volume.volume(of: sets, loadType: loadType)
    }
}

// MARK: - SessionMatch

/// The result of looking up the last session of an exercise (SPEC progression rule 1).
public struct SessionMatch: Hashable, Sendable {
    /// The session that was found.
    public let session: ExerciseSession
    /// `true` when the session comes from a workout of the plan day that was asked for, `false`
    /// when the lookup fell back to the last time the exercise was done anywhere.
    public let isSamePlanDay: Bool

    /// Creates a match.
    public init(session: ExerciseSession, isSamePlanDay: Bool) {
        self.session = session
        self.isSamePlanDay = isSamePlanDay
    }
}

// MARK: - ExerciseSeriesPoint

/// One point of the per-exercise progress charts: the figures of one session.
public struct ExerciseSeriesPoint: Hashable, Sendable, Identifiable {
    /// The workout the session is part of.
    public let workoutID: UUID
    /// When the workout was started.
    public let date: Date
    /// The top weight in kg (least assistance for assistance exercises); `nil` when no scored set.
    public let topWeightKg: Double?
    /// The most reps done at ``topWeightKg`` in the session; `nil` when there is no top weight.
    public let repsAtTopWeight: Int?
    /// The reps of all scored sets done at ``topWeightKg``, added up; `nil` when there is no top
    /// weight. Double progression moves this number before it moves the best set: 12, 10, 8 and
    /// then 12, 11, 9 at the same weight is 30 and then 32.
    public let totalRepsAtTopWeight: Int?
    /// The best estimated one-rep max in kg; `nil` when not defined (see ``E1RM``).
    public let bestE1RMKg: Double?
    /// The volume in kg (see ``Volume``). `nil` when it is not known: for assistance exercises, and
    /// when no set of the session counts towards volume (for example every weight is blank). A
    /// session whose sets count but moved nothing (0 kg) has a volume of `0`.
    public let volumeKg: Double?
    /// The number of done sets without warm-ups (working, drop and failure sets).
    public let setCount: Int
    /// `true` when the workout fell in a planned lighter week (charts may mark such points).
    public let isDeload: Bool

    /// Creates a point. Normally points come from ``History/series(of:loadType:in:)``.
    /// - Parameter totalRepsAtTopWeight: When left out, the value of `repsAtTopWeight` (the figure
    ///   of a session with one set at the top weight).
    public init(
        workoutID: UUID,
        date: Date,
        topWeightKg: Double?,
        repsAtTopWeight: Int?,
        totalRepsAtTopWeight: Int? = nil,
        bestE1RMKg: Double?,
        volumeKg: Double?,
        setCount: Int,
        isDeload: Bool = false
    ) {
        self.workoutID = workoutID
        self.date = date
        self.topWeightKg = topWeightKg
        self.repsAtTopWeight = repsAtTopWeight
        self.totalRepsAtTopWeight = totalRepsAtTopWeight ?? repsAtTopWeight
        self.bestE1RMKg = bestE1RMKg
        self.volumeKg = volumeKg
        self.setCount = setCount
        self.isDeload = isDeload
    }

    /// The point's identity: the id of its workout.
    public var id: UUID { workoutID }
}

// MARK: - SetHistoryEntry

/// One done set in the full set history of an exercise.
public struct SetHistoryEntry: Hashable, Sendable, Identifiable {
    /// The workout the set was logged in.
    public let workoutID: UUID
    /// The workout's name.
    public let workoutName: String
    /// The workout's colour as a hex string.
    public let colorHex: String
    /// When the workout was started.
    public let date: Date
    /// The position of the set among the done sets of its session, starting at 1.
    public let numberInSession: Int
    /// The set as logged.
    public let set: SetRecord

    /// Creates an entry. Normally entries come from ``History/setHistory(of:in:)``.
    public init(
        workoutID: UUID,
        workoutName: String,
        colorHex: String,
        date: Date,
        numberInSession: Int,
        set: SetRecord
    ) {
        self.workoutID = workoutID
        self.workoutName = workoutName
        self.colorHex = colorHex
        self.date = date
        self.numberInSession = numberInSession
        self.set = set
    }

    /// The entry's identity: the id of its set.
    public var id: UUID { self.set.id }
}

// MARK: - LastResult

/// What was done the last time: the summary shown next to an exercise on Today and in the swap
/// list (SPEC: "Lists each exercise with its last result").
public struct LastResult: Hashable, Sendable {
    /// One done working set of the last session.
    public struct WorkingSet: Hashable, Sendable {
        /// The weight in kg, or `nil` when it was not recorded.
        public let weightKg: Double?
        /// The reps, or `nil` when they were not recorded.
        public let reps: Int?
        /// The RIR, or `nil` when it was not recorded.
        public let rir: Double?

        /// Creates a working-set summary.
        public init(weightKg: Double?, reps: Int?, rir: Double?) {
            self.weightKg = weightKg
            self.reps = reps
            self.rir = rir
        }
    }

    /// The workout the result comes from.
    public let workoutID: UUID
    /// When that workout was started.
    public let date: Date
    /// `true` when the result comes from the same plan day, `false` when it is the last time the
    /// exercise was done anywhere.
    public let isSamePlanDay: Bool
    /// `true` when that workout fell in a planned lighter week.
    public let isDeload: Bool
    /// The done working sets in the order they were logged. Never empty.
    public let sets: [WorkingSet]
    /// The reference weight: the heaviest weight among ``sets`` (least assistance for assistance
    /// exercises); `nil` when no set has a weight.
    public let topWeightKg: Double?
    /// The reps of each set done at ``topWeightKg``, in order (`nil` for a set without reps). When
    /// no set has a weight, the reps of every set.
    public let repsAtTopWeight: [Int?]
    /// The machine or seat setting noted that time, if any.
    public let machine: String?

    /// Creates a result. Normally results come from
    /// ``History/lastResult(of:planDayID:loadType:in:before:)``.
    public init(
        workoutID: UUID,
        date: Date,
        isSamePlanDay: Bool,
        isDeload: Bool = false,
        sets: [WorkingSet],
        topWeightKg: Double?,
        repsAtTopWeight: [Int?],
        machine: String? = nil
    ) {
        self.workoutID = workoutID
        self.date = date
        self.isSamePlanDay = isSamePlanDay
        self.isDeload = isDeload
        self.sets = sets
        self.topWeightKg = topWeightKg
        self.repsAtTopWeight = repsAtTopWeight
        self.machine = machine
    }

    /// `true` when every set was done at the same recorded weight.
    public var hasUniformWeight: Bool {
        guard let first = sets.first?.weightKg else { return false }
        return sets.allSatisfy { set in set.weightKg.map { Units.isSameWeight($0, first) } ?? false }
    }
}

// MARK: - History

/// Queries over the workout history.
///
/// Rules shared by every query:
/// - Only workouts whose status is ``WorkoutStatus/done`` are history. An open workout is never
///   part of it, so the workout being logged cannot be compared with itself.
/// - Only sets marked done exist for history.
/// - Workouts are ordered by ``WorkoutRecord/startedAt`` (the workout belongs to the day it was
///   started on). Results that list several sessions go from the **oldest to the newest**.
public enum History {
    // MARK: Sessions

    /// Every session of an exercise, oldest first.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - workouts: All workouts, in any order. Workouts that are not done are ignored.
    ///   - date: When given, only workouts started **before** this instant are considered.
    /// - Returns: One ``ExerciseSession`` per done workout in which the exercise has at least one
    ///   done set.
    public static func sessions(
        of exerciseID: UUID,
        in workouts: [WorkoutRecord],
        before date: Date? = nil
    ) -> [ExerciseSession] {
        chronological(workouts, before: date).compactMap { session(of: exerciseID, in: $0) }
    }

    /// The session of an exercise in one workout, or `nil` when the exercise is not part of the
    /// workout or has no done set in it. The workout's status is not checked.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - workout: The workout to read.
    public static func session(of exerciseID: UUID, in workout: WorkoutRecord) -> ExerciseSession? {
        session(of: exerciseID, from: workout.orderedExercises.filter { $0.exerciseID == exerciseID }, in: workout)
    }

    /// The **blocks** of an exercise in one workout: one session per occurrence of the exercise
    /// that has at least one done working set, in workout order. A workout that lists an exercise
    /// once has one block, equal to ``session(of:in:)`` when that occurrence has a done working
    /// set.
    ///
    /// Every query of ``History`` merges the occurrences into one session. The blocks exist for the
    /// session layer, which prefills a plan day that lists an exercise twice (a heavy block and a
    /// back-off block) occurrence by occurrence. The workout's status is not checked.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - workout: The workout to read.
    public static func blocks(of exerciseID: UUID, in workout: WorkoutRecord) -> [ExerciseSession] {
        workout.orderedExercises
            .filter { entry in
                entry.exerciseID == exerciseID
                    && entry.doneSets.contains { $0.type.countsTowardsProgression }
            }
            .compactMap { session(of: exerciseID, from: [$0], in: workout) }
    }

    /// The session made of the given occurrences of an exercise in a workout (all of them: the
    /// merged session; one: a block). `nil` when they have no done set.
    private static func session(
        of exerciseID: UUID,
        from entries: [WorkoutExerciseRecord],
        in workout: WorkoutRecord
    ) -> ExerciseSession? {
        guard let first = entries.first else { return nil }
        let sets = entries.flatMap(\.doneSets)
        guard !sets.isEmpty else { return nil }
        return ExerciseSession(
            exerciseID: exerciseID,
            workoutID: workout.id,
            planDayID: workout.planDayID,
            workoutName: workout.name,
            colorHex: workout.colorHex,
            date: workout.startedAt,
            isDeload: workout.isDeload,
            notFeelingWell: workout.notFeelingWell,
            plannedSets: first.plannedSets,
            repMin: first.repMin,
            repMax: first.repMax,
            stepKg: first.stepKg,
            machine: entries.lazy.compactMap(\.machine).first { !$0.isEmpty },
            notes: entries.map(\.notes).filter { !$0.isEmpty }.joined(separator: "\n"),
            sets: sets
        )
    }

    /// The last time an exercise was done (SPEC progression rule 1): the newest session in a
    /// workout of the same plan day; if there is none, the newest session anywhere.
    ///
    /// "Done" means at least one done **working** set: a workout in which the exercise only has
    /// warm-up, drop or failure sets, or no done set at all, is skipped, because only working sets
    /// count towards progression.
    ///
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - planDayID: The plan day of the workout being started. `nil` (a workout outside the plan)
    ///     always gives the last session anywhere.
    ///   - workouts: All workouts, in any order. Workouts that are not done are ignored.
    ///   - date: Only workouts started **before** this instant are considered. Pass `now` when
    ///     starting a workout, or the workout's own start when looking back from it.
    ///   - includeDeloads: `false` skips workouts of a planned lighter week. The progression engine
    ///     passes `false`, so that a lighter week is not mistaken for the weight to build on.
    /// - Returns: The session and whether it is from the same plan day, or `nil` when the exercise
    ///   has no history.
    public static func lastSession(
        of exerciseID: UUID,
        planDayID: UUID?,
        in workouts: [WorkoutRecord],
        before date: Date,
        includeDeloads: Bool = true
    ) -> SessionMatch? {
        lastTwoSessions(
            of: exerciseID, planDayID: planDayID, in: workouts, before: date, includeDeloads: includeDeloads
        )?.match
    }

    /// What ``lastTwoSessions(of:planDayID:in:before:includeDeloads:)`` finds.
    struct SessionPair {
        /// The last session and whether it is from the plan day asked for.
        var match: SessionMatch
        /// The workout `match` was read from.
        var workout: WorkoutRecord
        /// The session before `match` along the same lookup, if any.
        var previous: ExerciseSession?
        /// The workout `previous` was read from.
        var previousWorkout: WorkoutRecord?
    }

    /// The last session of an exercise (``lastSession(of:planDayID:in:before:includeDeloads:)``)
    /// together with the session **before it along the same lookup**: the newest earlier session of
    /// the same plan day, else the newest earlier session anywhere. Progression rule 6 compares the
    /// two.
    ///
    /// "Earlier" is the position in the one order of workouts (``isOrderedBefore(_:_:)``), not a
    /// comparison of start times: two workouts that started at the same instant (an import that
    /// only has dates) are still one after the other.
    static func lastTwoSessions(
        of exerciseID: UUID,
        planDayID: UUID?,
        in workouts: [WorkoutRecord],
        before date: Date,
        includeDeloads: Bool
    ) -> SessionPair? {
        let candidates = chronological(workouts, before: date).compactMap { workout -> (workout: WorkoutRecord, session: ExerciseSession)? in
            guard includeDeloads || !workout.isDeload, let session = session(of: exerciseID, in: workout),
                  session.sets.contains(where: { $0.type.countsTowardsProgression })
            else { return nil }
            return (workout, session)
        }
        func newest(before end: Int) -> (index: Int, isSamePlanDay: Bool)? {
            let earlier = candidates[..<end]
            if let planDayID, let index = earlier.lastIndex(where: { $0.session.planDayID == planDayID }) {
                return (index, true)
            }
            return earlier.indices.last.map { ($0, false) }
        }
        guard let found = newest(before: candidates.count) else { return nil }
        let previous = newest(before: found.index).map { candidates[$0.index] }
        return SessionPair(
            match: SessionMatch(session: candidates[found.index].session, isSamePlanDay: found.isSamePlanDay),
            workout: candidates[found.index].workout,
            previous: previous?.session,
            previousWorkout: previous?.workout
        )
    }

    // MARK: Last result

    /// The summary of the last time an exercise was done, for Today and the swap list. Uses the
    /// same lookup as ``lastSession(of:planDayID:in:before:includeDeloads:)``.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - planDayID: The plan day to prefer, or `nil` for the last time anywhere.
    ///   - loadType: The exercise's load type (decides what the top weight is).
    ///   - workouts: All workouts, in any order.
    ///   - date: Only workouts started before this instant are considered.
    ///   - includeDeloads: `true` (default) reports what was actually done last, a planned lighter
    ///     week included (the history view). `false` skips lighter weeks: the session the
    ///     progression engine and the prefill of a new workout build on. The swap list passes
    ///     `false`, so the result it shows is the one the swapped-in exercise is prefilled from.
    /// - Returns: The summary, or `nil` when the exercise has no history.
    public static func lastResult(
        of exerciseID: UUID,
        planDayID: UUID?,
        loadType: LoadType,
        in workouts: [WorkoutRecord],
        before date: Date,
        includeDeloads: Bool = true
    ) -> LastResult? {
        lastSession(of: exerciseID, planDayID: planDayID, in: workouts, before: date, includeDeloads: includeDeloads)
            .map { lastResult(from: $0, loadType: loadType) }
    }

    /// The summary of a session that was already looked up.
    /// - Parameters:
    ///   - match: The session and whether it is from the same plan day.
    ///   - loadType: The exercise's load type.
    public static func lastResult(from match: SessionMatch, loadType: LoadType) -> LastResult {
        let session = match.session
        let working = session.workingSets
        let topWeight = session.referenceWeightKg(loadType: loadType)
        let topSets = working.filter { set in
            guard let topWeight else { return true }
            return set.weightKg.map { Units.isSameWeight($0, topWeight) } ?? false
        }
        return LastResult(
            workoutID: session.workoutID,
            date: session.date,
            isSamePlanDay: match.isSamePlanDay,
            isDeload: session.isDeload,
            sets: working.map { LastResult.WorkingSet(weightKg: $0.weightKg, reps: $0.reps, rir: $0.rir) },
            topWeightKg: topWeight,
            repsAtTopWeight: topSets.map(\.reps),
            machine: session.machine
        )
    }

    // MARK: Charts and lists

    /// The chart series of an exercise: one point per session that has at least one done set that
    /// is not a warm-up, oldest first. A figure that is not known is `nil`, never 0: a session whose
    /// weights were left blank has no top weight, no estimated one-rep max and no volume.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - loadType: The exercise's load type. For ``LoadType/assistance`` the top weight is the
    ///     least assistance, and there is no estimated one-rep max and no volume.
    ///   - workouts: All workouts, in any order. Workouts that are not done are ignored.
    public static func series(
        of exerciseID: UUID,
        loadType: LoadType,
        in workouts: [WorkoutRecord]
    ) -> [ExerciseSeriesPoint] {
        sessions(of: exerciseID, in: workouts).compactMap { session in
            let setCount = session.sets.count { $0.type != .warmup }
            guard setCount > 0 else { return nil }
            let scored = session.scoredSets
            let topWeight = bestWeight(of: scored, loadType: loadType)
            let repsAtTop = topWeight.map { top in
                scored.filter { Units.isSameWeight($0.weightKg ?? .nan, top) }.compactMap(\.reps)
            }
            // "Unknown" is not "nothing": without a set that counts there is no volume to plot.
            let hasVolume = session.sets.contains { Volume.volume(of: $0, loadType: loadType) != nil }
            return ExerciseSeriesPoint(
                workoutID: session.workoutID,
                date: session.date,
                topWeightKg: topWeight,
                repsAtTopWeight: repsAtTop?.max(),
                totalRepsAtTopWeight: repsAtTop.map { reps in
                    reps.reduce(0) { sum, value in
                        let (total, overflow) = sum.addingReportingOverflow(value)
                        return overflow ? Int.max : total
                    }
                },
                bestE1RMKg: session.bestE1RMKg(loadType: loadType),
                volumeKg: hasVolume ? session.volumeKg(loadType: loadType) : nil,
                setCount: setCount,
                isDeload: session.isDeload
            )
        }
    }

    /// The full set history of an exercise: every done set of every type, oldest session first and
    /// in logging order inside a session.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - workouts: All workouts, in any order. Workouts that are not done are ignored.
    public static func setHistory(of exerciseID: UUID, in workouts: [WorkoutRecord]) -> [SetHistoryEntry] {
        sessions(of: exerciseID, in: workouts).flatMap { session in
            session.sets.enumerated().map { offset, set in
                SetHistoryEntry(
                    workoutID: session.workoutID,
                    workoutName: session.workoutName,
                    colorHex: session.colorHex,
                    date: session.date,
                    numberInSession: offset + 1,
                    set: set
                )
            }
        }
    }

    // MARK: Shared rules

    /// The one chronological order of workouts in LiftCore, for use as a sort predicate:
    /// `workouts.sorted(by: History.isOrderedBefore)`.
    ///
    /// Oldest start first. Workouts that started at the same instant are ordered by their end time
    /// (a workout without one counts as ending when it started) and then by the text of their id,
    /// so the order never depends on the order of the input.
    /// - Parameters:
    ///   - lhs: A workout, open or done.
    ///   - rhs: Another workout.
    /// - Returns: `true` when `lhs` comes before `rhs`.
    public static func isOrderedBefore(_ lhs: WorkoutRecord, _ rhs: WorkoutRecord) -> Bool {
        if lhs.startedAt != rhs.startedAt { return lhs.startedAt < rhs.startedAt }
        let lhsEnd = lhs.endedAt ?? lhs.startedAt
        let rhsEnd = rhs.endedAt ?? rhs.startedAt
        if lhsEnd != rhsEnd { return lhsEnd < rhsEnd }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    /// The done workouts, oldest first (see ``isOrderedBefore(_:_:)``), optionally only those
    /// started before `date`.
    /// - Parameters:
    ///   - workouts: All workouts, in any order.
    ///   - date: When given, only workouts started before this instant are returned.
    public static func chronological(_ workouts: [WorkoutRecord], before date: Date? = nil) -> [WorkoutRecord] {
        workouts
            .filter { workout in
                guard workout.isDone else { return false }
                guard let date else { return true }
                return workout.startedAt < date
            }
            .sorted(by: isOrderedBefore)
    }

    /// `true` when a set enters the statistics: done, not a warm-up, with a recorded weight that is
    /// finite and not negative and at least one recorded rep.
    /// - Parameter set: The set to check.
    public static func isScored(_ set: SetRecord) -> Bool {
        guard set.isDone, set.type != .warmup else { return false }
        guard let weightKg = set.weightKg, weightKg.isFinite, weightKg >= 0 else { return false }
        guard let reps = set.reps, reps >= 1 else { return false }
        return true
    }

    /// The best weight among sets: the heaviest, or for ``LoadType/assistance`` the lowest (least
    /// assistance). Sets without a weight are ignored.
    /// - Parameters:
    ///   - sets: The sets to look at.
    ///   - loadType: The exercise's load type.
    /// - Returns: The weight in kg, or `nil` when no set has a finite weight.
    public static func bestWeight(of sets: [SetRecord], loadType: LoadType) -> Double? {
        let weights = sets.compactMap(\.weightKg).filter(\.isFinite)
        return loadType.lessWeightIsProgress ? weights.min() : weights.max()
    }
}
