import Foundation

// Session: finishing a workout (ARCHITECTURE 3.2).
//
// SPEC: "The finish screen shows duration, sets, volume and new records. Sets not marked done are
// not saved, and the screen says so."
//
// `summary` is what the finish screen shows before the user confirms; `finish` is what happens when
// they do. Both read only the sets marked done, so the summary of a workout is the same before and
// after it is finished (apart from the count of sets that were dropped).

// MARK: - FinishSummary

/// What the finish screen shows about a workout.
public struct FinishSummary: Hashable, Sendable {
    /// How long the workout ran, in seconds: from its start to its end when it has one, otherwise
    /// to `now`. Never negative.
    public var duration: TimeInterval
    /// The sets marked done, by type.
    public var doneSets: SetCounts
    /// The training volume of the done sets in kg (``Volume``): warm-ups and assistance exercises
    /// do not count, and a set without a weight or reps adds nothing.
    public var volumeKg: Double
    /// The records set in this workout (``PersonalRecords/newRecords(in:history:loadTypes:)``), in
    /// workout order. First times are not records.
    public var newRecords: [PersonalRecordEvent]
    /// The number of sets that are **not** marked done. They are not saved: finishing the workout
    /// removes them, and the screen has to say so.
    public var notDoneSetCount: Int
    /// The ``WorkoutExerciseRecord/id`` of every exercise without a single done set, in workout
    /// order. Finishing the workout removes these exercises.
    public var exercisesWithoutDoneSets: [UUID]
    /// The number of exercises with at least one done set.
    public var doneExerciseCount: Int

    /// `true` when at least one set is marked done. When `false`, finishing leaves a workout without
    /// exercises; the app may offer to discard it instead.
    public var hasDoneSets: Bool { doneSets.total > 0 }

    /// Creates a summary. Normally produced by ``WorkoutFinisher/summary(of:exercises:history:now:)``.
    public init(
        duration: TimeInterval,
        doneSets: SetCounts,
        volumeKg: Double,
        newRecords: [PersonalRecordEvent],
        notDoneSetCount: Int,
        exercisesWithoutDoneSets: [UUID],
        doneExerciseCount: Int
    ) {
        self.duration = duration
        self.doneSets = doneSets
        self.volumeKg = volumeKg
        self.newRecords = newRecords
        self.notDoneSetCount = notDoneSetCount
        self.exercisesWithoutDoneSets = exercisesWithoutDoneSets
        self.doneExerciseCount = doneExerciseCount
    }
}

// MARK: - FinishResult

/// The result of ``WorkoutFinisher/finish(_:now:)``.
public struct FinishResult: Hashable, Sendable {
    /// The finished workout: status ``WorkoutStatus/done``, only done sets, only exercises that
    /// have sets.
    public var workout: WorkoutRecord
    /// The machine name or seat setting to remember per exercise: ``ExerciseRecord/id`` →
    /// text. The caller writes each one to ``ExerciseRecord/machineSetting``. Only exercises that
    /// stay in the workout and have a machine text are listed; when an exercise occurs twice, the
    /// later entry wins.
    public var machineSettings: [UUID: String]
    /// The number of sets that were removed because they were not marked done.
    public var droppedSetCount: Int
    /// The ``WorkoutExerciseRecord/id`` of every exercise that was removed because no set was
    /// left, in workout order.
    public var removedWorkoutExerciseIDs: [UUID]

    /// Creates the result.
    public init(
        workout: WorkoutRecord,
        machineSettings: [UUID: String],
        droppedSetCount: Int,
        removedWorkoutExerciseIDs: [UUID]
    ) {
        self.workout = workout
        self.machineSettings = machineSettings
        self.droppedSetCount = droppedSetCount
        self.removedWorkoutExerciseIDs = removedWorkoutExerciseIDs
    }
}

// MARK: - WorkoutFinisher

