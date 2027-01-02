import Foundation

// MARK: - MergeEntity

/// The kinds of things a restore counts.
public enum MergeEntity: String, CaseIterable, Hashable, Sendable {
    /// ``ExerciseRecord``
    case exercise
    /// ``PlanRecord``
    case plan
    /// ``PlanDayRecord``
    case planDay
    /// ``PlanItemRecord``
    case planItem
    /// ``WorkoutRecord``
    case workout
    /// ``WorkoutExerciseRecord``
    case workoutExercise
    /// ``SetRecord``
    case set
    /// ``CardioRecord``, inside a workout or on its own.
    case cardio
    /// ``BodyMeasurementRecord``
    case bodyMeasurement
    /// ``DailyNutritionRecord``
    case dailyNutrition
    /// ``NutritionItemRecord``
    case nutritionItem
    /// ``SavedFoodRecord``
    case savedFood
    /// ``GoalRecord``
    case goal
    /// One entry of the settings snapshot.
    case setting
}

// MARK: - MergeCounts

/// What a restore would do to the records of one kind.
public struct MergeCounts: Hashable, Sendable {
    /// Records of the backup that the store does not have: they will be added.
    public var new: Int
    /// Records that will be overwritten because the backup's version is newer, plus parents that
    /// change only because one of their children is added, updated, removed or moved.
    public var updated: Int
    /// Records that are the same on both sides (same UUID, same `updatedAt`).
    public var unchanged: Int
    /// Records of the backup that are **not** taken because the store has newer data: the store's
    /// version is newer, or the store's newer parent no longer lists the record.
    public var skippedLocalNewer: Int
    /// Children that will be deleted from the store because their parent's newer version in the
    /// backup no longer lists them.
    public var removed: Int

    /// Creates counts; everything defaults to zero.
    public init(new: Int = 0, updated: Int = 0, unchanged: Int = 0, skippedLocalNewer: Int = 0, removed: Int = 0) {
        self.new = new
        self.updated = updated
        self.unchanged = unchanged
        self.skippedLocalNewer = skippedLocalNewer
        self.removed = removed
    }

    /// How many records the restore would write or delete: ``new`` + ``updated`` + ``removed``.
    public var changes: Int { new + updated + removed }

    /// `true` when the restore would write or delete at least one record of this kind.
    public var hasChanges: Bool { changes > 0 }

    /// Adds two counts field by field.
    public static func + (lhs: MergeCounts, rhs: MergeCounts) -> MergeCounts {
        MergeCounts(
            new: lhs.new + rhs.new,
            updated: lhs.updated + rhs.updated,
            unchanged: lhs.unchanged + rhs.unchanged,
            skippedLocalNewer: lhs.skippedLocalNewer + rhs.skippedLocalNewer,
            removed: lhs.removed + rhs.removed
        )
    }
}

// MARK: - MergeSummary

/// The counts of a restore for every kind of record: the summary the user confirms before saving.
public struct MergeSummary: Hashable, Sendable {
    private var counts: [MergeEntity: MergeCounts]

    /// Creates a summary; kinds that are not given count zero.
    public init(_ counts: [MergeEntity: MergeCounts] = [:]) {
        self.counts = counts.filter { $0.value != MergeCounts() }
    }

    /// The counts of one kind of record.
    public subscript(entity: MergeEntity) -> MergeCounts {
        get { counts[entity] ?? MergeCounts() }
        set { counts[entity] = newValue == MergeCounts() ? nil : newValue }
    }

    /// The counts of all kinds added up.
    public var total: MergeCounts {
        MergeEntity.allCases.reduce(MergeCounts()) { $0 + self[$1] }
    }

    /// `true` when the restore would write or delete anything at all.
    public var hasChanges: Bool { total.hasChanges }

    /// The kinds of record the restore would change, in the order of ``MergeEntity/allCases``.
    public var entitiesWithChanges: [MergeEntity] {
        MergeEntity.allCases.filter { self[$0].hasChanges }
    }
}

