import Foundation

// Session: building a workout (ARCHITECTURE 3.2).
//
// A workout is built once, when it is started, and from then on it is edited with `WorkoutEditor`
// and closed with `WorkoutFinisher`. Everything here is a pure function over the canonical records:
// the caller passes `now` and an id generator, so the result is the same on every run.
//
// What "prefilled from last time" means (SPEC: "logging a set that matches the last one takes one
// tap"):
//
// - The session an exercise is prefilled from is the one its suggestion was computed from: the last
//   time it was done in the same plan day, else anywhere (rule 1), planned lighter weeks left out.
//   Prefill and suggestion therefore never contradict each other. An exercise that the workout
//   lists more than once is compared block by block when last time has as many blocks
//   (`ProgressionEngine.referenceSessions`).
// - Warm-up sets of that session are created again as warm-ups, with their weight and reps, before
//   the working sets. Drop and failure sets are not created again.
// - Then `plannedSets` working sets follow.
//   - When the suggestion is an increase (rules 2 and 3) that is within the two recommended per
//     workout (rule 7), or the lighter weight of a planned lighter week, every working set gets the
//     suggested weight and the bottom of the rep range.
//   - Otherwise working set i gets the weight and reps of working set i of that session. When that
//     session had fewer working sets than planned, the extra sets repeat its last working set.
//     This includes an increase beyond the two recommended ones: it is shown with its notice and
//     taken with `WorkoutEditor.applySuggestion`, never logged by the one tap that confirms a
//     prefilled set.
// - RIR is never prefilled and no set is marked done: both are for the lifter to enter.
// - With no history (rule 8) there are `plannedSets` working sets with a blank weight and the bottom
//   of the rep range, and no warm-up sets.

// MARK: - Prefill

/// The values of one set to create when an exercise is put into a workout.
struct PrefilledSet: Hashable, Sendable {
    /// The set type.
    var type: SetType
    /// The weight to show; `nil` leaves it blank.
    var weightKg: Double?
    /// The reps to show; `nil` leaves them blank.
    var reps: Int?
}

/// The rules that decide what the sets of an exercise are prefilled with. Shared by
/// ``WorkoutBuilder`` and ``WorkoutEditor`` so that both always agree.
enum SessionPrefill {
    /// The weight and reps a suggestion itself decides for every working set: only an increase and
    /// the lighter weight of a planned lighter week do, and only when they carry a weight. Any other
    /// suggestion leaves the sets to what was done last time.
    /// - Parameters:
    ///   - suggestion: The suggestion.
    ///   - beyondRecommended: Whether an increase beyond the two recommended per workout (rule 7,
    ///     ``Suggestion/exceedsRecommendedIncreases``) counts. `false` for everything the app does
    ///     by itself (the prefill); `true` only when the lifter takes the suggestion.
    static func target(of suggestion: Suggestion?, beyondRecommended: Bool = false) -> (weightKg: Double, reps: Int?)? {
        guard let suggestion, let weightKg = suggestion.weightKg, weightKg.isFinite else { return nil }
        if suggestion.reason == .deloadWeek, !suggestion.isIncrease { return (weightKg, suggestion.repsLow) }
        guard suggestion.isIncrease, beyondRecommended || !suggestion.exceedsRecommendedIncreases else { return nil }
        return (weightKg, suggestion.repsLow)
    }

    /// The **conservative** values for the sets of an exercise under a suggestion: the lighter
    /// weight of a planned lighter week, otherwise what was done last time, never an increase.
    /// The switches of a running workout ("not feeling well", lighter week) move sets only to
    /// these values, so that an increase reaches a set only when the entry is built or the lifter
    /// takes the suggestion.
    static func conservativeSets(plannedSets: Int, suggestion: Suggestion?, reference: ExerciseSession?) -> [PrefilledSet] {
        let lighterWeek = suggestion.flatMap { $0.reason == .deloadWeek && !$0.isIncrease ? $0 : nil }
        return sets(plannedSets: plannedSets, suggestion: lighterWeek, reference: reference, firstReps: suggestion?.repsLow)
    }

