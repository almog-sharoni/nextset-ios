import Foundation

// MARK: - SetCounts

/// How many sets of each type there are. Used for the finish screen and the weekly review.
public struct SetCounts: Hashable, Sendable {
    /// Number of warm-up sets.
    public var warmup: Int
    /// Number of working sets.
    public var working: Int
    /// Number of drop sets.
    public var drop: Int
    /// Number of sets taken to failure.
    public var failure: Int

    /// Creates a count; every type defaults to zero.
    public init(warmup: Int = 0, working: Int = 0, drop: Int = 0, failure: Int = 0) {
        self.warmup = warmup
        self.working = working
        self.drop = drop
        self.failure = failure
    }

    /// All sets, warm-ups included.
    public var total: Int { warmup + working + drop + failure }

    /// The sets that count as training: working, drop and failure sets (no warm-ups).
    public var withoutWarmups: Int { working + drop + failure }

    /// The count for one set type.
    public subscript(type: SetType) -> Int {
        get {
            switch type {
            case .warmup: return warmup
            case .working: return working
            case .drop: return drop
            case .failure: return failure
            }
        }
        set {
            switch type {
            case .warmup: warmup = newValue
            case .working: working = newValue
            case .drop: drop = newValue
            case .failure: failure = newValue
            }
        }
    }

    /// Adds two counts type by type.
    public static func + (lhs: SetCounts, rhs: SetCounts) -> SetCounts {
        SetCounts(
            warmup: lhs.warmup + rhs.warmup,
            working: lhs.working + rhs.working,
            drop: lhs.drop + rhs.drop,
            failure: lhs.failure + rhs.failure
        )
    }
}

// MARK: - Load type lookup

extension LoadType {
    /// A lookup table from exercise id to load type, for the functions that work on a whole workout
    /// (``Volume/volume(of:loadTypes:)``, ``PersonalRecords/newRecords(in:history:loadTypes:)``).
    /// When an id occurs twice, the last exercise wins.
    /// - Parameter exercises: The exercise library.
    public static func table<S: Sequence>(for exercises: S) -> [UUID: LoadType] where S.Element == ExerciseRecord {
        var table: [UUID: LoadType] = [:]
        for exercise in exercises { table[exercise.id] = exercise.loadType }
        return table
    }
}

// MARK: - Volume

/// Training volume: the kilograms moved, summed over sets.
///
/// ### The rule
/// A set counts when **all** of these hold:
/// - it is marked done;
/// - its type is working, drop or failure (warm-ups never count);
/// - weight and reps are both recorded, the weight is not negative and the reps are not negative;
/// - the exercise's load type is not ``LoadType/assistance`` (the logged weight helps the lifter, so
///   it is not weight moved; assistance exercises have no volume at all).
///
/// The volume of a counting set is `weight × reps × multiplier`, where the multiplier is 2 for
/// ``LoadType/perHand`` (the logged weight is in each hand, both hands lift) and 1 for
/// ``LoadType/total``, ``LoadType/perLeg`` and ``LoadType/platesOnly``.
///
/// Volume is always in kg.
public enum Volume {
    /// The factor between the logged weight and the weight moved per rep, or `nil` for
    /// ``LoadType/assistance``, which has no volume.
    /// - Parameter loadType: The exercise's load type.
    public static func multiplier(for loadType: LoadType) -> Double? {
        switch loadType {
        case .total, .perLeg, .platesOnly: return 1
        case .perHand: return 2
        case .assistance: return nil
        }
    }

    /// The volume of one set, or `nil` when the set does not count (see ``Volume``).
    /// - Parameters:
    ///   - set: The set.
    ///   - loadType: The load type of its exercise.
    public static func volume(of set: SetRecord, loadType: LoadType) -> Double? {
        guard
            let multiplier = multiplier(for: loadType),
            set.isDone,
            set.type != .warmup,
            let weightKg = set.weightKg, weightKg.isFinite, weightKg >= 0,
            let reps = set.reps, reps >= 0
        else { return nil }
        return weightKg * Double(reps) * multiplier
    }

    /// The volume of a list of sets of one exercise: the sum over the sets that count.
    /// - Parameters:
    ///   - sets: The sets, in any order.
    ///   - loadType: The load type of their exercise.
    /// - Returns: The volume in kg (`0` when no set counts), or `nil` for ``LoadType/assistance``.
    public static func volume(of sets: [SetRecord], loadType: LoadType) -> Double? {
        guard multiplier(for: loadType) != nil else { return nil }
        return sets.reduce(0) { $0 + (volume(of: $1, loadType: loadType) ?? 0) }
    }

    /// The volume of one exercise of a workout.
    /// - Parameters:
    ///   - exercise: The workout exercise with its sets.
    ///   - loadType: The load type of the exercise.
    /// - Returns: The volume in kg (`0` when no set counts), or `nil` for ``LoadType/assistance``.
    public static func volume(of exercise: WorkoutExerciseRecord, loadType: LoadType) -> Double? {
        volume(of: exercise.sets, loadType: loadType)
    }

    /// The volume of a whole workout: the sum over its exercises. Assistance exercises add nothing.
    /// - Parameters:
    ///   - workout: The workout.
    ///   - loadTypes: Load type by exercise id (see ``LoadType/table(for:)``). An exercise that is
    ///     not in the table is read as ``LoadType/total``, the enum's fallback.
    /// - Returns: The volume in kg.
    public static func volume(of workout: WorkoutRecord, loadTypes: [UUID: LoadType]) -> Double {
        workout.exercises.reduce(0) { total, exercise in
            total + (volume(of: exercise, loadType: loadTypes[exercise.exerciseID] ?? .unknownFallback) ?? 0)
        }
    }

    // MARK: Set counts

    /// Counts sets by type.
    /// - Parameters:
    ///   - sets: The sets to count.
    ///   - doneOnly: `true` (default) counts only sets marked done; `false` counts every set.
    public static func setCounts(of sets: [SetRecord], doneOnly: Bool = true) -> SetCounts {
        var counts = SetCounts()
        for set in sets where !doneOnly || set.isDone {
            counts[set.type] += 1
        }
        return counts
    }

    /// Counts the sets of one workout exercise by type.
    /// - Parameters:
    ///   - exercise: The workout exercise.
    ///   - doneOnly: `true` (default) counts only sets marked done.
    public static func setCounts(of exercise: WorkoutExerciseRecord, doneOnly: Bool = true) -> SetCounts {
        setCounts(of: exercise.sets, doneOnly: doneOnly)
    }

    /// Counts the sets of a whole workout by type. Unlike volume, the count includes assistance
    /// exercises and sets without weight or reps: a done set is a done set.
    /// - Parameters:
    ///   - workout: The workout.
    ///   - doneOnly: `true` (default) counts only sets marked done.
    public static func setCounts(of workout: WorkoutRecord, doneOnly: Bool = true) -> SetCounts {
        workout.exercises.reduce(SetCounts()) { $0 + setCounts(of: $1, doneOnly: doneOnly) }
    }
}
