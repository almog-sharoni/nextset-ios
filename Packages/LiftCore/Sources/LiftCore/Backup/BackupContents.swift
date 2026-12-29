import Foundation

// MARK: - BackupContents

/// Every record of the app plus a snapshot of its settings.
///
/// The same type describes both sides of a restore: what a ``BackupDocument`` holds, and what is in
/// the store right now (the app builds one from its database and passes it to ``MergePlan``).
///
/// Shape:
/// - ``plans`` hold their days, and days their items.
/// - ``workouts`` hold their exercises (with sets) and the cardio done during the workout.
/// - ``cardio`` holds only the entries that belong to no workout.
/// - ``dailyNutrition`` holds its items.
///
/// The order of the arrays carries no meaning, with one exception: children that have an `order` or
/// `sortOrder` field keep their array order when two of them have the same value (the same rule as
/// ``WorkoutExerciseRecord/orderedSets``). ``canonicalized()`` gives the one normal form that is
/// written to a file and compared in a merge; in it such a tie no longer exists, because the
/// children are then numbered in that order.
public struct BackupContents: Hashable, Sendable {
    /// The exercise library, archived exercises included.
    public var exercises: [ExerciseRecord]
    /// All saved plans, each with its days and items.
    public var plans: [PlanRecord]
    /// All workouts, each with its exercises, sets and cardio.
    public var workouts: [WorkoutRecord]
    /// Cardio entries that belong to no workout.
    public var cardio: [CardioRecord]
    /// Body weight and waist measurements.
    public var bodyMeasurements: [BodyMeasurementRecord]
    /// Nutrition days, each with its items.
    public var dailyNutrition: [DailyNutritionRecord]
    /// Saved foods for quick add.
    public var savedFoods: [SavedFoodRecord]
    /// Goals (normally one).
    public var goals: [GoalRecord]
    /// A snapshot of the app settings as text: setting key to value.
    public var settings: [String: String]

    /// Creates a set of records. Every argument defaults to empty.
    /// - Parameters:
    ///   - exercises: The exercise library.
    ///   - plans: Plans with nested days and items.
    ///   - workouts: Workouts with nested exercises, sets and cardio.
    ///   - cardio: Cardio entries that belong to no workout.
    ///   - bodyMeasurements: Body weight and waist measurements.
    ///   - dailyNutrition: Nutrition days with nested items.
    ///   - savedFoods: Saved foods.
    ///   - goals: Goals.
    ///   - settings: Settings snapshot, key to value.
    public init(
        exercises: [ExerciseRecord] = [],
        plans: [PlanRecord] = [],
        workouts: [WorkoutRecord] = [],
        cardio: [CardioRecord] = [],
        bodyMeasurements: [BodyMeasurementRecord] = [],
        dailyNutrition: [DailyNutritionRecord] = [],
        savedFoods: [SavedFoodRecord] = [],
        goals: [GoalRecord] = [],
        settings: [String: String] = [:]
    ) {
        self.exercises = exercises
        self.plans = plans
        self.workouts = workouts
        self.cardio = cardio
        self.bodyMeasurements = bodyMeasurements
        self.dailyNutrition = dailyNutrition
        self.savedFoods = savedFoods
        self.goals = goals
        self.settings = settings
    }

    /// `true` when there is no record and no setting.
    public var isEmpty: Bool {
        exercises.isEmpty && plans.isEmpty && workouts.isEmpty && cardio.isEmpty
            && bodyMeasurements.isEmpty && dailyNutrition.isEmpty && savedFoods.isEmpty
            && goals.isEmpty && settings.isEmpty
    }