    /// The sets of an exercise at the start of a workout (see the rules at the top of this file).
    /// - Parameters:
    ///   - plannedSets: The number of working sets planned; read as at least 1.
    ///   - suggestion: The exercise's suggestion.
    ///   - reference: The session the suggestion was computed from; `nil` without history.
    static func sets(plannedSets: Int, suggestion: Suggestion?, reference: ExerciseSession?, firstReps: Int? = nil) -> [PrefilledSet] {
        let planned = max(1, plannedSets)
        guard let reference else {
            return Array(repeating: PrefilledSet(type: .working, weightKg: nil, reps: suggestion?.repsLow ?? firstReps), count: planned)
        }
        let warmups = reference.sets
            .filter { $0.type == .warmup }
            .map { PrefilledSet(type: .warmup, weightKg: $0.weightKg, reps: $0.reps) }
        if let target = target(of: suggestion) {
            let working = PrefilledSet(type: .working, weightKg: target.weightKg, reps: target.reps)
            return warmups + Array(repeating: working, count: planned)
        }
        let lastTime = reference.workingSets
        let working = (0..<planned).map { index -> PrefilledSet in
            let source = index < lastTime.count ? lastTime[index] : lastTime.last
            return PrefilledSet(type: .working, weightKg: source?.weightKg, reps: source?.reps)
        }
        return warmups + working
    }

    /// The sets of an exercise when a past workout is repeated: every done set of that workout, of
    /// every type, with its weight and reps. An exercise that had no done set gets `plannedSets`
    /// blank working sets.
    static func sets(repeating past: WorkoutExerciseRecord) -> [PrefilledSet] {
        let done = past.doneSets
        guard !done.isEmpty else {
            return Array(
                repeating: PrefilledSet(type: .working, weightKg: nil, reps: nil),
                count: max(1, past.plannedSets)
            )
        }
        return done.map { PrefilledSet(type: $0.type, weightKg: $0.weightKg, reps: $0.reps) }
    }

    /// Text with the white space around it removed, or `nil` when nothing is left. Used for the
    /// machine name or seat setting, so that an empty text is stored as "none".
    static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    /// Builds the workout exercise. Ids are drawn in a fixed order: the exercise's own id first,
    /// then one per set in set order.
    static func entry(
        exerciseID: UUID,
        order: Int,
        machine: String?,
        plannedSets: Int,
        repMin: Int,
        repMax: Int,
        restSeconds: Int,
        stepKg: Double,
        supersetGroup: Int?,
        isFromPlan: Bool,
        suggestion: Suggestion?,
        sets: [PrefilledSet],
        now: Date,
        idGenerator: () -> UUID
    ) -> WorkoutExerciseRecord {
        let id = idGenerator()
        let records = sets.enumerated().map { index, set in
            SetRecord(
                id: idGenerator(),
                order: index,
                type: set.type,
                weightKg: set.weightKg,
                reps: set.reps,
                rir: nil,
                completedAt: nil,
                updatedAt: now
            )
        }
        return WorkoutExerciseRecord(
            id: id,
            exerciseID: exerciseID,
            order: order,
            machine: nonEmpty(machine),
            plannedSets: max(1, plannedSets),
            repMin: min(repMin, repMax),
            repMax: max(repMin, repMax),
            restSeconds: max(0, restSeconds),
            stepKg: stepKg,
            supersetGroup: supersetGroup,
            isFromPlan: isFromPlan,
            suggestion: suggestion,
            suggestionAccepted: nil,
            sets: records,
            updatedAt: now
        )
    }

