import Foundation

// MARK: - ProgressionTarget

/// What the lifter is aiming at for one exercise **now**: the targets in force for the workout that
/// is being started. The last session is judged against these values (not against the targets that
/// applied when it was logged), so the reason line always matches the numbers on screen.
public struct ProgressionTarget: Hashable, Sendable {
    /// The exercise.
    public var exerciseID: UUID
    /// How the exercise's weight is read. For ``LoadType/assistance`` less weight is progress.
    public var loadType: LoadType
    /// The number of working sets planned. A value below 1 is read as 1.
    public var plannedSets: Int
    /// Bottom of the rep range.
    public var repMin: Int
    /// Top of the rep range.
    public var repMax: Int
    /// The weight step in kg.
    public var stepKg: Double
    /// The unit the lifter loads in: in lb an increase or a lighter week moves by the pound plate
    /// pair (``WeightSteps``), so that no suggestion is a weight no plates can make.
    public var unit: WeightUnit = .kg

    /// Creates a target from explicit values.
    public init(exerciseID: UUID, loadType: LoadType, plannedSets: Int, repMin: Int, repMax: Int, stepKg: Double) {
        self.exerciseID = exerciseID
        self.loadType = loadType
        self.plannedSets = plannedSets
        self.repMin = repMin
        self.repMax = repMax
        self.stepKg = stepKg
    }

    /// The target of a plan item: the item's overrides where it has them, else the exercise's own
    /// rep range and step.
    /// - Parameters:
    ///   - exercise: The exercise the item refers to.
    ///   - planItem: The plan item.
    public init(exercise: ExerciseRecord, planItem: PlanItemRecord) {
        self.init(
            exerciseID: exercise.id,
            loadType: exercise.loadType,
            plannedSets: planItem.plannedSets,
            repMin: planItem.repMin(for: exercise),
            repMax: planItem.repMax(for: exercise),
            stepKg: planItem.stepKg(for: exercise)
        )
    }

    /// The target of an exercise outside the plan: the exercise's own rep range and step.
    /// - Parameters:
    ///   - exercise: The exercise.
    ///   - plannedSets: The number of working sets intended.
    public init(exercise: ExerciseRecord, plannedSets: Int) {
        self.init(
            exerciseID: exercise.id,
            loadType: exercise.loadType,
            plannedSets: plannedSets,
            repMin: exercise.repMin,
            repMax: exercise.repMax,
            stepKg: exercise.stepKg
        )
    }

    /// The target captured in a workout exercise (the effective values stored when the workout
    /// started).
    /// - Parameters:
    ///   - workoutExercise: The workout exercise.
    ///   - loadType: The load type of its exercise.
    public init(workoutExercise: WorkoutExerciseRecord, loadType: LoadType) {
        self.init(
            exerciseID: workoutExercise.exerciseID,
            loadType: loadType,
            plannedSets: workoutExercise.plannedSets,
            repMin: workoutExercise.repMin,
            repMax: workoutExercise.repMax,
            stepKg: workoutExercise.stepKg
        )
    }

    /// The number of planned sets the engine works with: ``plannedSets``, but at least 1.
    public var effectivePlannedSets: Int { max(1, plannedSets) }

    /// The bottom of the rep range the engine works with (the smaller of the two bounds).
    public var effectiveRepMin: Int { min(repMin, repMax) }

    /// The top of the rep range the engine works with (the larger of the two bounds).
    public var effectiveRepMax: Int { max(repMin, repMax) }
}

// MARK: - SessionAssessment