    /// How many records of one kind there are, nested ones included.
    ///
    /// ``MergeEntity/cardio`` counts the entries inside workouts and the ones on their own.
    /// ``MergeEntity/setting`` counts the settings.
    /// - Parameter entity: The kind of record to count.
    public func count(of entity: MergeEntity) -> Int {
        switch entity {
        case .exercise: exercises.count
        case .plan: plans.count
        case .planDay: plans.reduce(0) { $0 + $1.days.count }
        case .planItem: plans.reduce(0) { $0 + $1.days.reduce(0) { $0 + $1.items.count } }
        case .workout: workouts.count
        case .workoutExercise: workouts.reduce(0) { $0 + $1.exercises.count }
        case .set: workouts.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.count } }
        case .cardio: cardio.count + workouts.reduce(0) { $0 + $1.cardio.count }
        case .bodyMeasurement: bodyMeasurements.count
        case .dailyNutrition: dailyNutrition.count
        case .nutritionItem: dailyNutrition.reduce(0) { $0 + $1.items.count }
        case .savedFood: savedFoods.count
        case .goal: goals.count
        case .setting: settings.count
        }
    }

    /// The normal form of these records. Two sets of records that mean the same have equal normal
    /// forms, whatever order their arrays were in.
    ///
    /// Rules:
    /// 1. **One record per UUID and kind.** When a UUID occurs more than once, the occurrence with
    ///    the newest `updatedAt` is kept; when those are equal, the first one met (nested records
    ///    are read before the top-level ``cardio`` list). **Children follow the newer occurrence of
    ///    their parent**, as in a merge (``MergePlan``): when a plan, day, workout, workout exercise
    ///    or nutrition day occurs twice and one occurrence is strictly newer, its list of children
    ///    stands, and a child that only the older occurrence lists is dropped (it was deleted in
    ///    between). When both occurrences have the same `updatedAt`, the children of both are kept.
    /// 2. **Cardio sits where it belongs.** An entry inside a workout gets that workout's id as
    ///    `workoutID`. An entry of the top-level ``cardio`` list whose `workoutID` names a workout of
    ///    these contents moves into that workout; any other entry of the list gets `workoutID = nil`.
    /// 3. **Fixed order.** Exercises and saved foods by name, plans by `sortOrder`, workouts by
    ///    `startedAt`, cardio and measurements by `date`, nutrition days by `dayKey`, nutrition
    ///    items by `loggedAt`, goals by UUID; ties are broken by UUID. Days, items, workout
    ///    exercises and sets are sorted by `sortOrder` / `order`; ties keep their array order.
    /// 4. **The order is stored in the records.** When two children of one parent (days of a plan,
    ///    items of a day, exercises of a workout, sets of an exercise) have the same `sortOrder` /
    ///    `order`, all children of that parent are numbered 0, 1, 2, … in the order of rule 3. A
    ///    file that leaves the field out (every child reads 0) therefore keeps the order of its
    ///    arrays, written into the records, and no longer depends on an array order that a database
    ///    does not keep. `updatedAt` is not touched. Lists without a tie keep their numbers, gaps
    ///    included.
    ///
    /// Canonicalizing twice changes nothing.
    public func canonicalized() -> BackupContents {
        BackupFlatStore(self).contents()
    }
}

// MARK: - Flat form

/// One record without its children, with the id of its parent and its place among its siblings.
struct BackupFlatNode<Record: LiftRecord> {
    /// The record; its child arrays are empty.
    var record: Record
    /// The id of the record that owns this one; `nil` for a top-level record.
    var parent: UUID?
    /// The index the record had in its parent's array. Only breaks ties between equal `order` values.
    var position: Int

    /// Same record under the same parent. `position` is deliberately ignored.
    func hasSameContent(as other: BackupFlatNode<Record>) -> Bool {
        record == other.record && parent == other.parent
    }
}

/// How an occurrence of a record relates to the occurrences of the same UUID read before it.
enum BackupFlatPlacement {
    /// The UUID was not there yet.
    case first
    /// Strictly newer than the occurrence read before: this one is kept now.
    case replaced
    /// Same `updatedAt` as the occurrence read before, which is kept.
    case tied
    /// Strictly older than the occurrence read before, which is kept.
    case lost
}

/// All records of one kind, keyed by UUID.
struct BackupFlatTable<Record: LiftRecord> {
    var nodes: [UUID: BackupFlatNode<Record>] = [:]