    /// What each entry of a workout is compared with, in the order of `workout.exercises`: the
    /// sessions the progression engine reads for it (same plan day first, else anywhere; planned
    /// lighter weeks left out; block by block for an exercise the workout lists more than once).
    /// - Parameters:
    ///   - workout: The workout.
    ///   - history: All workouts, in any order. Those started before the workout are read.
    ///   - startOrder: The entries in the order in which the workout began (``WorkoutLog/startOrder``),
    ///     when it was changed since: the blocks follow that order. Entries that are not in it come after.
    static func bases(
        of workout: WorkoutRecord, history: [WorkoutRecord], startOrder: [UUID] = []
    ) -> [ProgressionEngine.Basis] {
        let start = Dictionary(startOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = workout.exercises.indices.sorted { lhs, rhs in
            let left = (start[workout.exercises[lhs].id] ?? startOrder.count, workout.exercises[lhs].order, lhs)
            let right = (start[workout.exercises[rhs].id] ?? startOrder.count, workout.exercises[rhs].order, rhs)
            return left < right
        }
        let inOrder = ProgressionEngine.bases(
            for: ordered.map { workout.exercises[$0].exerciseID },
            planDayID: workout.planDayID, history: history, before: workout.startedAt
        )
        var result = Array(repeating: ProgressionEngine.Basis(reference: nil, previous: nil, comparedSameDay: false), count: ordered.count)
        for (position, index) in ordered.enumerated() { result[index] = inOrder[position] }
        return result
    }
}

// MARK: - WorkoutBuilder

/// Creates workouts: from a plan day, empty, or as a repeat of a past workout.
///
/// Every function is pure. It takes the current time and an id generator, returns a new
/// ``WorkoutRecord`` with status ``WorkoutStatus/open`` and never changes the plan, the library or
/// the history it is given. Every record it creates has `updatedAt == now`.
///
/// Ids are drawn from the generator in a fixed order: the workout's id, then for each exercise in
/// workout order its own id followed by the ids of its sets in set order.
public enum WorkoutBuilder {
    /// The number of working sets given to an exercise that is added outside the plan and has never
    /// been done, when the caller names no number.
    public static let defaultPlannedSets = 3

