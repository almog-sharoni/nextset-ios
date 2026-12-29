import Foundation

// MARK: - PersonalRecordKind

/// The kinds of personal record the app keeps per exercise (SPEC: "Records for heaviest weight,
/// best reps at a weight and best estimated one-rep max").
public enum PersonalRecordKind: String, CaseIterable, Codable, Hashable, Sendable {
    /// The heaviest weight lifted for at least one rep. For ``LoadType/assistance`` exercises this
    /// is the **least** assistance used. The value is in kg.
    case heaviestWeight
    /// The most reps done at one particular weight. The value is a rep count.
    case bestRepsAtWeight
    /// The best estimated one-rep max (see ``E1RM``). The value is in kg. Never exists for
    /// ``LoadType/assistance`` exercises.
    case bestE1RM
}

// MARK: - PersonalRecord

/// A standing personal record: the best value so far and the set that achieved it.
public struct PersonalRecord: Hashable, Sendable {
    /// The exercise.
    public let exerciseID: UUID
    /// What the record is for.
    public let kind: PersonalRecordKind
    /// The record value: kg for ``PersonalRecordKind/heaviestWeight`` and
    /// ``PersonalRecordKind/bestE1RM``, a rep count for ``PersonalRecordKind/bestRepsAtWeight``.
    public let value: Double
    /// The weight in kg of the set that holds the record. For
    /// ``PersonalRecordKind/bestRepsAtWeight`` this is the weight the record belongs to.
    public let weightKg: Double
    /// The reps of the set that holds the record.
    public let reps: Int
    /// When the workout of that set was started.
    public let date: Date
    /// The workout of that set.
    public let workoutID: UUID
    /// The set that holds the record.
    public let setID: UUID

    /// Creates a record. Normally records come from ``PersonalRecords``.
    public init(
        exerciseID: UUID,
        kind: PersonalRecordKind,
        value: Double,
        weightKg: Double,
        reps: Int,
        date: Date,
        workoutID: UUID,
        setID: UUID
    ) {
        self.exerciseID = exerciseID
        self.kind = kind
        self.value = value
        self.weightKg = weightKg
        self.reps = reps
        self.date = date
        self.workoutID = workoutID
        self.setID = setID
    }
}

// MARK: - ExercisePersonalRecords

/// All standing records of one exercise.
public struct ExercisePersonalRecords: Hashable, Sendable {
    /// The exercise.
    public let exerciseID: UUID
    /// The load type the records were computed with.
    public let loadType: LoadType
    /// The heaviest weight (least assistance for assistance exercises), or `nil` without history.
    /// When several sets used that weight, the one with the most reps holds the record.
    public let heaviestWeight: PersonalRecord?
    /// The best estimated one-rep max, or `nil` when no set has one.
    public let bestE1RM: PersonalRecord?
    /// The most reps at each weight ever used, best weight first (heaviest first; least assistance
    /// first for assistance exercises).
    public let bestRepsAtWeight: [PersonalRecord]

    /// Creates a set of records. Normally they come from ``PersonalRecords``.
    public init(
        exerciseID: UUID,
        loadType: LoadType,
        heaviestWeight: PersonalRecord?,
        bestE1RM: PersonalRecord?,
        bestRepsAtWeight: [PersonalRecord]
    ) {
        self.exerciseID = exerciseID
        self.loadType = loadType
        self.heaviestWeight = heaviestWeight
        self.bestE1RM = bestE1RM
        self.bestRepsAtWeight = bestRepsAtWeight
    }

    /// `true` when the exercise has no scored set at all, so there is no record of any kind.
    public var isEmpty: Bool { heaviestWeight == nil && bestE1RM == nil && bestRepsAtWeight.isEmpty }

    /// The most reps done at exactly this weight (within ``Units/weightToleranceKg``), or `nil`
    /// when the weight was never used.
    /// - Parameter weightKg: The weight in kg.
    public func bestReps(atWeightKg weightKg: Double) -> PersonalRecord? {
        let key = Units.gramKey(weightKg)
        return bestRepsAtWeight.first { Units.gramKey($0.weightKg) == key }
    }
}

// MARK: - PersonalRecordEvent

/// A record that was beaten in a workout: what the finish screen lists under "new records".
///
/// An event always beats an **existing** value, so ``oldValue`` is never missing. A first-ever
/// session of an exercise, the first time a weight is used ("best reps at a weight") and the first
/// set that has an estimated one-rep max only establish baselines and produce no event.
public struct PersonalRecordEvent: Hashable, Sendable {
    /// The exercise.
    public let exerciseID: UUID
    /// Which record was beaten.
    public let kind: PersonalRecordKind
    /// The record before the workout, in the unit of the kind (kg, reps, kg).
    public let oldValue: Double
    /// The new record, in the unit of the kind.
    public let newValue: Double
    /// The weight in kg of the set that set the new record. For
    /// ``PersonalRecordKind/bestRepsAtWeight`` this is the weight the record belongs to.
    public let weightKg: Double
    /// The reps of the set that set the new record.
    public let reps: Int
    /// The workout in which the record was set.
    public let workoutID: UUID
    /// The set that set the new record.
    public let setID: UUID