    /// Adds a record. A record with the same UUID is replaced only by a strictly newer one.
    /// - Returns: What happened, for the caller that has to decide about the record's children.
    @discardableResult
    mutating func insert(_ record: Record, parent: UUID?, position: Int) -> BackupFlatPlacement {
        if let existing = nodes[record.id] {
            if existing.record.updatedAt > record.updatedAt { return .lost }
            if existing.record.updatedAt == record.updatedAt { return .tied }
            nodes[record.id] = BackupFlatNode(record: record, parent: parent, position: position)
            return .replaced
        }
        nodes[record.id] = BackupFlatNode(record: record, parent: parent, position: position)
        return .first
    }

    /// Adds a child that is listed under one occurrence of its parent.
    ///
    /// Under an occurrence that lost against a strictly newer one (`parentPlacement == .lost`), the
    /// child counts only when the newer occurrence lists it too, that is when it is already here
    /// under the same parent: then the newer of its two versions is kept. Otherwise it is left out.
    /// - Returns: The placement of the child, or `nil` when it was left out.
    @discardableResult
    mutating func insertChild(
        _ record: Record,
        parent: UUID,
        position: Int,
        parentPlacement: BackupFlatPlacement
    ) -> BackupFlatPlacement? {
        if parentPlacement == .lost {
            guard let existing = nodes[record.id], existing.parent == parent else { return nil }
        }
        return insert(record, parent: parent, position: position)
    }

    /// Removes the children of `parent` that are not in `listed`: the list of a strictly newer
    /// occurrence of the parent stands.
    /// - Returns: The ids of the records that were removed.
    @discardableResult
    mutating func removeChildren(of parent: UUID, notIn listed: Set<UUID>) -> [UUID] {
        let gone = nodes.values.filter { $0.parent == parent && !listed.contains($0.record.id) }.map(\.record.id)
        for id in gone {
            nodes[id] = nil
        }
        return gone
    }

    /// The nodes grouped by their parent id.
    func groupedByParent() -> [UUID: [BackupFlatNode<Record>]] {
        var groups: [UUID: [BackupFlatNode<Record>]] = [:]
        for node in nodes.values {
            if let parent = node.parent {
                groups[parent, default: []].append(node)
            }
        }
        return groups
    }
}

/// ``BackupContents`` taken apart into one table per kind of record.
///
/// Every record is stored without its children and knows its parent, so that records can be compared
/// and merged one by one, whatever their depth, and a record that changed its parent is still found.
struct BackupFlatStore {
    var exercises = BackupFlatTable<ExerciseRecord>()
    var plans = BackupFlatTable<PlanRecord>()
    var planDays = BackupFlatTable<PlanDayRecord>()
    var planItems = BackupFlatTable<PlanItemRecord>()
    var workouts = BackupFlatTable<WorkoutRecord>()
    var workoutExercises = BackupFlatTable<WorkoutExerciseRecord>()
    var sets = BackupFlatTable<SetRecord>()
    /// Cardio of both places: `parent` is the workout id, or `nil` for an entry on its own.
    var cardio = BackupFlatTable<CardioRecord>()
    var bodyMeasurements = BackupFlatTable<BodyMeasurementRecord>()
    var dailyNutrition = BackupFlatTable<DailyNutritionRecord>()
    var nutritionItems = BackupFlatTable<NutritionItemRecord>()
    var savedFoods = BackupFlatTable<SavedFoodRecord>()
    var goals = BackupFlatTable<GoalRecord>()
    var settings: [String: String] = [:]

    init() {}