// MARK: - MergePlan

/// What restoring a backup into the current store would do: the counts to confirm and the exact
/// records to write. Making a plan changes nothing.
///
/// ## The rule
///
/// Every record, whatever its depth, is matched with the store's record of the same kind and the
/// same UUID. Contents are never compared, only `updatedAt`:
///
/// 1. **Not in the store:** the record is added (*new*).
/// 2. **In both:** the version with the newer `updatedAt` wins; the backup's wins only when it is
///    strictly newer (*updated*). Equal times mean *unchanged*. A newer version in the store is kept
///    (*skipped because local is newer*). The rule covers the record's own fields and which parent
///    it belongs to; its children are judged one by one in the same way.
/// 3. **Children follow their newer parent.** A plan owns its days, a day its items, a workout its
///    exercises and cardio, a workout exercise its sets, a nutrition day its items.
///    - When the backup's version of the parent wins, the parent's list of children is the
///      backup's: a child the backup no longer lists is deleted from the store (*removed*), together
///      with everything below it.
///    - When the store's parent is strictly newer, its list stands: a child that only the backup
///      has is not added (*skipped because local is newer*).
///    - When both parents have the same `updatedAt`, nothing is deleted and a child that only the
///      backup has is added.
/// 4. **Top-level records are never deleted** by a restore. A workout that was deleted in the app
///    after the backup was made comes back as *new*; the summary shows it before anything is saved.
/// 5. **Settings** have no time stamps: a setting of the backup replaces the store's value when the
///    two differ, and a setting only the store has is left alone.
///
/// For rules 2 and 3 to work, the app must set `updatedAt` on a record whenever one of its own
/// fields changes, and on a **parent** whenever a child is added to it or removed from it.
///
/// A parent counts as *updated* when anything below it changes, and as *skipped because local is
/// newer* when nothing changes but something below it was skipped. So for every top-level kind
/// `new + updated` is the number of records in ``upserts``.
///
/// ## One active plan, one open workout
///
/// Matching by UUID alone cannot keep the two "exactly one" rules of the app, so the merge does:
///
/// - **At most one plan is active** after a restore. When the merged records hold more than one
///   active plan, the one changed last (newest `updatedAt`) stays active and every other one is
///   taken with `isActive == false`. Which plan is active is a choice, and the latest choice wins,
///   like everywhere else in the merge: the plan the user just built on a new install stays active
///   over the backup's, and the backup's active plan stays active over an example plan that was
///   seeded and never touched (``SeedData/seedUpdatedAt``). Equal times (two example plans nobody
///   edited): the plan that has workouts, then the plan that is active in the store, then the
///   smaller UUID. ``deactivatedPlanIDs`` names the plans this happened to.
///   The merge never makes a plan active: when the newest version of every plan is not active (one
///   side switched to a plan that the other side edited later), no plan is active afterwards and
///   the app asks, as it does when there is no plan.
/// - **At most one workout is open** after a restore. When the merged records hold more than one
///   open workout, the one that is open in the store stays open (several: the one started last),
///   because it may be the session in progress on this device; when none of them was open in the
///   store, the one started last stays (equal times: the smaller UUID). Every other one is taken
///   as **done**: its end is the time its last set was marked done, or its start when no set is
///   done. Its sets are not touched; the sets that are not marked done are still there and count
///   nowhere, and ``WorkoutFinisher/finish(_:now:)`` removes them when the app passes the workout
///   through it. ``closedWorkoutIDs`` names these workouts.
///
/// Neither change touches `updatedAt` (a restore has no "now"), and both are stable: restoring the
/// same backup again changes nothing. A store that already holds two active plans or two open
/// workouts is put right by the same rules, so for such a store even an empty backup gives a plan
/// with changes.
///
/// ## Applying a plan
///
/// ``upserts`` holds whole top-level records. To apply the plan, the store makes each of them equal
/// to the record given: insert it or update it by UUID, insert or update the children listed, and
/// **delete the children that are not listed**. It also deletes the cardio entries named in
/// ``deletedStandaloneCardioIDs``. `updatedAt` values are written as given, never set to "now".
/// ``applying(to:)`` does exactly this on values and is the reference.
///
/// Restoring the same backup a second time gives a plan without changes.
public struct MergePlan: Hashable, Sendable {
    /// The counts per kind of record, for the confirmation screen.
    public let summary: MergeSummary