    /// Creates an event. Normally events come from ``PersonalRecords/newRecords(in:history:loadTypes:)``.
    public init(
        exerciseID: UUID,
        kind: PersonalRecordKind,
        oldValue: Double,
        newValue: Double,
        weightKg: Double,
        reps: Int,
        workoutID: UUID,
        setID: UUID
    ) {
        self.exerciseID = exerciseID
        self.kind = kind
        self.oldValue = oldValue
        self.newValue = newValue
        self.weightKg = weightKg
        self.reps = reps
        self.workoutID = workoutID
        self.setID = setID
    }

    /// `newValue − oldValue`. Positive for every record except the "heaviest weight" of an
    /// assistance exercise, where less assistance is the record and the change is negative.
    public var change: Double { newValue - oldValue }
}

// MARK: - PersonalRecords

/// Personal records per exercise (the `PersonalRecords` module of ARCHITECTURE 3.2).
///
/// ### Which sets count
/// The scored sets of finished workouts (``History/isScored(_:)``): done, of type working, drop or
/// failure, with a recorded weight that is not negative and at least one recorded rep. Warm-ups
/// and sets with a missing value never set a record.
///
/// ### The records
/// - **Heaviest weight:** the highest weight. For ``LoadType/assistance`` the **lowest** weight
///   (least assistance).
/// - **Best reps at a weight:** for each weight ever used, the most reps in one set at exactly that
///   weight (weights are compared to the gram).
/// - **Best estimated one-rep max:** the highest ``E1RM`` estimate; it does not exist for
///   assistance exercises or for sets of more than 15 reps.
///
/// A record is held by the set that reached it **first**: equalling a record is not a new record.
public enum PersonalRecords {
    // MARK: Standing records

    /// The standing records of one exercise.
    /// - Parameters:
    ///   - exerciseID: The exercise.
    ///   - loadType: The exercise's load type.
    ///   - workouts: All workouts, in any order. Workouts that are not done are ignored.
    ///   - date: When given, only workouts started before this instant are considered.
    public static func records(
        of exerciseID: UUID,
        loadType: LoadType,
        in workouts: [WorkoutRecord],
        before date: Date? = nil
    ) -> ExercisePersonalRecords {
        records(of: exerciseID, loadType: loadType, sessions: History.sessions(of: exerciseID, in: workouts, before: date))
    }

    /// The standing records of every exercise that has a scored set in the history.
    /// - Parameters:
    ///   - workouts: All workouts, in any order. Workouts that are not done are ignored.
    ///   - loadTypes: Load type by exercise id (see ``LoadType/table(for:)``). An exercise that is
    ///     not in the table is read as ``LoadType/total``.
    /// - Returns: The records by exercise id; exercises without any record are left out.
    public static func allRecords(
        in workouts: [WorkoutRecord],
        loadTypes: [UUID: LoadType]
    ) -> [UUID: ExercisePersonalRecords] {
        let done = History.chronological(workouts)
        var exerciseIDs: Set<UUID> = []
        for workout in done {
            for exercise in workout.exercises { exerciseIDs.insert(exercise.exerciseID) }
        }
        var result: [UUID: ExercisePersonalRecords] = [:]
        for exerciseID in exerciseIDs {
            let found = records(of: exerciseID, loadType: loadTypes[exerciseID] ?? .unknownFallback, in: done)
            if !found.isEmpty { result[exerciseID] = found }
        }
        return result
    }

    // MARK: New records