    /// Starts the workout of a plan day.
    ///
    /// The workout takes the plan day's id, name and colour, starts at `now` and holds one
    /// ``WorkoutExerciseRecord`` per plan item, in plan order (orders are numbered `0, 1, 2 …`):
    ///
    /// - **Effective values.** Rep range, rest time and weight step are the plan item's overrides
    ///   where it has them, else the exercise's own. They are captured in the workout, so later
    ///   edits of the plan do not change it. Planned sets are read as at least 1, a rep range that
    ///   is the wrong way round is swapped and a negative rest time becomes 0.
    /// - **Machine.** The exercise's remembered ``ExerciseRecord/machineSetting`` (blank text is
    ///   stored as `nil`).
    /// - **Superset.** The plan item's ``PlanItemRecord/supersetGroup``.
    /// - **Suggestion.** From ``ProgressionEngine``, with rule 7 (at most two increases recommended)
    ///   applied over the whole workout. ``WorkoutExerciseRecord/suggestionAccepted`` starts `nil`.
    /// - **Sets.** Prefilled as described at the top of this file: warm-up sets of last time, then
    ///   the planned working sets with the suggested weight (a recommended increase, or the lighter
    ///   week) or the weight and reps of the same set last time. An increase beyond the two
    ///   recommended ones (``Suggestion/exceedsRecommendedIncreases``) is **not** prefilled: its
    ///   sets hold last time's values and the lifter takes it with
    ///   ``WorkoutEditor/applySuggestion(toExercise:in:now:)``. RIR is `nil` and no set is done.
    ///   With no history the weight and reps are `nil`.
    /// - **The same exercise twice.** A plan day may list an exercise more than once (a heavy block
    ///   and a back-off block). Each occurrence is then compared with, and prefilled from, the
    ///   matching block of last time
    ///   (``ProgressionEngine/referenceSessions(for:planDayID:history:before:)``).
    ///
    /// A plan item whose exercise is not in `exercises` is left out: without the exercise there is
    /// no name to show and no values to take.
    ///
    /// - Parameters:
    ///   - planDay: The plan day to start.
    ///   - exercises: The exercise library.
    ///   - history: All workouts, in any order. Only finished ones started before `now` are read.
    ///   - now: The current time: the workout's start and the `updatedAt` of every record created.
    ///   - notFeelingWell: The "not feeling well" switch (rule 9: no increases).
    ///   - isDeload: `true` in a planned lighter week (see ``Schedule``).
    ///   - idGenerator: Supplies the ids of the new records; random ids by default.
    /// - Returns: The new open workout.
    public static func start(
        planDay: PlanDayRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        now: Date,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        unit: WeightUnit = .kg,
        idGenerator: () -> UUID = { UUID() }
    ) -> WorkoutRecord {
        let library = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let done = History.chronological(history, before: now)
        let workoutID = idGenerator()

        let planned = planDay.orderedItems.compactMap { item -> (item: PlanItemRecord, exercise: ExerciseRecord)? in
            library[item.exerciseID].map { (item, $0) }
        }
        let targets = planned.map { pair in
            var target = ProgressionTarget(exercise: pair.exercise, planItem: pair.item)
            target.unit = unit
            return target
        }
        let bases = ProgressionEngine.bases(
            for: targets.map(\.exerciseID), planDayID: planDay.id, history: done, before: now
        )
        // Rule 7 first: whether an increase is prefilled depends on its notice flag.
        let suggestions = ProgressionEngine.limitIncreases(
            zip(targets, bases).map { target, basis in
                ProgressionEngine.suggest(for: target, basis: basis, notFeelingWell: notFeelingWell, isDeload: isDeload)
            }
        )

        var entries: [WorkoutExerciseRecord] = []
        entries.reserveCapacity(planned.count)
        for (index, pair) in planned.enumerated() {
            let target = targets[index]
            let reference = bases[index].reference
            entries.append(
                SessionPrefill.entry(
                    exerciseID: pair.exercise.id,
                    order: index,
                    machine: pair.exercise.machineSetting,
                    plannedSets: target.effectivePlannedSets,
                    repMin: target.effectiveRepMin,
                    repMax: target.effectiveRepMax,
                    restSeconds: pair.item.restSeconds(for: pair.exercise),
                    stepKg: target.stepKg,
                    supersetGroup: pair.item.supersetGroup,
                    isFromPlan: true,
                    suggestion: suggestions[index],
                    sets: SessionPrefill.sets(
                        plannedSets: target.effectivePlannedSets,
                        suggestion: suggestions[index],
                        reference: reference
                    ),
                    now: now,
                    idGenerator: idGenerator
                )
            )
        }

        return WorkoutRecord(
            id: workoutID,
            planDayID: planDay.id,
            name: planDay.name,
            colorHex: planDay.colorHex,
            startedAt: now,
            status: .open,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload,
            exercises: entries,
            updatedAt: now
        )
    }

    /// Starts a workout that does not come from the plan: open, started at `now`, without a plan
    /// day and without exercises. Exercises are added with
    /// ``WorkoutEditor/addExercise(_:to:history:now:plannedSets:idGenerator:)``.
    ///
    /// - Parameters:
    ///   - name: The workout's name. LiftCore holds no user-facing text, so the caller supplies it.
    ///   - colorHex: The workout's colour as a hex string.
    ///   - now: The current time: the workout's start and its `updatedAt`.
    ///   - notFeelingWell: The "not feeling well" switch.
    ///   - isDeload: `true` in a planned lighter week.
    ///   - idGenerator: Supplies the workout's id; a random id by default.
    /// - Returns: The new open workout.
    public static func startEmpty(
        name: String,
        colorHex: String,
        now: Date,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        idGenerator: () -> UUID = { UUID() }
    ) -> WorkoutRecord {
        WorkoutRecord(
            id: idGenerator(),
            planDayID: nil,
            name: name,
            colorHex: colorHex,
            startedAt: now,
            status: .open,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload,
            updatedAt: now
        )
    }

