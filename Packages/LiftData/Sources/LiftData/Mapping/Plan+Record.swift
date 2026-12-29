import Foundation
import LiftCore
import SwiftData

// MARK: - Plan

extension Plan: RecordBacked {
    /// The days sorted by ``PlanDay/sortOrder`` (ties by UUID).
    public var orderedDays: [PlanDay] {
        sortedChildren(days) { $0.sortOrder }
    }

    /// The plan as a LiftCore record, with its days and their items in order.
    public var record: PlanRecord {
        PlanRecord(
            id: uuid,
            name: name,
            isActive: isActive,
            sortOrder: sortOrder,
            days: orderedDays.map(\.record),
            blockStartDate: blockStartDate,
            blockLengthWeeks: blockLengthWeeks,
            deloadEveryWeeks: deloadEveryWeeks,
            updatedAt: updatedAt
        )
    }

    /// Makes the plan equal to `record` (see ``RecordBacked/apply(_:context:)``): days and items
    /// are inserted or updated by UUID, and those the record does not list are deleted.
    public func apply(_ record: PlanRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the plans with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<Plan> {
        #Predicate<Plan> { $0.uuid == uuid }
    }
}

extension Plan: SessionApplicable {
    func apply(_ record: PlanRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.name, to: record.name)
        setIfChanged(\.isActive, to: record.isActive)
        setIfChanged(\.sortOrder, to: record.sortOrder)
        setIfChanged(\.blockStartDate, to: record.blockStartDate)
        setIfChanged(\.blockLengthWeeks, to: record.blockLengthWeeks)
        setIfChanged(\.deloadEveryWeeks, to: record.deloadEveryWeeks)
        try session.sync(record.days, of: self, current: days, link: \PlanDay.plan)
    }
}

// MARK: - PlanDay

extension PlanDay: RecordBacked {
    /// The items sorted by ``PlanItem/order`` (ties by UUID).
    public var orderedItems: [PlanItem] {
        sortedChildren(items) { $0.order }
    }

    /// The day as a LiftCore record, with its items in order.
    public var record: PlanDayRecord {
        PlanDayRecord(
            id: uuid,
            name: name,
            weekday: weekday,
            colorHex: colorHex,
            sortOrder: sortOrder,
            items: orderedItems.map(\.record),
            updatedAt: updatedAt
        )
    }

    /// Makes the day equal to `record` (see ``RecordBacked/apply(_:context:)``). The owning plan is
    /// not changed. Workouts that refer to a newly inserted day by UUID are linked to it.
    public func apply(_ record: PlanDayRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the plan days with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<PlanDay> {
        #Predicate<PlanDay> { $0.uuid == uuid }
    }
}

extension PlanDay: SessionApplicable {
    func apply(_ record: PlanDayRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.name, to: record.name)
        setIfChanged(\.weekday, to: record.weekday)
        setIfChanged(\.colorHex, to: record.colorHex)
        setIfChanged(\.sortOrder, to: record.sortOrder)
        try session.sync(record.items, of: self, current: items, link: \PlanItem.planDay)
    }

    var owner: (any RecordBacked)? { plan }
}

// MARK: - PlanItem

extension PlanItem: RecordBacked {
    /// The item as a LiftCore record.
    public var record: PlanItemRecord {
        PlanItemRecord(
            id: uuid,
            exerciseID: exerciseID,
            order: order,
            plannedSets: plannedSets,
            repMinOverride: repMinOverride,
            repMaxOverride: repMaxOverride,
            restSecondsOverride: restSecondsOverride,
            stepKgOverride: stepKgOverride,
            supersetGroup: supersetGroup,
            updatedAt: updatedAt
        )
    }

    /// Makes the item equal to `record` (see ``RecordBacked/apply(_:context:)``). The owning day is
    /// not changed. ``exercise`` is linked when the store holds the exercise named by `exerciseID`.
    public func apply(_ record: PlanItemRecord, context: ModelContext) throws {
        try UpsertSession.apply(record, to: self, in: context)
    }

    /// A predicate that matches the plan items with the given ``uuid``.
    public static func predicate(uuid: UUID) -> Predicate<PlanItem> {
        #Predicate<PlanItem> { $0.uuid == uuid }
    }

    /// Points the item at another exercise: sets ``exerciseID`` and the ``exercise`` link together.
    /// Does not change ``updatedAt``; call ``RecordBacked/touch(at:)`` as well.
    public func setExercise(_ exercise: Exercise) {
        exerciseID = exercise.uuid
        self.exercise = exercise
    }
}

extension PlanItem: SessionApplicable {
    func apply(_ record: PlanItemRecord, session: UpsertSession) throws {
        setIfChanged(\.uuid, to: record.id)
        setIfChanged(\.updatedAt, to: record.updatedAt)
        setIfChanged(\.exerciseID, to: record.exerciseID)
        setIfChanged(\.order, to: record.order)
        setIfChanged(\.plannedSets, to: record.plannedSets)
        setIfChanged(\.repMinOverride, to: record.repMinOverride)
        setIfChanged(\.repMaxOverride, to: record.repMaxOverride)
        setIfChanged(\.restSecondsOverride, to: record.restSecondsOverride)
        setIfChanged(\.stepKgOverride, to: record.stepKgOverride)
        setIfChanged(\.supersetGroup, to: record.supersetGroup)
        let target = try session.exercise(for: record.exerciseID, current: exercise)
        if !UpsertSession.isSame(exercise, target) {
            exercise = target
        }
    }

    var owner: (any RecordBacked)? { planDay }
}
