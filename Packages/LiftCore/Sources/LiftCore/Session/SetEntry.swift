import Foundation

// Session: entering the numbers of the next set (docs/DESIGN.md 5.1, 5.6 and 5.7).
//
// - A weight entered on an open normal set goes to every open normal set of the exercise, earlier ones too.
//   The weight of a warm-up, drop or failure set stays its own.
// - Reps belong to the one set they were entered on.
// - "Warm-up first" puts a warm-up after the warm-ups there are and before the first other set.
// - An offer that was taken ("Go up to 18 kg", "Too heavy? 14 kg") can be taken back while no set of the
//   exercise is done: the numbers of last time return.

extension WorkoutEditor {
    /// The open normal sets that take a weight entered on `setID`, without the set itself. Empty for a set that is not a
    /// normal set, and without the sets that hold this weight already.
    public static func setsTaking(weightKg: Double?, from setID: UUID, in workout: WorkoutRecord) -> [SetRecord] {
        guard let entry = workout.exercises.first(where: { $0.sets.contains { $0.id == setID } }),
              entry.sets.first(where: { $0.id == setID })?.type == .working
        else { return [] }
        return entry.orderedSets.filter { set in
            guard set.id != setID, !set.isDone, set.type == .working else { return false }
            switch (set.weightKg, weightKg) {
            case (nil, nil): return false
            case let (old?, new?): return !Units.isSameWeight(old, new)
            default: return true
            }
        }
    }

    /// Enters a weight on an open set; the other open normal sets of the exercise take it too.
    public static func enterWeight(_ weightKg: Double?, forSet setID: UUID, in workout: WorkoutRecord, now: Date) -> WorkoutRecord {
        let followers = setsTaking(weightKg: weightKg, from: setID, in: workout)
        return followers.reduce(updateSet(setID, in: workout, now: now) { $0.weightKg = weightKg }) { result, follower in
            updateSet(follower.id, in: result, now: now) { $0.weightKg = weightKg }
        }
    }

    /// "Save" in "change a set", when the open normal sets of the exercise take the new weight too: one step of Undo for
    /// all of them.
    public static func changeLoggedSetAndFollowers(
        _ setID: UUID, in logged: LoggedWorkout, rest: RestTimerState?, now: Date, _ edit: (inout SetRecord) -> Void
    ) -> LoggedWorkout {
        var result = changeLoggedSet(setID, in: logged, rest: rest, now: now, edit)
        func weight(in workout: WorkoutRecord) -> Double? {
            workout.exercises.lazy.flatMap(\.sets).first { $0.id == setID }?.weightKg
        }
        guard result != logged, let new = weight(in: result.workout) else { return result }
        if let old = weight(in: logged.workout), Units.isSameWeight(old, new) { return result }
        let followers = setsTaking(weightKg: new, from: setID, in: result.workout)
        for follower in followers {
            result.workout = updateSet(follower.id, in: result.workout, now: now) { $0.weightKg = new }
        }
        result.log.setFollowersOfLastStep(followers)
        return result
    }

    /// Adds a warm-up after the warm-ups of the exercise and before its first other set. It gets the numbers of the last
    /// warm-up of this exercise, here or in the history; without one a blank weight and the bottom of the rep range.
    /// - Returns: The workout and the id of the new set, or `nil` for an unknown exercise.
    public static func addWarmup(
        toExercise workoutExerciseID: UUID, in workout: WorkoutRecord, history: [WorkoutRecord], now: Date,
        idGenerator: () -> UUID = { UUID() }
    ) -> (workout: WorkoutRecord, setID: UUID)? {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }) else { return nil }
        let entry = workout.exercises[index]
        let ordered = entry.orderedSets
        let place = ordered.firstIndex { $0.type != .warmup } ?? ordered.count
        let like = ordered.last { $0.type == .warmup }
            ?? History.sessions(of: entry.exerciseID, in: history, before: workout.startedAt)
            .sorted { $0.date > $1.date }.lazy
            .compactMap { $0.sets.last { $0.type == .warmup } }.first
        let set = SetRecord(
            id: idGenerator(), order: 0, type: .warmup, weightKg: like?.weightKg, reps: like?.reps ?? entry.repMin,
            rir: nil, completedAt: nil, updatedAt: now
        )
        var sequence = ordered
        sequence.insert(set, at: place)
        for position in sequence.indices where sequence[position].order != position {
            sequence[position].order = position
            sequence[position].updatedAt = now
        }
        var result = workout
        result.exercises[index].sets = sequence
        result.exercises[index].updatedAt = now
        return (result, set.id)
    }

    /// Takes an offer back that ``applySuggestion(toExercise:in:now:)`` or ``acceptAlternative(forExercise:in:now:)`` took:
    /// the open normal sets get last time's weight and reps again. Nothing changes when no offer was taken or a set of the
    /// exercise is done.
    /// - Parameter startOrder: ``WorkoutLog/startOrder``: which entry is which when the exercise is listed twice.
    public static func withdrawOffer(
        forExercise workoutExerciseID: UUID, in workout: WorkoutRecord, history: [WorkoutRecord], startOrder: [UUID] = [], now: Date
    ) -> WorkoutRecord {
        guard let index = workout.exercises.firstIndex(where: { $0.id == workoutExerciseID }),
              workout.exercises[index].suggestionAccepted != nil, workout.exercises[index].doneSets.isEmpty
        else { return workout }
        let entry = workout.exercises[index]
        let reference = SessionPrefill.bases(of: workout, history: history, startOrder: startOrder)[index].reference
        let before = SessionPrefill.conservativeSets(plannedSets: entry.workingSets.count, suggestion: entry.suggestion, reference: reference)
            .filter { $0.type == .working }
        var result = workout
        for (position, set) in entry.workingSets.enumerated() where position < before.count {
            result = updateSet(set.id, in: result, now: now) {
                $0.weightKg = before[position].weightKg
                $0.reps = before[position].reps
            }
        }
        result.exercises[index].suggestionAccepted = nil
        result.exercises[index].updatedAt = now
        return result
    }
}

extension WorkoutExerciseRecord {
    /// The sets that count: warm-ups are left out ("17 sets").
    public var countedSets: [SetRecord] { orderedSets.filter { $0.type != .warmup } }

    /// Whether the normal set that is next has the weight of the suggested increase already, or goes beyond it. The
    /// sentence and the offer of the workout screen follow what the sets really hold: an increase that was moved out of
    /// the first two, or that came back with "Back to normal", is suggested but not taken.
    /// `true` when nothing is suggested that a set could take.
    public func holdsIncrease(loadType: LoadType) -> Bool {
        guard let suggestion, suggestion.isIncrease, let wanted = suggestion.weightKg,
              let set = workingSets.first(where: { !$0.isDone }) ?? workingSets.first
        else { return true }
        guard let held = set.weightKg else { return false }
        return Units.isSameWeight(held, wanted) || ProgressionEngine.isProgress(held, over: wanted, loadType: loadType)
    }
}

extension WorkoutRecord {
    /// How many sets that count there are, and how many of them are done.
    public var countedSetCount: Int { exercises.reduce(0) { $0 + $1.countedSets.count } }
    public var countedDoneSetCount: Int { exercises.reduce(0) { $0 + $1.countedSets.count(where: \.isDone) } }
}
