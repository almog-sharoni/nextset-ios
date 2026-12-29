import Foundation
import SwiftData

/// The lifter's body-weight goal and daily targets: the stored form of `GoalRecord`. Every value
/// is optional; nothing is assumed.
@Model
public final class Goal {
    #Index<Goal>([\.uuid])

    /// Stable identity (`GoalRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// Body weight in kg at the start; `nil` when not set.
    public var startWeightKg: Double?
    /// When the goal period started; `nil` when not set.
    public var startDate: Date?
    /// Lower end of the target weight range in kg; `nil` when not set.
    public var targetMinKg: Double?
    /// Upper end of the target weight range in kg; `nil` when not set.
    public var targetMaxKg: Double?
    /// The date by which the target range should be reached; `nil` when not set.
    public var targetDate: Date?
    /// Daily protein target in grams; `nil` when not set.
    public var dailyProteinGrams: Double?
    /// Daily energy target in kcal; `nil` when not set.
    public var dailyCalories: Double?
    /// Daily step target; `nil` when not set.
    public var dailySteps: Int?
    /// Weekly cardio target in minutes; `nil` when not set.
    public var weeklyCardioMinutes: Int?

    /// Creates a blank goal with a new random ``uuid``.
    public init() {}
}
