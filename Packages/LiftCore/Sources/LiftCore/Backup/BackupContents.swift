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
/// written to a file and compared in a merge.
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
    ///    are read before the top-level ``cardio`` list).
    /// 2. **Cardio sits where it belongs.** An entry inside a workout gets that workout's id as
    ///    `workoutID`. An entry of the top-level ``cardio`` list whose `workoutID` names a workout of
    ///    these contents moves into that workout; any other entry of the list gets `workoutID = nil`.
    /// 3. **Fixed order.** Exercises and saved foods by name, plans by `sortOrder`, workouts by
    ///    `startedAt`, cardio and measurements by `date`, nutrition days by `dayKey`, nutrition
    ///    items by `loggedAt`, goals by UUID; ties are broken by UUID. Days, items, workout
    ///    exercises and sets are sorted by `sortOrder` / `order`; ties keep their array order.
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

/// All records of one kind, keyed by UUID.
struct BackupFlatTable<Record: LiftRecord> {
    var nodes: [UUID: BackupFlatNode<Record>] = [:]

    /// Adds a record. A record with the same UUID is replaced only by a strictly newer one.
    mutating func insert(_ record: Record, parent: UUID?, position: Int) {
        if let existing = nodes[record.id], existing.record.updatedAt >= record.updatedAt {
            return
        }
        nodes[record.id] = BackupFlatNode(record: record, parent: parent, position: position)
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

        for (planPosition, plan) in contents.plans.enumerated() {
            var shell = plan
            shell.days = []
            plans.insert(shell, parent: nil, position: planPosition)
            for (dayPosition, day) in plan.days.enumerated() {
                var dayShell = day
                dayShell.items = []
                planDays.insert(dayShell, parent: plan.id, position: dayPosition)
                for (itemPosition, item) in day.items.enumerated() {
                    planItems.insert(item, parent: day.id, position: itemPosition)
                }
            }
        }

        for (workoutPosition, workout) in contents.workouts.enumerated() {
            var shell = workout
            shell.exercises = []
            shell.cardio = []
            workouts.insert(shell, parent: nil, position: workoutPosition)
            for (exercisePosition, exercise) in workout.exercises.enumerated() {
                var exerciseShell = exercise
                exerciseShell.sets = []
                workoutExercises.insert(exerciseShell, parent: workout.id, position: exercisePosition)
                for (setPosition, set) in exercise.sets.enumerated() {
                    sets.insert(set, parent: exercise.id, position: setPosition)
                }
            }
            for (cardioPosition, entry) in workout.cardio.enumerated() {
                var owned = entry
                owned.workoutID = workout.id
                cardio.insert(owned, parent: workout.id, position: cardioPosition)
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
            dailyNutrition.insert(shell, parent: nil, position: dayPosition)
            for (itemPosition, item) in day.items.enumerated() {
                nutritionItems.insert(item, parent: day.id, position: itemPosition)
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

    /// Records sorted by an order field; ties keep their array position, then UUID text.
    private static func sortedByOrder<Record: LiftRecord>(
        _ nodes: [BackupFlatNode<Record>],
        order: (Record) -> Int
    ) -> [Record] {
        nodes
            .map { (order: order($0.record), position: $0.position, id: $0.record.id.uuidString, record: $0.record) }
            .sorted { lhs, rhs in
                if lhs.order != rhs.order { return lhs.order < rhs.order }
                if lhs.position != rhs.position { return lhs.position < rhs.position }
                return lhs.id < rhs.id
            }
            .map(\.record)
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