    /// The records beaten in a workout, for the finish screen.
    ///
    /// The workout is compared with the finished workouts that were started **before** it (the
    /// workout itself is always left out of the history, whatever its status), so the result is
    /// also right when an old workout is looked at again. The workout does not have to be finished:
    /// only its sets marked done are read.
    ///
    /// Per exercise at most one event per record is reported, with the value before the workout
    /// and the best value of the workout:
    /// - ``PersonalRecordKind/heaviestWeight`` when the workout's best weight beats the old one;
    /// - ``PersonalRecordKind/bestE1RM`` when its best estimate beats the old one;
    /// - ``PersonalRecordKind/bestRepsAtWeight`` once for every weight that was used before and at
    ///   which more reps were done than ever.
    ///
    /// **First times are not records.** An exercise without earlier scored sets produces no event
    /// (its first session establishes the baselines), and so does a weight that was never used
    /// before for "best reps at a weight".
    ///
    /// - Parameters:
    ///   - workout: The workout to check.
    ///   - history: All workouts, in any order; it may contain `workout` itself.
    ///   - loadTypes: Load type by exercise id (see ``LoadType/table(for:)``). An exercise that is
    ///     not in the table is read as ``LoadType/total``.
    /// - Returns: The events in workout order; per exercise heaviest weight first, then estimated
    ///   one-rep max, then reps at a weight (best weight first).
    public static func newRecords(
        in workout: WorkoutRecord,
        history: [WorkoutRecord],
        loadTypes: [UUID: LoadType]
    ) -> [PersonalRecordEvent] {
        let earlier = History.chronological(history, before: workout.startedAt).filter { $0.id != workout.id }
        var seen: Set<UUID> = []
        var events: [PersonalRecordEvent] = []
        for exercise in workout.orderedExercises where seen.insert(exercise.exerciseID).inserted {
            let exerciseID = exercise.exerciseID
            let loadType = loadTypes[exerciseID] ?? .unknownFallback
            let before = records(of: exerciseID, loadType: loadType, in: earlier)
            guard !before.isEmpty, let session = History.session(of: exerciseID, in: workout) else { continue }
            let now = records(of: exerciseID, loadType: loadType, sessions: [session])

            if let old = before.heaviestWeight, let new = now.heaviestWeight,
               ProgressionEngine.isProgress(new.value, over: old.value, loadType: loadType) {
                events.append(event(old: old, new: new))
            }
            if let old = before.bestE1RM, let new = now.bestE1RM, new.value > old.value + valueTolerance {
                events.append(event(old: old, new: new))
            }
            for new in now.bestRepsAtWeight {
                if let old = before.bestReps(atWeightKg: new.weightKg), new.value > old.value {
                    events.append(event(old: old, new: new))
                }
            }
        }
        return events
    }

    // MARK: Implementation

    /// Two estimates closer than this (a milligram) are the same value.
    private static let valueTolerance = 0.000_001

    private static func event(old: PersonalRecord, new: PersonalRecord) -> PersonalRecordEvent {
        PersonalRecordEvent(
            exerciseID: new.exerciseID,
            kind: new.kind,
            oldValue: old.value,
            newValue: new.value,
            weightKg: new.weightKg,
            reps: new.reps,
            workoutID: new.workoutID,
            setID: new.setID
        )
    }

    /// The standing records over sessions given oldest first.
    static func records(of exerciseID: UUID, loadType: LoadType, sessions: [ExerciseSession]) -> ExercisePersonalRecords {
        var heaviest: PersonalRecord?
        var bestE1RM: PersonalRecord?
        var repsByWeight: [Int: PersonalRecord] = [:]

        for session in sessions {
            for set in session.scoredSets {
                guard let weightKg = set.weightKg, let reps = set.reps else { continue }

                func record(_ kind: PersonalRecordKind, _ value: Double) -> PersonalRecord {
                    PersonalRecord(
                        exerciseID: exerciseID, kind: kind, value: value, weightKg: weightKg, reps: reps,
                        date: session.date, workoutID: session.workoutID, setID: set.id
                    )
                }

                // Heaviest weight; at the same weight, more reps take the record over.
                if let current = heaviest {
                    let better = ProgressionEngine.isProgress(weightKg, over: current.weightKg, loadType: loadType)
                    let sameWithMoreReps = Units.isSameWeight(weightKg, current.weightKg) && reps > current.reps
                    if better || sameWithMoreReps { heaviest = record(.heaviestWeight, weightKg) }
                } else {
                    heaviest = record(.heaviestWeight, weightKg)
                }

                // Best estimated one-rep max.
                if let estimate = E1RM.estimate(weightKg: weightKg, reps: reps, loadType: loadType) {
                    if let current = bestE1RM {
                        if estimate > current.value + valueTolerance { bestE1RM = record(.bestE1RM, estimate) }
                    } else {
                        bestE1RM = record(.bestE1RM, estimate)
                    }
                }

                // Best reps at this weight.
                let key = Units.gramKey(weightKg)
                if let current = repsByWeight[key] {
                    if reps > current.reps { repsByWeight[key] = record(.bestRepsAtWeight, Double(reps)) }
                } else {
                    repsByWeight[key] = record(.bestRepsAtWeight, Double(reps))
                }
            }
        }

        let repsRecords = repsByWeight.values.sorted { lhs, rhs in
            loadType.lessWeightIsProgress ? lhs.weightKg < rhs.weightKg : lhs.weightKg > rhs.weightKg
        }
        return ExercisePersonalRecords(
            exerciseID: exerciseID,
            loadType: loadType,
            heaviestWeight: heaviest,
            bestE1RM: bestE1RM,
            bestRepsAtWeight: repsRecords
        )
    }
}