/// The facts about one session that the progression rules are decided on.
///
/// ### Definitions
/// - **Counted sets** are the sets of type ``SetType/working`` that are marked done. Warm-up, drop
///   and failure sets and sets not marked done do not exist for progression.
/// - The **reference weight** is the heaviest weight among the counted sets (for
///   ``LoadType/assistance`` the lowest: least assistance).
/// - The **top sets** are the counted sets done at the reference weight. Reps are judged on the top
///   sets only: lighter working sets (a ramp-up set, a back-off set) are done sets, so they are not
///   "missing", but their reps say nothing about how the reference weight went. When no counted set
///   has a weight, every counted set is a top set.
/// - The **lowest RIR** (rules 2, 4 and 6) is taken over **all** counted sets, lighter ones
///   included: SPEC says "the lowest RIR", and a working set that ended at failure says the session
///   was hard whatever was on the bar.
/// - Completeness (rule 5) is judged on **all** counted sets: a missing weight, reps or RIR on any
///   of them is reported. A value that is not a finite number (NaN, infinity) is a missing value.
public struct SessionAssessment: Hashable, Sendable {
    /// The number of counted sets (done working sets, at any weight).
    public let doneSets: Int
    /// The number of planned working sets the session is judged against (at least 1).
    public let plannedSets: Int
    /// The reference weight in kg, or `nil` when no counted set has a weight.
    public let referenceWeightKg: Double?
    /// The number of top sets (counted sets at the reference weight).
    public let topSets: Int
    /// The number of top sets whose reps reached the top of the rep range.
    public let setsAtTop: Int
    /// The top of the rep range the sets are judged against.
    public let topReps: Int
    /// The lowest RIR recorded on a counted set (at any weight), or `nil` when no counted set has
    /// one. A blank RIR is never read as 0, and an RIR that is not a finite number is not an RIR.
    public let lowestRIR: Double?
    /// The number of counted sets without an RIR (blank, or not a finite number).
    public let missingRIR: Int
    /// The number of counted sets without a weight (blank, or not a finite number).
    public let missingWeight: Int
    /// The number of counted sets without reps.
    public let missingReps: Int

    /// `true` when fewer working sets were done than planned.
    public var hasMissingSets: Bool { doneSets < plannedSets }

    /// `true` when nothing is missing: all planned sets done, each with weight, reps and RIR.
    public var isComplete: Bool {
        !hasMissingSets && missingRIR == 0 && missingWeight == 0 && missingReps == 0
    }

    /// `true` when at least as many top sets as planned reached the top of the rep range ("every
    /// planned working set reached the top of the rep range").
    public var allPlannedSetsAtTop: Bool { setsAtTop >= plannedSets }
}

// MARK: - ProgressionEngine

/// Decides what to suggest lifting next (SPEC "Progression rules" 1–9). The app suggests and the
/// user decides: nothing here changes a logged value.
///
/// ### How a suggestion is made
/// 1. **Rule 1 (which session):** the reference session is the last session of the exercise in a
///    workout of the same plan day; if there is none, the last session anywhere
///    (``History/lastSession(of:planDayID:in:before:includeDeloads:)``). Only finished workouts
///    count, a session needs at least one done working set, and workouts of a planned lighter week
///    are skipped.
/// 2. **Rule 8:** no reference session → ``SuggestionKind/firstTime``, weight blank, reason
///    ``SuggestionReason/noHistory``.
/// 3. **Lighter week:** when `isDeload` is on → ``deloadWeight(from:stepKg:loadType:)``, reason
///    ``SuggestionReason/deloadWeek``, never an increase.
/// 4. The session is assessed (``SessionAssessment``) and the first rule that applies decides:
///    1. **Rule 6:** the lowest recorded RIR (of any done working set) is below 2 **and** the
///       reference weight was itself a progression step over the session before it (the one before
///       it in ``History``'s order of workouts, so two workouts started at the same instant are
///       still told apart) → keep the weight, offer the previous weight
///       in ``Suggestion/alternativeWeightKg``, reason ``SuggestionReason/increaseTooHard(lowestRIR:)``.
///    2. **Rule 4:** the lowest recorded RIR is below 2 → keep, ``SuggestionReason/lowRIR(lowestRIR:)``.
///    3. **Rule 5:** something is missing → keep, and the reason names it. Checked in this order:
///       fewer done working sets than planned (``SuggestionReason/missingSets(done:planned:)``),
///       a weight (``SuggestionReason/missingWeight(missing:sets:)``), reps
///       (``SuggestionReason/missingReps(missing:sets:)``), an RIR
///       (``SuggestionReason/missingRIR(missing:sets:)``).
///    4. Fewer top sets than planned reached the top of the rep range → keep,
///       ``SuggestionReason/repsBelowTop(setsAtTop:sets:topReps:)``.
///    5. **Rule 2:** otherwise every planned working set reached the top and the lowest RIR is 2 or
///       more → one step (``increasedWeight(from:stepKg:loadType:)``), reason
///       ``SuggestionReason/allSetsAtTop(sets:topReps:lowestRIR:)``.
///       **Rule 9:** with "not feeling well" on, that increase is replaced by keeping the weight
///       with reason ``SuggestionReason/notFeelingWell``.
///
/// A recorded RIR below 2 is checked before missing data because it settles the answer whatever the
/// missing values were; missing data is reported when it is what stands in the way.
///
/// ### Target reps
/// - **Rule 3:** after an increase both ``Suggestion/repsLow`` and ``Suggestion/repsHigh`` are the
///   bottom of the rep range.
/// - Otherwise they are the rep range (aim for the top).
///
/// ### Weights
/// The suggested weight is the logged reference weight, or whole steps away from it. It is never
/// snapped to a grid that starts at zero: a machine whose stack runs 7, 12, 17 kg with a 5 kg step
/// goes from 12 to 17, not to 15.
public enum ProgressionEngine {
    /// Rule 7: the number of increases recommended per workout.
    public static let recommendedMaxIncreases = 2

