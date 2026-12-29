import Foundation
import SwiftData

/// What was eaten and walked on one local day: the stored form of `DailyNutritionRecord`. It owns
/// its items.
@Model
public final class DailyNutrition {
    #Index<DailyNutrition>([\.uuid], [\.dayKey])

    /// Stable identity (`DailyNutritionRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed. Adding or removing an item changes it too.
    public var updatedAt: Date = Date.distantPast
    /// The local day as `"yyyy-MM-dd"`.
    public var dayKey: String = ""
    /// Steps walked that day; `nil` when not known.
    public var steps: Int?

    /// The food items, in no particular order; use ``orderedItems``. Deleting the day deletes them.
    @Relationship(deleteRule: .cascade, inverse: \NutritionItem.day)
    public var items: [NutritionItem]? = []

    /// Creates a blank nutrition day with a new random ``uuid``.
    public init() {}
}

/// One food item logged on a day: the stored form of `NutritionItemRecord`.
@Model
public final class NutritionItem {
    #Index<NutritionItem>([\.uuid])

    /// Stable identity (`NutritionItemRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// What was eaten; `""` for a quick add without a name.
    public var name: String = ""
    /// Protein in grams; `nil` when not known.
    public var proteinGrams: Double?
    /// Energy in kcal; `nil` when not known.
    public var calories: Double?
    /// When the item was logged.
    public var loggedAt: Date = Date.distantPast

    /// The day that owns this item.
    public var day: DailyNutrition?

    /// Creates a blank food item with a new random ``uuid``.
    public init() {}
}

/// A food saved for quick logging: the stored form of `SavedFoodRecord`.
@Model
public final class SavedFood {
    #Index<SavedFood>([\.uuid])

    /// Stable identity (`SavedFoodRecord.id`).
    public var uuid: UUID = UUID()
    /// When the record was last changed.
    public var updatedAt: Date = Date.distantPast
    /// The food's name.
    public var name: String = ""
    /// Protein in grams per serving; `nil` when not known.
    public var proteinGrams: Double?
    /// Energy in kcal per serving; `nil` when not known.
    public var calories: Double?

    /// Creates a blank saved food with a new random ``uuid``.
    public init() {}
}