    /// The records to write. Plans, workouts and nutrition days are complete, with all the children
    /// they have after the restore. ``BackupContents/cardio`` holds only entries on their own, and
    /// ``BackupContents/settings`` only the settings whose value changes.
    public let upserts: BackupContents

    /// Cardio entries that are on their own in the store and that the backup, in a newer version,
    /// puts inside a workout. They are part of that workout in ``upserts``; the store must delete
    /// (or re-parent) the stand-alone object so that the UUID does not exist twice. Sorted.
    public let deletedStandaloneCardioIDs: [UUID]

    /// The plans that are written with `isActive == false` although their newest version says
    /// active, because another plan stays the active one (see "One active plan, one open workout"
    /// in the type documentation). They are part of ``upserts``. Sorted; normally empty.
    public let deactivatedPlanIDs: [UUID]

    /// The workouts that are written as done although their newest version says open, because
    /// another workout stays the open one. They are part of ``upserts``. Sorted; normally empty.
    /// The confirmation screen can say so, and the app can pass each of them through
    /// ``WorkoutFinisher/finish(_:now:)`` afterwards to drop the sets that were never done.
    public let closedWorkoutIDs: [UUID]

    /// `true` when applying the plan would write or delete something.
    public var hasChanges: Bool { summary.hasChanges }

    /// Creates a plan from its parts. Plans normally come from ``make(document:existing:)``.
    /// - Parameters:
    ///   - summary: The counts per kind of record.
    ///   - upserts: The records to write.
    ///   - deletedStandaloneCardioIDs: Stand-alone cardio entries to delete.
    ///   - deactivatedPlanIDs: Plans written as not active so that one plan stays active.
    ///   - closedWorkoutIDs: Workouts written as done so that one workout stays open.
    public init(
        summary: MergeSummary,
        upserts: BackupContents,
        deletedStandaloneCardioIDs: [UUID] = [],
        deactivatedPlanIDs: [UUID] = [],
        closedWorkoutIDs: [UUID] = []
    ) {
        self.summary = summary
        self.upserts = upserts
        self.deletedStandaloneCardioIDs = deletedStandaloneCardioIDs
        self.deactivatedPlanIDs = deactivatedPlanIDs
        self.closedWorkoutIDs = closedWorkoutIDs
    }

    /// Compares a backup with the records in the store.
    ///
    /// - Parameters:
    ///   - document: The backup that was read.
    ///   - existing: Everything that is in the store now.
    /// - Returns: The plan of the restore. Nothing is changed.
    public static func make(document: BackupDocument, existing: BackupContents) -> MergePlan {
        make(incoming: document.contents, existing: existing)
    }

    /// Compares incoming records with the records in the store. See the type documentation for the
    /// rule.
    ///
    /// - Parameters:
    ///   - incoming: The records to bring in.
    ///   - existing: Everything that is in the store now.
    /// - Returns: The plan of the merge. Nothing is changed.
    public static func make(incoming: BackupContents, existing: BackupContents) -> MergePlan {
        MergeEngine.plan(incoming: incoming, existing: existing)
    }

    /// The merge with or without the two "exactly one" rules. `resolvingSingletons: false` is the
    /// plain merge by UUID and `updatedAt`, which may hold several active plans and several open
    /// workouts; it exists so that tests can compare the two.
    static func make(incoming: BackupContents, existing: BackupContents, resolvingSingletons: Bool) -> MergePlan {
        MergeEngine.plan(incoming: incoming, existing: existing, resolvingSingletons: resolvingSingletons)
    }