    /// Rules 2, 4 and 6: an increase needs a lowest RIR of at least this; below it the weight is kept.
    public static let minimumRIRForIncrease: Double = 2

    /// The share of the weight taken off in a planned lighter week (10 %).
    public static let deloadFraction: Double = 0.10

    // MARK: Suggesting

    /// The suggestion for one exercise, computed from the workout history (rules 1–6, 8, 9 and the
    /// lighter week). Rule 7 looks at a whole workout: apply ``limitIncreases(_:max:)`` to the
    /// suggestions of all exercises, or use
    /// ``suggestions(for:planDayID:history:before:notFeelingWell:isDeload:maxIncreases:)``.
    /// - Parameters:
    ///   - target: The exercise and the targets in force now.
    ///   - planDayID: The plan day of the workout being started; `nil` for a workout outside the plan.
    ///   - workouts: All workouts, in any order. Only finished ones are used.
    ///   - date: Only workouts started before this instant are history. Pass `now` when starting a
    ///     workout, or an open workout's own start to recompute its suggestions.
    ///   - notFeelingWell: The "not feeling well" switch (rule 9).
    ///   - isDeload: `true` in a planned lighter week.
    public static func suggest(
        for target: ProgressionTarget,
        planDayID: UUID?,
        history workouts: [WorkoutRecord],
        before date: Date,
        notFeelingWell: Bool = false,
        isDeload: Bool = false
    ) -> Suggestion {
        // Rule 6 looks one session further back along the same chain.
        let pair = History.lastTwoSessions(
            of: target.exerciseID, planDayID: planDayID, in: workouts, before: date, includeDeloads: false
        )
        return suggest(
            for: target,
            reference: pair?.match.session,
            previous: pair?.previous,
            comparedSameDay: pair?.match.isSamePlanDay ?? false,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload
        )
    }