    /// Takes `contents` apart, applying rules 1 and 2 of ``BackupContents/canonicalized()``.
    init(_ contents: BackupContents) {
        for (position, exercise) in contents.exercises.enumerated() {
            exercises.insert(exercise, parent: nil, position: position)
        }

        // A parent that occurs twice: the child list of the strictly newer occurrence stands
        // (rule 1). Children of the older occurrence are taken only where the newer one lists them
        // too (`insertChild`), and when the newer occurrence is read second, the children it does
        // not list are removed again (`removeChildren`), with everything below them.
        for (planPosition, plan) in contents.plans.enumerated() {
            var shell = plan
            shell.days = []
            let planPlacement = plans.insert(shell, parent: nil, position: planPosition)
            for (dayPosition, day) in plan.days.enumerated() {
                var dayShell = day
                dayShell.items = []
                guard let dayPlacement = planDays.insertChild(
                    dayShell, parent: plan.id, position: dayPosition, parentPlacement: planPlacement
                ) else { continue }
                for (itemPosition, item) in day.items.enumerated() {
                    planItems.insertChild(item, parent: day.id, position: itemPosition, parentPlacement: dayPlacement)
                }
                if dayPlacement == .replaced {
                    planItems.removeChildren(of: day.id, notIn: Set(day.items.map(\.id)))
                }
            }
            if planPlacement == .replaced {
                for dayID in planDays.removeChildren(of: plan.id, notIn: Set(plan.days.map(\.id))) {
                    planItems.removeChildren(of: dayID, notIn: [])
                }
            }
        }

        for (workoutPosition, workout) in contents.workouts.enumerated() {
            var shell = workout
            shell.exercises = []
            shell.cardio = []
            let workoutPlacement = workouts.insert(shell, parent: nil, position: workoutPosition)
            for (exercisePosition, exercise) in workout.exercises.enumerated() {
                var exerciseShell = exercise
                exerciseShell.sets = []
                guard let exercisePlacement = workoutExercises.insertChild(
                    exerciseShell, parent: workout.id, position: exercisePosition, parentPlacement: workoutPlacement
                ) else { continue }
                for (setPosition, set) in exercise.sets.enumerated() {
                    sets.insertChild(set, parent: exercise.id, position: setPosition, parentPlacement: exercisePlacement)
                }
                if exercisePlacement == .replaced {
                    sets.removeChildren(of: exercise.id, notIn: Set(exercise.sets.map(\.id)))
                }
            }
            for (cardioPosition, entry) in workout.cardio.enumerated() {
                var owned = entry
                owned.workoutID = workout.id
                cardio.insertChild(owned, parent: workout.id, position: cardioPosition, parentPlacement: workoutPlacement)
            }
            if workoutPlacement == .replaced {
                for exerciseID in workoutExercises.removeChildren(of: workout.id, notIn: Set(workout.exercises.map(\.id))) {
                    sets.removeChildren(of: exerciseID, notIn: [])
                }
                cardio.removeChildren(of: workout.id, notIn: Set(workout.cardio.map(\.id)))
            }
        }

        for (position, entry) in contents.cardio.enumerated() {
            var placed = entry
            if let workoutID = entry.workoutID, workouts.nodes[workoutID] == nil {
                placed.workoutID = nil
            }
            cardio.insert(placed, parent: placed.workoutID, position: position)
        }

        for (position, measurement) in contents.bodyMeasurements.enumerated() {
            bodyMeasurements.insert(measurement, parent: nil, position: position)
        }

        for (dayPosition, day) in contents.dailyNutrition.enumerated() {
            var shell = day
            shell.items = []
            let dayPlacement = dailyNutrition.insert(shell, parent: nil, position: dayPosition)
            for (itemPosition, item) in day.items.enumerated() {
                nutritionItems.insertChild(item, parent: day.id, position: itemPosition, parentPlacement: dayPlacement)
            }
            if dayPlacement == .replaced {
                nutritionItems.removeChildren(of: day.id, notIn: Set(day.items.map(\.id)))
            }
        }

        for (position, food) in contents.savedFoods.enumerated() {
            savedFoods.insert(food, parent: nil, position: position)
        }
        for (position, goal) in contents.goals.enumerated() {
            goals.insert(goal, parent: nil, position: position)
        }
        settings = contents.settings
    }

