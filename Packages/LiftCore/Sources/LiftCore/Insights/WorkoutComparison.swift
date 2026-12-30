import Foundation

/// "Did I do more than last time?", for the end of a workout.
///
/// Each exercise is compared with its last session before this workout (the same plan day first,
/// lighter weeks left out), on done working sets with a weight and reps:
/// - a better top weight (heavier; for assistance **less** help) is more, a worse one is less;
/// - at the same top weight, more reps in total at that weight is more, fewer is less;
/// - without a previous session, or without recorded values on either side, there is no comparison.
/// A lighter week is not compared at all: it is lighter on purpose.
public struct WorkoutComparison: Hashable, Sendable {
    public enum Outcome: Hashable, Sendable {
        case moreWeight
        case moreReps
        case same
        case less
        case firstTime
        case notComparable

        public var isMore: Bool { self == .moreWeight || self == .moreReps }
    }

    public struct Exercise: Hashable, Sendable {
        public var exerciseID: UUID
        public var outcome: Outcome
    }

    /// Every exercise with a done set, in workout order, each once.
    public var exercises: [Exercise]
    /// The one record to name: the heaviest weight before reps before the estimated one-rep best,
    /// and of one kind the largest relative change. `nil` when there is none.
    public var bestRecord: PersonalRecordEvent?

    /// In how many exercises more was done.
    public var moreCount: Int { exercises.count { $0.outcome.isMore } }
    /// How many exercises could be compared. 0: say nothing about "more".
    public var comparedCount: Int {
        exercises.count { $0.outcome != .firstTime && $0.outcome != .notComparable }
    }

    public static func of(
        workout: WorkoutRecord,
        history: [WorkoutRecord],
        exercises library: [ExerciseRecord]
    ) -> WorkoutComparison {
        let loadTypes = LoadType.table(for: library)
        var seen: Set<UUID> = []
        var result: [Exercise] = []
        for entry in workout.orderedExercises {
            let id = entry.exerciseID
            guard seen.insert(id).inserted, let session = History.session(of: id, in: workout) else { continue }
            let previous = History.lastSession(
                of: id, planDayID: workout.planDayID, in: history, before: workout.startedAt, includeDeloads: false
            )?.session
            let outcome: Outcome
            if let previous {
                outcome = workout.isDeload
                    ? .notComparable
                    : compare(session, with: previous, loadType: loadTypes[id] ?? .unknownFallback)
            } else {
                outcome = .firstTime
            }
            result.append(Exercise(exerciseID: id, outcome: outcome))
        }
        let records = PersonalRecords.newRecords(in: workout, history: history, loadTypes: loadTypes)
        return WorkoutComparison(exercises: result, bestRecord: best(of: records))
    }

    private static func compare(
        _ session: ExerciseSession,
        with previous: ExerciseSession,
        loadType: LoadType
    ) -> Outcome {
        guard let weight = session.topWeightKg(loadType: loadType),
              let before = previous.topWeightKg(loadType: loadType)
        else { return .notComparable }
        if ProgressionEngine.isProgress(weight, over: before, loadType: loadType) { return .moreWeight }
        guard Units.isSameWeight(weight, before) else { return .less }
        func reps(_ session: ExerciseSession, at weight: Double) -> Int {
            session.scoredSets.filter { Units.isSameWeight($0.weightKg ?? .nan, weight) }
                .reduce(0) { $0 + ($1.reps ?? 0) }
        }
        let now = reps(session, at: weight)
        let then = reps(previous, at: before)
        if now > then { return .moreReps }
        return now < then ? .less : .same
    }

    static func best(of records: [PersonalRecordEvent]) -> PersonalRecordEvent? {
        func rank(_ kind: PersonalRecordKind) -> Int {
            switch kind {
            case .heaviestWeight: return 0
            case .bestRepsAtWeight: return 1
            case .bestE1RM: return 2
            }
        }
        func gain(_ event: PersonalRecordEvent) -> Double {
            event.oldValue > 0 ? abs(event.change) / event.oldValue : abs(event.change)
        }
        var best: PersonalRecordEvent?
        for event in records {
            guard let current = best else {
                best = event
                continue
            }
            if rank(event.kind) < rank(current.kind)
                || (rank(event.kind) == rank(current.kind) && gain(event) > gain(current)) {
                best = event
            }
        }
        return best
    }
}