    /// The suggestion for one exercise from sessions that were already looked up. This is the rule
    /// engine itself; ``suggest(for:planDayID:history:before:notFeelingWell:isDeload:)`` only adds
    /// the lookup.
    /// - Parameters:
    ///   - target: The exercise and the targets in force now.
    ///   - reference: The session to compare with (rule 1), or `nil` when there is no history.
    ///   - previous: The session before `reference` in the same lookup, if any (used by rule 6).
    ///   - comparedSameDay: Whether `reference` is from the same plan day.
    ///   - notFeelingWell: The "not feeling well" switch (rule 9).
    ///   - isDeload: `true` in a planned lighter week.
    public static func suggest(
        for target: ProgressionTarget,
        reference: ExerciseSession?,
        previous: ExerciseSession?,
        comparedSameDay: Bool,
        notFeelingWell: Bool = false,
        isDeload: Bool = false
    ) -> Suggestion {
        let repMin = target.effectiveRepMin
        let repMax = target.effectiveRepMax

        // Rule 8.
        guard let reference else {
            return Suggestion(kind: .firstTime, weightKg: nil, repsLow: repMin, repsHigh: repMax, reason: .noHistory)
        }

        let assessment = assess(reference, against: target)
        let weight = assessment.referenceWeightKg

        func hold(_ reason: SuggestionReason, weightKg: Double?, alternative: Double? = nil) -> Suggestion {
            Suggestion(
                kind: .hold,
                weightKg: weightKg,
                repsLow: repMin,
                repsHigh: repMax,
                reason: reason,
                alternativeWeightKg: alternative,
                basedOnWorkoutID: reference.workoutID,
                comparedSameDay: comparedSameDay
            )
        }

        // Planned lighter week: lighter weight, same reps, never an increase.
        if isDeload {
            let lighter = weight.map { deloadWeight(from: $0, stepKg: WeightSteps.stepKg(target.stepKg, unit: target.unit), loadType: target.loadType) }
            return hold(.deloadWeek, weightKg: lighter)
        }

        // Rules 6 and 4: a recorded RIR below 2 keeps the weight.
        if let lowestRIR = assessment.lowestRIR, lowestRIR < minimumRIRForIncrease {
            if let weight,
               let previousWeight = previous?.referenceWeightKg(loadType: target.loadType),
               isProgress(weight, over: previousWeight, loadType: target.loadType) {
                return hold(.increaseTooHard(lowestRIR: lowestRIR), weightKg: weight, alternative: previousWeight)
            }
            return hold(.lowRIR(lowestRIR: lowestRIR), weightKg: weight)
        }

        // Rule 5: say exactly what is missing.
        if assessment.hasMissingSets {
            return hold(.missingSets(done: assessment.doneSets, planned: assessment.plannedSets), weightKg: weight)
        }
        if assessment.missingWeight > 0 {
            return hold(.missingWeight(missing: assessment.missingWeight, sets: assessment.doneSets), weightKg: weight)
        }
        if assessment.missingReps > 0 {
            return hold(.missingReps(missing: assessment.missingReps, sets: assessment.doneSets), weightKg: weight)
        }
        if assessment.missingRIR > 0 {
            return hold(.missingRIR(missing: assessment.missingRIR, sets: assessment.doneSets), weightKg: weight)
        }

        // Nothing is missing from here on, so there is a weight and every counted set has an RIR.
        guard let weight, let lowestRIR = assessment.lowestRIR else {
            return hold(.unspecified, weightKg: weight)
        }

        guard assessment.allPlannedSetsAtTop else {
            return hold(
                .repsBelowTop(setsAtTop: assessment.setsAtTop, sets: assessment.plannedSets, topReps: repMax),
                weightKg: weight
            )
        }

        // Rule 2: the step is earned.
        let earned = SuggestionReason.allSetsAtTop(sets: assessment.plannedSets, topReps: repMax, lowestRIR: lowestRIR)

        // Rule 9: not feeling well hides the increase.
        if notFeelingWell {
            return hold(.notFeelingWell, weightKg: weight)
        }

        // The step cannot be taken (assistance already at 0, or no usable step): keep the weight.
        guard let next = increasedWeight(from: weight, stepKg: WeightSteps.stepKg(target.stepKg, unit: target.unit), loadType: target.loadType) else {
            return hold(earned, weightKg: weight)
        }

        // Rule 3: after an increase aim for the bottom of the rep range.
        return Suggestion(
            kind: .increase,
            weightKg: next,
            repsLow: repMin,
            repsHigh: repMin,
            reason: earned,
            basedOnWorkoutID: reference.workoutID,
            comparedSameDay: comparedSameDay
        )
    }

    /// The suggestions for all exercises of a workout, in workout order, with rule 7 applied.
    ///
    /// An exercise that is listed more than once is judged **block by block** when it was done the
    /// same number of times in its reference workout (see
    /// ``referenceSessions(for:planDayID:history:before:)``): the heavy block and the back-off
    /// block each get their own suggestion. Otherwise every occurrence gets the suggestion of
    /// ``suggest(for:planDayID:history:before:notFeelingWell:isDeload:)``.
    /// - Parameters:
    ///   - targets: One target per exercise, in workout order.
    ///   - planDayID: The plan day of the workout being started; `nil` outside the plan.
    ///   - workouts: All workouts, in any order.
    ///   - date: Only workouts started before this instant are history.
    ///   - notFeelingWell: The "not feeling well" switch (rule 9).
    ///   - isDeload: `true` in a planned lighter week.
    ///   - maxIncreases: The number of increases recommended per workout (rule 7); 2 by default.
    /// - Returns: One suggestion per target, in the same order.
    public static func suggestions(
        for targets: [ProgressionTarget],
        planDayID: UUID?,
        history workouts: [WorkoutRecord],
        before date: Date,
        notFeelingWell: Bool = false,
        isDeload: Bool = false,
        maxIncreases: Int = recommendedMaxIncreases
    ) -> [Suggestion] {
        let bases = bases(for: targets.map(\.exerciseID), planDayID: planDayID, history: workouts, before: date)
        let suggestions = zip(targets, bases).map { target, basis in
            suggest(for: target, basis: basis, notFeelingWell: notFeelingWell, isDeload: isDeload)
        }
        return limitIncreases(suggestions, max: maxIncreases)
    }