/// Finishes a workout and describes it for the finish screen. Pure functions.
public enum WorkoutFinisher {
    /// The numbers of the finish screen.
    ///
    /// Works for an open workout (before ``finish(_:now:)``) and for a finished one, where the
    /// duration is the stored one and nothing is left to drop.
    /// - Parameters:
    ///   - workout: The workout.
    ///   - exercises: The exercise library (for the load types; an exercise that is not in it is
    ///     read as ``LoadType/total``, as everywhere in ``Volume`` and ``PersonalRecords``).
    ///   - history: All workouts, in any order; it may contain `workout` itself. Records are
    ///     compared with the finished workouts started before this one.
    ///   - now: The current time, for the duration of a workout that has no end yet.
    public static func summary(
        of workout: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        now: Date
    ) -> FinishSummary {
        let loadTypes = LoadType.table(for: exercises)
        let ordered = workout.orderedExercises
        let withoutDoneSets = ordered.filter { $0.doneSets.isEmpty }.map(\.id)
        return FinishSummary(
            duration: workout.elapsed(at: now),
            doneSets: Volume.setCounts(of: workout),
            volumeKg: Volume.volume(of: workout, loadTypes: loadTypes),
            newRecords: PersonalRecords.newRecords(in: workout, history: history, loadTypes: loadTypes),
            notDoneSetCount: workout.notDoneSetCount,
            exercisesWithoutDoneSets: withoutDoneSets,
            doneExerciseCount: ordered.count - withoutDoneSets.count
        )
    }

    /// Finishes a workout.
    ///
    /// - **Sets that are not marked done are removed** (SPEC: they are not saved). The sets that
    ///   stay keep their `order`.
    /// - **Exercises left without sets are removed**, whether their sets were just dropped or they
    ///   never had any: an exercise on which nothing was done is not part of what was trained, and
    ///   leaving it would show an empty entry in the history.
    /// - The status becomes ``WorkoutStatus/done``. The end time is `now`; a workout that was
    ///   already done and has an end time keeps it, so editing a past workout and saving it again
    ///   does not move its end. The end is never before the start.
    /// - ``WorkoutExerciseRecord/suggestionAccepted`` that is still `nil` is filled in where it can
    ///   be told: when the suggestion carries a weight and working sets with a weight were done, it
    ///   is `true` if one of them was done at the suggested weight, else `false`. An answer the
    ///   user gave (``WorkoutEditor/applySuggestion(toExercise:in:now:)``) is never overwritten.
    /// - The machine settings to remember are returned; the library is not touched here.
    ///
    /// `updatedAt` becomes `now` on the workout and on every exercise that lost a set or whose
    /// `suggestionAccepted` was filled in. Sets are not touched.
    ///
    /// A workout without any done set ends up done and empty. Whether to discard it instead is the
    /// caller's decision (see ``FinishSummary/hasDoneSets``).
    /// - Parameters:
    ///   - workout: The workout to finish: the open workout, or a past one after editing.
    ///   - now: The current time.
    /// - Returns: The finished workout, the machine settings to remember and what was removed.
    public static func finish(_ workout: WorkoutRecord, now: Date) -> FinishResult {
        var result = workout
        var dropped = 0
        var kept: [WorkoutExerciseRecord] = []
        let removed = workout.orderedExercises.filter { $0.doneSets.isEmpty }.map(\.id)

        for exercise in workout.exercises {
            var entry = exercise
            let before = entry.sets.count
            entry.sets.removeAll { !$0.isDone }
            dropped += before - entry.sets.count
            guard !entry.sets.isEmpty else { continue }
            var changed = entry.sets.count != before
            if entry.suggestionAccepted == nil, let accepted = suggestionWasFollowed(in: entry) {
                entry.suggestionAccepted = accepted
                changed = true
            }
            if changed { entry.updatedAt = now }
            kept.append(entry)
        }

        result.exercises = kept
        result.status = .done
        if !(workout.isDone && workout.endedAt != nil) {
            result.endedAt = max(now, workout.startedAt)
        }
        result.updatedAt = now

        var machines: [UUID: String] = [:]
        for entry in result.orderedExercises {
            if let machine = SessionPrefill.nonEmpty(entry.machine) {
                machines[entry.exerciseID] = machine
            }
        }
        return FinishResult(
            workout: result,
            machineSettings: machines,
            droppedSetCount: dropped,
            removedWorkoutExerciseIDs: removed
        )
    }

    // MARK: Internals

    /// Whether the done working sets of an exercise followed its suggestion's weight: `nil` when
    /// that cannot be told (no suggestion, a suggestion without a weight, or no done working set
    /// with a weight).
    private static func suggestionWasFollowed(in exercise: WorkoutExerciseRecord) -> Bool? {
        guard let suggested = exercise.suggestion?.weightKg, suggested.isFinite else { return nil }
        let weights = exercise.doneWorkingSets.compactMap(\.weightKg).filter(\.isFinite)
        guard !weights.isEmpty else { return nil }
        return weights.contains { Units.isSameWeight($0, suggested) }
    }
}