    /// The store's records after the plan is applied, in normal form.
    ///
    /// - Parameter existing: The records the plan was made against.
    /// - Returns: `existing` with every record of ``upserts`` inserted or replaced by UUID, the
    ///   entries of ``deletedStandaloneCardioIDs`` deleted and the settings set.
    public func applying(to existing: BackupContents) -> BackupContents {
        var result = existing.canonicalized()
        result.exercises = Self.upserting(upserts.exercises, into: result.exercises)
        result.plans = Self.upserting(upserts.plans, into: result.plans)
        result.workouts = Self.upserting(upserts.workouts, into: result.workouts)
        let deleted = Set(deletedStandaloneCardioIDs)
        result.cardio.removeAll { deleted.contains($0.id) }
        result.cardio = Self.upserting(upserts.cardio, into: result.cardio)
        result.bodyMeasurements = Self.upserting(upserts.bodyMeasurements, into: result.bodyMeasurements)
        result.dailyNutrition = Self.upserting(upserts.dailyNutrition, into: result.dailyNutrition)
        result.savedFoods = Self.upserting(upserts.savedFoods, into: result.savedFoods)
        result.goals = Self.upserting(upserts.goals, into: result.goals)
        for (key, value) in upserts.settings {
            result.settings[key] = value
        }
        return result.canonicalized()
    }

    /// `existing` with each of `records` replacing the record of the same UUID, or appended.
    private static func upserting<Record: LiftRecord>(_ records: [Record], into existing: [Record]) -> [Record] {
        var pending = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var result = existing.map { pending.removeValue(forKey: $0.id) ?? $0 }
        result.append(contentsOf: records.filter { pending[$0.id] != nil })
        return result
    }
}

// MARK: - MergeEngine

/// The algorithm behind ``MergePlan``.
///
/// Both sides are taken apart into flat tables (``BackupFlatStore``): one record per UUID, without
/// its children but with the id of its parent. The kinds are then resolved parents first, each
/// record on its own, and the result is put back together. Because "which parent" is just one more
/// thing the newer version decides, a record that moved to another parent needs no special case
/// and a UUID can never end up twice in the result.
enum MergeEngine {
    /// What happened to one record of the backup.
    enum Outcome {
        case new, updated, unchanged, skipped
    }

    /// What the children of a kind need to know about their possible parents.
    struct ParentLink {
        /// Parents that are in the merged result.
        var alive: Set<UUID> = []
        /// Parents that were in the store and whose merged version is the backup's.
        var tookIncoming: Set<UUID> = []
        /// Parents whose merged version is the store's because the store's is strictly newer.
        var keptNewerLocal: Set<UUID> = []
    }

    /// The merge of one kind of record.
    struct Resolution<Record: LiftRecord> {
        /// The merged records.
        var table = BackupFlatTable<Record>()
        /// The outcome of every record of the backup.
        var outcomes: [UUID: Outcome] = [:]
        /// Records of the store that are not in the result.
        var removed: Set<UUID> = []
        /// What this kind's children need to know.
        var link = ParentLink()
    }