    /// Starts a new workout with the same exercises as a past one, prefilled from that past workout.
    ///
    /// The new workout takes the past workout's plan day, name and colour and starts at `now`. Its
    /// notes, cardio and heart rate start empty. Each exercise of the past workout is created
    /// again, in the same order (numbered `0, 1, 2 …`):
    ///
    /// - **Captured values.** Planned sets, rep range, rest time, weight step, superset group and
    ///   ``WorkoutExerciseRecord/isFromPlan`` are copied from the past workout: this is the same
    ///   workout again, whatever the plan says today.
    /// - **Machine.** The exercise's remembered setting; when it has none, the machine noted in the
    ///   past workout.
    /// - **Sets.** One per **done** set of the past workout, of every type, with its weight and
    ///   reps. RIR is `nil` and no set is done. An exercise that had no done set gets its planned
    ///   number of blank working sets. Exercise notes are not copied.
    /// - **Suggestion.** Computed from the history as of `now`, with rule 7 applied, and stored for
    ///   display. It does **not** change the prefilled sets: they repeat the past workout. The user
    ///   takes it with ``WorkoutEditor/applySuggestion(toExercise:in:now:)``. The switches
    ///   (``WorkoutEditor/setNotFeelingWell(_:in:exercises:history:now:)``,
    ///   ``WorkoutEditor/setDeload(_:in:exercises:history:now:)``) never write an increase into
    ///   these sets either.
    ///
    /// An exercise that is not in `exercises` is left out.
    ///
    /// - Parameters:
    ///   - past: The workout to repeat. Its status is not checked.
    ///   - exercises: The exercise library.
    ///   - history: All workouts, in any order. Only finished ones started before `now` are read.
    ///   - now: The current time: the workout's start and the `updatedAt` of every record created.
    ///   - notFeelingWell: The "not feeling well" switch for the new workout (not copied from `past`).
    ///   - isDeload: `true` in a planned lighter week (not copied from `past`).
    ///   - idGenerator: Supplies the ids of the new records; random ids by default.
    /// - Returns: The new open workout.
    public static func repeatWorkout(
        past: WorkoutRecord,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        now: Date,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        unit: WeightUnit = .kg,
        idGenerator: () -> UUID = { UUID() }
    ) -> WorkoutRecord {
        let library = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let done = History.chronological(history, before: now)
        let workoutID = idGenerator()

        let repeated = past.orderedExercises.compactMap { entry -> (entry: WorkoutExerciseRecord, exercise: ExerciseRecord)? in
            library[entry.exerciseID].map { (entry, $0) }
        }
        let targets = repeated.map { pair in
            var target = ProgressionTarget(workoutExercise: pair.entry, loadType: pair.exercise.loadType)
            target.unit = unit
            return target
        }
        let suggestions = ProgressionEngine.suggestions(
            for: targets, planDayID: past.planDayID, history: done, before: now,
            notFeelingWell: notFeelingWell, isDeload: isDeload
        )

        var entries: [WorkoutExerciseRecord] = []
        entries.reserveCapacity(repeated.count)
        for (index, pair) in repeated.enumerated() {
            entries.append(
                SessionPrefill.entry(
                    exerciseID: pair.exercise.id,
                    order: index,
                    machine: SessionPrefill.nonEmpty(pair.exercise.machineSetting) ?? pair.entry.machine,
                    plannedSets: pair.entry.plannedSets,
                    repMin: pair.entry.repMin,
                    repMax: pair.entry.repMax,
                    restSeconds: pair.entry.restSeconds,
                    stepKg: pair.entry.stepKg,
                    supersetGroup: pair.entry.supersetGroup,
                    isFromPlan: pair.entry.isFromPlan,
                    suggestion: suggestions[index],
                    sets: SessionPrefill.sets(repeating: pair.entry),
                    now: now,
                    idGenerator: idGenerator
                )
            )
        }

        return WorkoutRecord(
            id: workoutID,
            planDayID: past.planDayID,
            name: past.name,
            colorHex: past.colorHex,
            startedAt: now,
            status: .open,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload,
            exercises: entries,
            updatedAt: now
        )
    }
}