    // MARK: Rule 1 for a whole workout

    /// The session each exercise of a workout is compared with (rule 1), in workout order: the
    /// session its suggestion is computed from and its sets are prefilled from.
    ///
    /// For an exercise listed once this is
    /// ``History/lastSession(of:planDayID:in:before:includeDeloads:)`` without lighter weeks.
    ///
    /// An exercise listed **more than once** (a heavy block and a back-off block in one plan day)
    /// is compared block by block: occurrence *k* is compared with the *k*-th occurrence of the
    /// exercise in the reference workout (``History/blocks(of:in:)``), provided the exercise was
    /// done there exactly as many times as it is listed now. When the counts differ there is no
    /// way to tell which block belongs to which, so every occurrence is compared with the merged
    /// session, as if the exercise were listed once.
    /// - Parameters:
    ///   - exerciseIDs: The exercise of each entry of the workout, in workout order.
    ///   - planDayID: The plan day of the workout; `nil` outside the plan.
    ///   - workouts: All workouts, in any order. Only finished ones are used.
    ///   - date: Only workouts started before this instant are history.
    /// - Returns: One element per entry, in the same order; `nil` where the exercise has no history.
    public static func referenceSessions(
        for exerciseIDs: [UUID],
        planDayID: UUID?,
        history workouts: [WorkoutRecord],
        before date: Date
    ) -> [SessionMatch?] {
        bases(for: exerciseIDs, planDayID: planDayID, history: workouts, before: date).map { basis in
            basis.reference.map { SessionMatch(session: $0, isSamePlanDay: basis.comparedSameDay) }
        }
    }

    /// What one entry of a workout is judged on: the sessions the rule engine reads.
    struct Basis: Hashable, Sendable {
        /// The session to compare with (rule 1); `nil` without history.
        var reference: ExerciseSession?
        /// The session before it along the same lookup (rule 6).
        var previous: ExerciseSession?
        /// Whether `reference` is from the same plan day.
        var comparedSameDay: Bool
    }

    /// The basis of each entry of a workout, in workout order (see
    /// ``referenceSessions(for:planDayID:history:before:)`` for the block rule).
    static func bases(
        for exerciseIDs: [UUID],
        planDayID: UUID?,
        history workouts: [WorkoutRecord],
        before date: Date
    ) -> [Basis] {
        let done = History.chronological(workouts, before: date)
        var total: [UUID: Int] = [:]
        for id in exerciseIDs { total[id, default: 0] += 1 }
        var pairs: [UUID: History.SessionPair?] = [:]
        var seen: [UUID: Int] = [:]
        return exerciseIDs.map { id in
            let occurrence = seen[id, default: 0]
            seen[id] = occurrence + 1
            let pair: History.SessionPair?
            if let known = pairs[id] {
                pair = known
            } else {
                pair = History.lastTwoSessions(
                    of: id, planDayID: planDayID, in: done, before: date, includeDeloads: false
                )
                pairs[id] = .some(pair)
            }
            guard let pair else { return Basis(reference: nil, previous: nil, comparedSameDay: false) }
            let occurrences = total[id] ?? 1
            var basis = Basis(
                reference: pair.match.session, previous: pair.previous, comparedSameDay: pair.match.isSamePlanDay
            )
            guard occurrences > 1 else { return basis }
            let blocks = History.blocks(of: id, in: pair.workout)
            guard blocks.count == occurrences else { return basis }
            basis.reference = blocks[occurrence]
            if let previousWorkout = pair.previousWorkout {
                let previousBlocks = History.blocks(of: id, in: previousWorkout)
                if previousBlocks.count == occurrences { basis.previous = previousBlocks[occurrence] }
            }
            return basis
        }
    }

    /// The suggestion for an entry from its basis.
    static func suggest(
        for target: ProgressionTarget,
        basis: Basis,
        notFeelingWell: Bool,
        isDeload: Bool
    ) -> Suggestion {
        suggest(
            for: target,
            reference: basis.reference,
            previous: basis.previous,
            comparedSameDay: basis.comparedSameDay,
            notFeelingWell: notFeelingWell,
            isDeload: isDeload
        )
    }