    /// Resolves one kind of record.
    ///
    /// - Parameters:
    ///   - local: The store's records of the kind.
    ///   - incoming: The backup's records of the kind.
    ///   - parents: The resolution of the parent kind; `nil` for a kind that has no parent.
    static func resolve<Record: LiftRecord>(
        local: BackupFlatTable<Record>,
        incoming: BackupFlatTable<Record>,
        parents: ParentLink?
    ) -> Resolution<Record> {
        var resolution = Resolution<Record>()

        func isAlive(_ parent: UUID?) -> Bool {
            guard let parent else { return true }
            return parents?.alive.contains(parent) ?? false
        }

        for (id, incomingNode) in incoming.nodes {
            guard let localNode = local.nodes[id] else {
                // Only in the backup: added, unless its parent is gone or is newer in the store.
                if let parent = incomingNode.parent,
                   !isAlive(parent) || parents?.keptNewerLocal.contains(parent) == true {
                    resolution.outcomes[id] = .skipped
                } else {
                    resolution.table.nodes[id] = incomingNode
                    resolution.outcomes[id] = .new
                }
                continue
            }

            // In both: the strictly newer backup version wins, otherwise the store's stays. If the
            // winner's parent is not in the result, the other version is used when its parent is.
            let incomingIsNewer = incomingNode.record.updatedAt > localNode.record.updatedAt
            let localIsNewer = incomingNode.record.updatedAt < localNode.record.updatedAt
            let takeIncoming: Bool
            if incomingIsNewer {
                if isAlive(incomingNode.parent) {
                    takeIncoming = true
                } else if isAlive(localNode.parent) {
                    takeIncoming = false
                } else {
                    resolution.removed.insert(id)
                    resolution.outcomes[id] = .skipped
                    continue
                }
            } else {
                if isAlive(localNode.parent) {
                    takeIncoming = false
                } else if isAlive(incomingNode.parent) {
                    takeIncoming = true
                } else {
                    resolution.removed.insert(id)
                    resolution.outcomes[id] = .skipped
                    continue
                }
            }

            if takeIncoming {
                resolution.table.nodes[id] = incomingNode
                resolution.outcomes[id] = .updated
                resolution.link.tookIncoming.insert(id)
            } else {
                resolution.table.nodes[id] = localNode
                let sameTime = !incomingIsNewer && !localIsNewer
                resolution.outcomes[id] = sameTime ? .unchanged : .skipped
                if localIsNewer {
                    resolution.link.keptNewerLocal.insert(id)
                }
            }
        }

        for (id, localNode) in local.nodes where incoming.nodes[id] == nil {
            // Only in the store: kept, unless its parent is gone or took the backup's version.
            if let parent = localNode.parent,
               !isAlive(parent) || parents?.tookIncoming.contains(parent) == true {
                resolution.removed.insert(id)
            } else {
                resolution.table.nodes[id] = localNode
            }
        }

        resolution.link.alive = Set(resolution.table.nodes.keys)
        return resolution
    }

