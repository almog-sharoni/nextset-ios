import Foundation
import SwiftData

/// A training plan: the stored form of `PlanRecord`. It owns its days.
@Model
public final class Plan {
    #Index<Plan>([\.uuid])

    /// Stable identity (`PlanRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed. Adding, removing or moving a day changes it too.
    public var updatedAt: Date = Date.distantPast
    /// The plan's name.
    public var name: String = ""
    /// `true` for the plan the Today screen follows.
    public var isActive: Bool = false
    /// Position of the plan in the list of saved plans.
    public var sortOrder: Int = 0
    /// Start of the training block, if the plan uses blocks.
    public var blockStartDate: Date?
    /// Length of a training block in weeks, if the plan uses blocks.
    public var blockLengthWeeks: Int?
    /// Every how many weeks a planned lighter week falls, if any.
    public var deloadEveryWeeks: Int?

    /// The workout days, in no particular order; use ``orderedDays``. Deleting the plan deletes them.
    @Relationship(deleteRule: .cascade, inverse: \PlanDay.plan)
    public var days: [PlanDay]? = []

    /// Creates a blank plan with a new random ``uuid``.
    public init() {}
}

/// One workout of a plan ("Upper A"): the stored form of `PlanDayRecord`. It owns its items.
@Model
public final class PlanDay {
    #Index<PlanDay>([\.uuid])

    /// Stable identity (`PlanDayRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed. Adding, removing or moving an item changes it too.
    public var updatedAt: Date = Date.distantPast
    /// The workout's name.
    public var name: String = ""
    /// The planned weekday, 1 = Sunday … 7 = Saturday; `nil` for no fixed weekday.
    public var weekday: Int?
    /// The workout's colour as a hex string such as `"#C8202F"`; `""` for none.
    public var colorHex: String = ""
    /// Position of the day within the plan.
    public var sortOrder: Int = 0

    /// The plan that owns this day.
    public var plan: Plan?

    /// The planned exercises, in no particular order; use ``orderedItems``. Deleting the day
    /// deletes them.
    @Relationship(deleteRule: .cascade, inverse: \PlanItem.planDay)
    public var items: [PlanItem]? = []

    /// The workouts that were started from this day. Deleting the day clears their
    /// ``Workout/planDay`` link; their ``Workout/planDayID``, name and colour stay.
    @Relationship(deleteRule: .nullify, inverse: \Workout.planDay)
    public var workouts: [Workout]? = []

    /// Creates a blank plan day with a new random ``uuid``.
    public init() {}
}

/// One exercise of a plan day: the stored form of `PlanItemRecord`.
@Model
public final class PlanItem {
    #Index<PlanItem>([\.uuid])

    /// Stable identity (`PlanItemRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// The ``Exercise/uuid`` of the planned exercise. It is kept when the exercise itself is not
    /// in the store, so that the record survives a round trip unchanged.
    public var exerciseID: UUID = UUID()
    /// Position of the exercise within the day.
    public var order: Int = 0
    /// Number of working sets planned.
    public var plannedSets: Int = 0
    /// Overrides the exercise's bottom of the rep range for this day, if set.
    public var repMinOverride: Int?
    /// Overrides the exercise's top of the rep range for this day, if set.
    public var repMaxOverride: Int?
    /// Overrides the exercise's rest time for this day, if set.
    public var restSecondsOverride: Int?
    /// Overrides the exercise's weight step for this day, if set.
    public var stepKgOverride: Double?
    /// Items of one day that share the same number form a superset; `nil` when done on its own.
    public var supersetGroup: Int?

    /// The day that owns this item.
    public var planDay: PlanDay?

    /// The planned exercise, when it is in the store; `nil` otherwise. Kept in step with
    /// ``exerciseID`` by the mapping code; set both through ``setExercise(_:)``.
    public var exercise: Exercise?

    /// Creates a blank plan item with a new random ``uuid``.
    public init() {}
}