    /// Puts the tables back together in the fixed order of ``BackupContents/canonicalized()``.
    /// A record whose parent is not in its parent's table is left out.
    func contents() -> BackupContents {
        let itemsByDay = planItems.groupedByParent()
        let daysByPlan = planDays.groupedByParent()
        let setsByExercise = sets.groupedByParent()
        let exercisesByWorkout = workoutExercises.groupedByParent()
        let cardioByWorkout = cardio.groupedByParent()
        let itemsByNutritionDay = nutritionItems.groupedByParent()

        let builtPlans = Self.sorted(Array(plans.nodes.values), by: \.sortOrder).map { plan -> PlanRecord in
            var built = plan
            built.days = Self.sortedByOrder(daysByPlan[plan.id] ?? [], order: \.sortOrder).map { day in
                var builtDay = day
                builtDay.items = Self.sortedByOrder(itemsByDay[day.id] ?? [], order: \.order)
                return builtDay
            }
            return built
        }

        let builtWorkouts = Self.sorted(Array(workouts.nodes.values), by: \.startedAt).map { workout -> WorkoutRecord in
            var built = workout
            built.exercises = Self.sortedByOrder(exercisesByWorkout[workout.id] ?? [], order: \.order).map { exercise in
                var builtExercise = exercise
                builtExercise.sets = Self.sortedByOrder(setsByExercise[exercise.id] ?? [], order: \.order)
                return builtExercise
            }
            built.cardio = Self.sorted(cardioByWorkout[workout.id] ?? [], by: \.date)
            return built
        }

        let builtNutrition = Self.sorted(Array(dailyNutrition.nodes.values), by: \.dayKey.backupSortKey).map { day -> DailyNutritionRecord in
            var built = day
            built.items = Self.sorted(itemsByNutritionDay[day.id] ?? [], by: \.loggedAt)
            return built
        }

        return BackupContents(
            exercises: Self.sorted(Array(exercises.nodes.values), by: \.name.backupSortKey),
            plans: builtPlans,
            workouts: builtWorkouts,
            cardio: Self.sorted(cardio.nodes.values.filter { $0.parent == nil }, by: \.date),
            bodyMeasurements: Self.sorted(Array(bodyMeasurements.nodes.values), by: \.date),
            dailyNutrition: builtNutrition,
            savedFoods: Self.sorted(Array(savedFoods.nodes.values), by: \.name.backupSortKey),
            goals: Self.sorted(Array(goals.nodes.values), by: \.id.uuidString),
            settings: settings
        )
    }

    /// Records sorted by `key`, ties broken by UUID text.
    private static func sorted<Record: LiftRecord, Key: Comparable>(
        _ nodes: [BackupFlatNode<Record>],
        by key: (Record) -> Key
    ) -> [Record] {
        nodes
            .map { (key: key($0.record), id: $0.record.id.uuidString, record: $0.record) }
            .sorted { $0.key != $1.key ? $0.key < $1.key : $0.id < $1.id }
            .map(\.record)
    }

    /// Records sorted by an order field; ties keep their array position, then UUID text. When two
    /// of them have the same order value, all are numbered 0, 1, 2, … in that sequence (rule 4 of
    /// ``BackupContents/canonicalized()``), so the result never holds a tie.
    private static func sortedByOrder<Record: LiftRecord>(
        _ nodes: [BackupFlatNode<Record>],
        order: WritableKeyPath<Record, Int>
    ) -> [Record] {
        var records = nodes
            .map { (order: $0.record[keyPath: order], position: $0.position, id: $0.record.id.uuidString, record: $0.record) }
            .sorted { lhs, rhs in
                if lhs.order != rhs.order { return lhs.order < rhs.order }
                if lhs.position != rhs.position { return lhs.position < rhs.position }
                return lhs.id < rhs.id
            }
            .map(\.record)
        let hasTie = zip(records, records.dropFirst()).contains { $0[keyPath: order] == $1[keyPath: order] }
        if hasTie {
            for index in records.indices {
                records[index][keyPath: order] = index
            }
        }
        return records
    }
}

/// A string compared by its UTF-8 bytes, so that the order never depends on a locale or on the
/// Unicode tables of the platform.
struct BackupUTF8Key: Comparable {
    let bytes: [UInt8]

    static func < (lhs: BackupUTF8Key, rhs: BackupUTF8Key) -> Bool {
        lhs.bytes.lexicographicallyPrecedes(rhs.bytes)
    }
}

extension String {
    /// The string as a key that sorts by UTF-8 bytes.
    var backupSortKey: BackupUTF8Key { BackupUTF8Key(bytes: Array(utf8)) }
}