    // MARK: Rule 7

    /// Rule 7: recommends at most `max` increases per workout. The first `max` increases **in
    /// workout order** are kept as they are; every later increase stays an increase (it is still
    /// allowed) but gets ``Suggestion/exceedsRecommendedIncreases`` set, so the UI can show a
    /// notice. Workout order has priority because the first exercises of a workout are the big
    /// lifts, done fresh.
    ///
    /// The flag is recomputed for every element: suggestions that are not increases, and the first
    /// `max` increases, have it cleared. Applying the function twice changes nothing.
    /// - Parameters:
    ///   - suggestions: The suggestions of one workout, in workout order.
    ///   - max: The number of increases recommended; 2 by default. A negative value is read as 0.
    /// - Returns: The same suggestions in the same order, with the flag set.
    public static func limitIncreases(_ suggestions: [Suggestion], max: Int = recommendedMaxIncreases) -> [Suggestion] {
        let limit = Swift.max(0, max)
        var increases = 0
        return suggestions.map { suggestion in
            var result = suggestion
            if suggestion.isIncrease {
                increases += 1
                result.exceedsRecommendedIncreases = increases > limit
            } else {
                result.exceedsRecommendedIncreases = false
            }
            return result
        }
    }

    /// Rule 7 applied to the suggestions stored on the exercises of a workout. The exercises are
    /// looked at in ``WorkoutExerciseRecord/order``; exercises without a suggestion are skipped.
    /// The array is returned in its original order and only the flag changes (`updatedAt` is left
    /// alone: the caller decides whether this is an edit).
    /// - Parameters:
    ///   - exercises: The exercises of one workout.
    ///   - max: The number of increases recommended; 2 by default.
    public static func limitIncreases(
        in exercises: [WorkoutExerciseRecord],
        max: Int = recommendedMaxIncreases
    ) -> [WorkoutExerciseRecord] {
        let limit = Swift.max(0, max)
        let workoutOrder = exercises.indices.sorted { lhs, rhs in
            exercises[lhs].order == exercises[rhs].order ? lhs < rhs : exercises[lhs].order < exercises[rhs].order
        }
        var result = exercises
        var increases = 0
        for index in workoutOrder {
            guard var suggestion = result[index].suggestion else { continue }
            if suggestion.isIncrease {
                increases += 1
                suggestion.exceedsRecommendedIncreases = increases > limit
            } else {
                suggestion.exceedsRecommendedIncreases = false
            }
            result[index].suggestion = suggestion
        }
        return result
    }

    // MARK: Assessing a session

    /// The facts about a session that the rules are decided on (see ``SessionAssessment`` for the
    /// definitions).
    /// - Parameters:
    ///   - session: The session to assess.
    ///   - target: The targets to judge it against.
    public static func assess(_ session: ExerciseSession, against target: ProgressionTarget) -> SessionAssessment {
        let counted = session.workingSets
        let referenceWeight = session.referenceWeightKg(loadType: target.loadType)
        let topSets = counted.filter { set in
            guard let referenceWeight else { return true }
            return set.weightKg.map { Units.isSameWeight($0, referenceWeight) } ?? false
        }
        let topReps = target.effectiveRepMax
        return SessionAssessment(
            doneSets: counted.count,
            plannedSets: target.effectivePlannedSets,
            referenceWeightKg: referenceWeight,
            topSets: topSets.count,
            setsAtTop: topSets.count { ($0.reps ?? Int.min) >= topReps },
            topReps: topReps,
            lowestRIR: counted.compactMap(\.rir).filter(\.isFinite).min(),
            missingRIR: counted.count { $0.rir?.isFinite != true },
            missingWeight: counted.count { $0.weightKg?.isFinite != true },
            missingReps: counted.count { $0.reps == nil }
        )
    }

    // MARK: Weights