    /// Builds the plan. See ``MergePlan`` for the rule.
    /// - Parameter resolvingSingletons: `false` leaves out the two "exactly one" rules (tests only).
    static func plan(
        incoming incomingContents: BackupContents,
        existing: BackupContents,
        resolvingSingletons: Bool = true
    ) -> MergePlan {
        let local = BackupFlatStore(existing)
        let incoming = BackupFlatStore(incomingContents)

        // Parents before children.
        let exercises = resolve(local: local.exercises, incoming: incoming.exercises, parents: nil)
        let plans = resolve(local: local.plans, incoming: incoming.plans, parents: nil)
        let planDays = resolve(local: local.planDays, incoming: incoming.planDays, parents: plans.link)
        let planItems = resolve(local: local.planItems, incoming: incoming.planItems, parents: planDays.link)
        let workouts = resolve(local: local.workouts, incoming: incoming.workouts, parents: nil)
        let workoutExercises = resolve(
            local: local.workoutExercises,
            incoming: incoming.workoutExercises,
            parents: workouts.link
        )
        let sets = resolve(local: local.sets, incoming: incoming.sets, parents: workoutExercises.link)
        let cardio = resolve(local: local.cardio, incoming: incoming.cardio, parents: workouts.link)
        let bodyMeasurements = resolve(
            local: local.bodyMeasurements,
            incoming: incoming.bodyMeasurements,
            parents: nil
        )
        let dailyNutrition = resolve(local: local.dailyNutrition, incoming: incoming.dailyNutrition, parents: nil)
        let nutritionItems = resolve(
            local: local.nutritionItems,
            incoming: incoming.nutritionItems,
            parents: dailyNutrition.link
        )
        let savedFoods = resolve(local: local.savedFoods, incoming: incoming.savedFoods, parents: nil)
        let goals = resolve(local: local.goals, incoming: incoming.goals, parents: nil)

        var mergedStore = BackupFlatStore()
        mergedStore.exercises = exercises.table
        mergedStore.plans = plans.table
        mergedStore.planDays = planDays.table
        mergedStore.planItems = planItems.table
        mergedStore.workouts = workouts.table
        mergedStore.workoutExercises = workoutExercises.table
        mergedStore.sets = sets.table
        mergedStore.cardio = cardio.table
        mergedStore.bodyMeasurements = bodyMeasurements.table
        mergedStore.dailyNutrition = dailyNutrition.table
        mergedStore.nutritionItems = nutritionItems.table
        mergedStore.savedFoods = savedFoods.table
        mergedStore.goals = goals.table

        // The two "exactly one" rules (see ``MergePlan``).
        var deactivatedPlans: [UUID] = []
        var closedWorkouts: [UUID] = []
        if resolvingSingletons {
            deactivatedPlans = keepOneActivePlan(
                in: &mergedStore.plans,
                local: local.plans,
                days: mergedStore.planDays,
                trainedDayIDs: mergedStore.workouts.nodes.values.compactMap(\.record.planDayID)
            )
            closedWorkouts = keepOneOpenWorkout(in: &mergedStore, local: local.workouts)
        }

        let before = local.contents()
        let after = mergedStore.contents()

        // Whole records of both sides, to see which parents change through their children.
        let plansBefore = index(before.plans)
        let plansAfter = index(after.plans)
        let daysBefore = index(before.plans.flatMap(\.days))
        let daysAfter = index(after.plans.flatMap(\.days))
        let workoutsBefore = index(before.workouts)
        let workoutsAfter = index(after.workouts)
        let workoutExercisesBefore = index(before.workouts.flatMap(\.exercises))
        let workoutExercisesAfter = index(after.workouts.flatMap(\.exercises))
        let nutritionBefore = index(before.dailyNutrition)
        let nutritionAfter = index(after.dailyNutrition)

        // Parents of the backup with something skipped below them.
        let daysWithSkips = parentsOfSkipped(planItems, in: incoming.planItems)
        let plansWithSkips = parentsOfSkipped(planDays, in: incoming.planDays, including: daysWithSkips)
        let workoutExercisesWithSkips = parentsOfSkipped(sets, in: incoming.sets)
        let workoutsWithSkips = parentsOfSkipped(
            workoutExercises,
            in: incoming.workoutExercises,
            including: workoutExercisesWithSkips
        ).union(parentsOfSkipped(cardio, in: incoming.cardio))
        let nutritionWithSkips = parentsOfSkipped(nutritionItems, in: incoming.nutritionItems)

        var summary = MergeSummary()
        summary[.exercise] = counts(exercises)
        summary[.plan] = counts(plans, before: plansBefore, after: plansAfter, withSkips: plansWithSkips)
        summary[.planDay] = counts(planDays, before: daysBefore, after: daysAfter, withSkips: daysWithSkips)
        summary[.planItem] = counts(planItems)
        summary[.workout] = counts(
            workouts,
            before: workoutsBefore,
            after: workoutsAfter,
            withSkips: workoutsWithSkips
        )
        summary[.workoutExercise] = counts(
            workoutExercises,
            before: workoutExercisesBefore,
            after: workoutExercisesAfter,
            withSkips: workoutExercisesWithSkips
        )
        summary[.set] = counts(sets)
        summary[.cardio] = counts(cardio)
        summary[.bodyMeasurement] = counts(bodyMeasurements)
        summary[.dailyNutrition] = counts(
            dailyNutrition,
            before: nutritionBefore,
            after: nutritionAfter,
            withSkips: nutritionWithSkips
        )
        summary[.nutritionItem] = counts(nutritionItems)
        summary[.savedFood] = counts(savedFoods)
        summary[.goal] = counts(goals)

        // Settings: the backup's value replaces a different one; nothing is removed.
        var settingCounts = MergeCounts()
        var settingUpserts: [String: String] = [:]
        for (key, value) in incomingContents.settings {
            if let current = existing.settings[key] {
                if current == value {
                    settingCounts.unchanged += 1
                } else {
                    settingCounts.updated += 1
                    settingUpserts[key] = value
                }
            } else {
                settingCounts.new += 1
                settingUpserts[key] = value
            }
        }
        summary[.setting] = settingCounts

        let upserts = BackupContents(
            exercises: changed(after.exercises, comparedWith: index(before.exercises)),
            plans: changed(after.plans, comparedWith: plansBefore),
            workouts: changed(after.workouts, comparedWith: workoutsBefore),
            cardio: changed(after.cardio, comparedWith: index(before.cardio)),
            bodyMeasurements: changed(after.bodyMeasurements, comparedWith: index(before.bodyMeasurements)),
            dailyNutrition: changed(after.dailyNutrition, comparedWith: nutritionBefore),
            savedFoods: changed(after.savedFoods, comparedWith: index(before.savedFoods)),
            goals: changed(after.goals, comparedWith: index(before.goals)),
            settings: settingUpserts
        )

        let deletedStandaloneCardio = local.cardio.nodes.values
            .filter { $0.parent == nil && mergedStore.cardio.nodes[$0.record.id]?.parent != nil }
            .map(\.record.id)
            .sorted { $0.uuidString < $1.uuidString }

        return MergePlan(
            summary: summary,
            upserts: upserts,
            deletedStandaloneCardioIDs: deletedStandaloneCardio,
            deactivatedPlanIDs: deactivatedPlans,
            closedWorkoutIDs: closedWorkouts
        )
    }

