import Foundation
import LiftCore
import SwiftData

// MARK: - DailyNutrition

extension DailyNutrition: RecordBacked {
    /// The items sorted by ``NutritionItem/loggedAt`` (ties by UUID).
    public var orderedItems: [NutritionItem] {
        sortedChildren(items) { $0.loggedAt }
    }

    /// The day as a LiftCore record, with its items in the order they were logged.
    public var record: DailyNutritionRecord {
        DailyNutritionRecord(
            id: uuid,
            dayKey: dayKey,
            steps: steps,
            items: orderedItems.map(\.record),
            updatedAt: updatedAt
        )
    }

    /// Makes the day equal to `record` (see ``RecordBacked/apply(_:context:)``): items are inserted
    /// or updated by UUID, and those the record does not list are deleted.
    public func apply(_ record: DailyNutritionRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the nutrition days with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<DailyNutrition> {
        #Predicate<DailyNutrition> { $0.uuid == uuid }
    }
}

extension DailyNutrition: SessionApplicable {
    func apply(_ record: DailyNutritionRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.dayKey, to: record.dayKey)
        setIfChanged(\.steps, to: record.steps)
        try session.sync(record.items, of: self, current: items, link: \NutritionItem.day)
    }
}

// MARK: - NutritionItem

extension NutritionItem: RecordBacked {
    /// The item as a LiftCore record.
    public var record: NutritionItemRecord {
        NutritionItemRecord(
            id: uuid,
            name: name,
            proteinGrams: proteinGrams,
            calories: calories,
            loggedAt: loggedAt,
            updatedAt: updatedAt
        )
    }

    /// Makes the item equal to `record` (see ``RecordBacked/apply(_:context:)``). The owning day is
    /// not changed.
    public func apply(_ record: NutritionItemRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the food items with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<NutritionItem> {
        #Predicate<NutritionItem> { $0.uuid == uuid }
    }
}

extension NutritionItem: SessionApplicable {
    func apply(_ record: NutritionItemRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.name, to: record.name)
        setIfChanged(\.proteinGrams, to: record.proteinGrams)
        setIfChanged(\.calories, to: record.calories)
        setIfChanged(\.loggedAt, to: record.loggedAt)
    }

    var owner: (any RecordBacked)? { day }
}

// MARK: - SavedFood

extension SavedFood: RecordBacked {
    /// The saved food as a LiftCore record.
    public var record: SavedFoodRecord {
        SavedFoodRecord(
            id: uuid,
            name: name,
            proteinGrams: proteinGrams,
            calories: calories,
            updatedAt: updatedAt
        )
    }

    /// Makes the saved food equal to `record` (see ``RecordBacked/apply(_:context:)``).
    public func apply(_ record: SavedFoodRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the saved foods with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<SavedFood> {
        #Predicate<SavedFood> { $0.uuid == uuid }
    }
}

extension SavedFood: SessionApplicable {
    func apply(_ record: SavedFoodRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.name, to: record.name)
        setIfChanged(\.proteinGrams, to: record.proteinGrams)
        setIfChanged(\.calories, to: record.calories)
    }
}