    /// The weight one progression step away from `weightKg` (rules 2 and 3).
    ///
    /// - For ``LoadType/assistance`` the step goes **down** (less assistance) and stops at 0.
    /// - For every other load type the step goes up.
    ///
    /// The step is taken from the logged weight as it is; nothing is rounded to a grid.
    /// - Parameters:
    ///   - weightKg: The weight to step from.
    ///   - stepKg: The exercise's weight step.
    ///   - loadType: The exercise's load type.
    /// - Returns: The next weight, always a finite number, or `nil` when no step can be taken: the
    ///   weight or the step is not a finite number, the step is not positive, an assistance
    ///   exercise is already at 0 kg, or the step is so small next to the weight (or the weight so
    ///   large) that taking it gives no different finite number.
    public static func increasedWeight(from weightKg: Double, stepKg: Double, loadType: LoadType) -> Double? {
        guard weightKg.isFinite, stepKg.isFinite, stepKg > 0 else { return nil }
        if loadType.lessWeightIsProgress {
            guard weightKg > Units.weightToleranceKg else { return nil }
            let next = Units.removingNoise(Swift.max(0, weightKg - stepKg))
            guard next < weightKg else { return nil }
            return next
        }
        let next = Units.removingNoise(weightKg + stepKg)
        guard next.isFinite, next > weightKg else { return nil }
        return next
    }

    /// The weight for a planned lighter week: about 10 % lighter than `weightKg`, rounded **down**
    /// to whole steps away from it.
    ///
    /// The number of steps taken off is `ceil(10 % × weight ÷ step)`, and at least one: 40 kg with
    /// a 2.5 kg step → 35 kg; 60 kg with a 5 kg step → 50 kg; 8 kg with a 2 kg step → 6 kg. The
    /// result never reaches 0: steps are given back until it is positive, so a weight no larger
    /// than one step stays as it is (5 kg with a 5 kg step → 5 kg).
    ///
    /// For ``LoadType/assistance`` lighter work means **more** assistance: the same number of steps
    /// is added (40 kg of assistance with a 5 kg step → 45 kg).
    ///
    /// The cost does not depend on the values: the number of steps is computed, never counted
    /// down. A finite weight always gives a finite result; when the arithmetic would leave the
    /// finite numbers (an absurd weight or step), the weight is returned unchanged.
    ///
    /// - Parameters:
    ///   - weightKg: The reference weight. A negative or non-finite weight is returned unchanged.
    ///   - stepKg: The exercise's weight step. When it is not a positive finite number, the weight
    ///     is returned unchanged.
    ///   - loadType: The exercise's load type.
    public static func deloadWeight(from weightKg: Double, stepKg: Double, loadType: LoadType) -> Double {
        guard weightKg.isFinite, stepKg.isFinite, stepKg > 0, weightKg >= 0 else { return weightKg }
        // The tiny subtraction keeps an exact quotient (4 ÷ 2.0) from being pushed up by noise.
        let wanted = (weightKg * deloadFraction / stepKg - 1e-9).rounded(.up)
        guard wanted.isFinite else { return weightKg }
        var steps = Swift.max(1, wanted)
        if loadType.lessWeightIsProgress {
            let heavier = Units.removingNoise(weightKg + steps * stepKg)
            return heavier.isFinite ? heavier : weightKg
        }
        // The most steps that leave a positive weight, computed rather than counted down: with a
        // tiny step the count can run into the billions.
        let room = ((weightKg - Units.weightToleranceKg) / stepKg).rounded(.down)
        guard room.isFinite else { return weightKg }
        let wantedSteps = steps
        steps = Swift.min(steps, Swift.max(0, room))
        // The division can be off by one step either way; settle it on the real subtraction.
        if steps > 0, weightKg - steps * stepKg < Units.weightToleranceKg {
            steps -= 1
        } else if steps < wantedSteps, weightKg - (steps + 1) * stepKg >= Units.weightToleranceKg {
            steps += 1
        }
        guard steps > 0 else { return weightKg }
        let lighter = Units.removingNoise(weightKg - steps * stepKg)
        return lighter.isFinite && lighter > 0 ? lighter : weightKg
    }

    /// `true` when `weightKg` is progress over `previousKg`: heavier, or for
    /// ``LoadType/assistance`` lighter. Weights within ``Units/weightToleranceKg`` are the same.
    /// - Parameters:
    ///   - weightKg: The newer weight.
    ///   - previousKg: The older weight.
    ///   - loadType: The exercise's load type.
    public static func isProgress(_ weightKg: Double, over previousKg: Double, loadType: LoadType) -> Bool {
        guard !Units.isSameWeight(weightKg, previousKg) else { return false }
        return loadType.lessWeightIsProgress ? weightKg < previousKg : weightKg > previousKg
    }
}