    // MARK: One active plan, one open workout

    /// Leaves at most one plan of `merged` active: the one changed last (equal times: the one with
    /// workouts, then the one that is active in the store, then the smaller UUID). See ``MergePlan``.
    /// - Returns: The ids of the plans that were switched to not active, sorted.
    static func keepOneActivePlan(
        in merged: inout BackupFlatTable<PlanRecord>,
        local: BackupFlatTable<PlanRecord>,
        days: BackupFlatTable<PlanDayRecord>,
        trainedDayIDs: [UUID]
    ) -> [UUID] {
        let active = merged.nodes.values.map(\.record).filter(\.isActive)
        guard active.count > 1 else { return [] }
        func isActiveInStore(_ plan: PlanRecord) -> Bool { local.nodes[plan.id]?.record.isActive == true }
        let trainedDayIDs = Set(trainedDayIDs)
        let trainedPlanIDs = Set(days.nodes.filter { trainedDayIDs.contains($0.key) }.compactMap(\.value.parent))
        let survivor = active.min { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            // Two plans nobody edited (seeded examples carry the same time): the one with workouts.
            if trainedPlanIDs.contains(lhs.id) != trainedPlanIDs.contains(rhs.id) {
                return trainedPlanIDs.contains(lhs.id)
            }
            if isActiveInStore(lhs) != isActiveInStore(rhs) { return isActiveInStore(lhs) }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        let losers = active.map(\.id).filter { $0 != survivor?.id }
        for id in losers {
            merged.nodes[id]?.record.isActive = false
        }
        return losers.sorted { $0.uuidString < $1.uuidString }
    }

    /// Leaves at most one workout of `merged` open: the one that is open in the store, else the one
    /// started last. The others become done, ending with their last done set. See ``MergePlan``.
    /// - Returns: The ids of the workouts that were closed, sorted.
    static func keepOneOpenWorkout(
        in merged: inout BackupFlatStore,
        local: BackupFlatTable<WorkoutRecord>
    ) -> [UUID] {
        let open = merged.workouts.nodes.values.map(\.record).filter(\.isOpen)
        guard open.count > 1 else { return [] }
        let openInStore = open.filter { local.nodes[$0.id]?.record.isOpen == true }
        let survivor = (openInStore.isEmpty ? open : openInStore).min { lhs, rhs in
            lhs.startedAt != rhs.startedAt ? lhs.startedAt > rhs.startedAt : lhs.id.uuidString < rhs.id.uuidString
        }
        let losers = open.filter { $0.id != survivor?.id }
        guard !losers.isEmpty else { return [] }

        // The time of the last done set of each workout that is being closed.
        let loserIDs = Set(losers.map(\.id))
        var workoutOfExercise: [UUID: UUID] = [:]
        for node in merged.workoutExercises.nodes.values {
            if let workoutID = node.parent, loserIDs.contains(workoutID) {
                workoutOfExercise[node.record.id] = workoutID
            }
        }
        var lastDone: [UUID: Date] = [:]
        for node in merged.sets.nodes.values {
            guard let exerciseID = node.parent, let workoutID = workoutOfExercise[exerciseID],
                  let completedAt = node.record.completedAt else { continue }
            lastDone[workoutID] = max(lastDone[workoutID] ?? completedAt, completedAt)
        }

        for workout in losers {
            let end = workout.endedAt ?? lastDone[workout.id] ?? workout.startedAt
            merged.workouts.nodes[workout.id]?.record.status = .done
            merged.workouts.nodes[workout.id]?.record.endedAt = max(end, workout.startedAt)
        }
        return losers.map(\.id).sorted { $0.uuidString < $1.uuidString }
    }

    // MARK: Helpers

    private static func index<Record: LiftRecord>(_ records: [Record]) -> [UUID: Record] {
        Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// The records of `after` that are new or differ from the store's record of the same UUID.
    private static func changed<Record: LiftRecord>(
        _ after: [Record],
        comparedWith before: [UUID: Record]
    ) -> [Record] {
        after.filter { before[$0.id] != $0 }
    }

    /// The parents (in the backup) of the records of the backup that were skipped, or that are named
    /// in `others` because something below them was skipped.
    private static func parentsOfSkipped<Record: LiftRecord>(
        _ resolution: Resolution<Record>,
        in incoming: BackupFlatTable<Record>,
        including others: Set<UUID> = []
    ) -> Set<UUID> {
        var parents = Set<UUID>()
        for (id, outcome) in resolution.outcomes where outcome == .skipped || others.contains(id) {
            if let parent = incoming.nodes[id]?.parent {
                parents.insert(parent)
            }
        }
        return parents
    }

    /// The counts of a kind that has no children.
    private static func counts<Record: LiftRecord>(_ resolution: Resolution<Record>) -> MergeCounts {
        counts(resolution, before: [:], after: [:], withSkips: [])
    }

    /// The counts of a kind.
    ///
    /// - Parameters:
    ///   - resolution: The merge of the kind.
    ///   - before: The store's whole records (children included) by UUID.
    ///   - after: The merged whole records by UUID.
    ///   - withSkips: Records of the backup with something skipped below them.
    private static func counts<Record: LiftRecord>(
        _ resolution: Resolution<Record>,
        before: [UUID: Record],
        after: [UUID: Record],
        withSkips: Set<UUID>
    ) -> MergeCounts {
        var counts = MergeCounts(removed: resolution.removed.count)
        for (id, outcome) in resolution.outcomes {
            var final = outcome
            if final == .unchanged || final == .skipped {
                if let merged = after[id], let stored = before[id], merged != stored {
                    // Its own fields stay, but something below it changes.
                    final = .updated
                } else if final == .unchanged, withSkips.contains(id) {
                    final = .skipped
                }
            }
            switch final {
            case .new: counts.new += 1
            case .updated: counts.updated += 1
            case .unchanged: counts.unchanged += 1
            case .skipped: counts.skippedLocalNewer += 1
            }
        }
        // A parent that is not in the backup changes only when one of its children moved away.
        for (id, stored) in before where resolution.outcomes[id] == nil {
            if let merged = after[id], merged != stored {
                counts.updated += 1
            }
        }
        return counts
    }
}
