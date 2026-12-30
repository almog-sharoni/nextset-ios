import Foundation
import LiftCore
import SwiftData

/// Reading and editing training plans: plans, their workout days and the exercises of each day.
///
/// Several plans can be stored; at most one is active (``activePlan()``), and Today works from it.
///
/// Editing a plan never changes a workout: a workout holds its own copies of the name, the colour
/// and every effective value from the moment it was started, and deleting a plan day or a plan
/// leaves the workouts that came from it in the history.
///
/// Every call saves at once and returns the changed record as it is stored. `now` is the time of
/// the change, for `updatedAt`: the record whose own fields change is stamped, and adding,
/// removing or moving a child also stamps its parent. Deletes take an optional ``UndoService``.
@MainActor
public struct PlanStore {
    /// The context the store reads and writes.
    public let context: ModelContext

    let core: StoreCore

    /// Creates a store on a context, normally the container's `mainContext`.
    public init(context: ModelContext) {
        self.context = context
        core = StoreCore(context: context)
    }

    /// The change counters of the container: observe ``StoreChanges/plans``.
    public var changes: StoreChanges { core.changes }

    // MARK: Reading

    /// All plans with their days and items, sorted by ``PlanRecord/sortOrder``.
    public func plans() throws(StoreError) -> [PlanRecord] {
        try core.run {
            try core.records.planRecords()
        }
    }

    /// The active plan, or `nil` when no plan is active. Should the store ever hold several active
    /// plans (two devices), the one changed last is returned, the rule a restore uses.
    public func activePlan() throws(StoreError) -> PlanRecord? {
        try core.run {
            try core.records.planRecords()
                .filter(\.isActive)
                .max { lhs, rhs in
                    if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt < rhs.updatedAt }
                    return lhs.id.uuidString > rhs.id.uuidString
                }
        }
    }

    /// The plan with the given UUID; `nil` when there is none.
    public func plan(id: UUID) throws(StoreError) -> PlanRecord? {
        try core.run {
            try core.records.record(Plan.self, uuid: id)
        }
    }

    /// The plan day with the given UUID, with its items; `nil` when there is none.
    public func planDay(id: UUID) throws(StoreError) -> PlanDayRecord? {
        try core.run {
            try core.records.record(PlanDay.self, uuid: id)
        }
    }

    // MARK: Plans

    /// Creates an empty plan and puts it after the existing ones.
    /// - Parameters:
    ///   - name: The plan's name.
    ///   - activate: `true` to make it the active plan; `nil` (the default) makes it active only
    ///     when no other plan is.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new plan; random by default.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the name is blank.
    @discardableResult
    public func createPlan(
        name: String,
        activate: Bool? = nil,
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> PlanRecord {
        try core.run {
            let cleanedName = try Self.cleanName(name)
            let existing = try core.records.planRecords()
            let isActive = activate ?? !existing.contains(where: \.isActive)
            if isActive {
                try deactivate(existing, now: now)
            }
            let plan = SeedData.emptyPlan(
                id: id,
                name: cleanedName,
                isActive: isActive,
                sortOrder: (existing.map(\.sortOrder).max() ?? -1) + 1,
                updatedAt: now
            )
            return try write(plan)
        }
    }

    /// Renames a plan.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the name is blank.
    @discardableResult
    public func renamePlan(_ planID: UUID, to name: String, now: Date = Date()) throws(StoreError) -> PlanRecord {
        try editPlan(planID) { plan in
            let cleanedName = try Self.cleanName(name)
            guard plan.name != cleanedName else { return }
            plan.name = cleanedName
            plan.updatedAt = now
        }
    }

    /// Makes a plan the active one. Every other plan becomes inactive.
    @discardableResult
    public func setActivePlan(_ planID: UUID, now: Date = Date()) throws(StoreError) -> PlanRecord {
        try core.run {
            let all = try core.records.planRecords()
            guard var plan = all.first(where: { $0.id == planID }) else {
                throw StoreError.notFound(.plan, planID)
            }
            try deactivate(all.filter { $0.id != planID }, now: now)
            if !plan.isActive {
                plan.isActive = true
                plan.updatedAt = now
            }
            return try write(plan)
        }
    }

    /// Sets the training block of a plan: when it starts, how many weeks it has and after how many
    /// weeks a lighter week comes (``Schedule`` reads them). `nil` clears a value.
    @discardableResult
    public func setBlock(
        ofPlan planID: UUID,
        startDate: Date?,
        lengthWeeks: Int?,
        deloadEveryWeeks: Int?,
        now: Date = Date()
    ) throws(StoreError) -> PlanRecord {
        try editPlan(planID) { plan in
            let length = lengthWeeks.flatMap { $0 > 0 ? $0 : nil }
            let deload = deloadEveryWeeks.flatMap { $0 > 0 ? $0 : nil }
            guard plan.blockStartDate != startDate || plan.blockLengthWeeks != length
                || plan.deloadEveryWeeks != deload
            else { return }
            plan.blockStartDate = startDate
            plan.blockLengthWeeks = length
            plan.deloadEveryWeeks = deload
            plan.updatedAt = now
        }
    }

    /// Puts the plans into the given order. Plans the list does not name keep their relative
    /// order and follow the named ones.
    /// - Returns: All plans in the new order.
    @discardableResult
    public func reorderPlans(_ ids: [UUID], now: Date = Date()) throws(StoreError) -> [PlanRecord] {
        try core.run {
            let all = try core.records.planRecords()
            let ordered = Self.arranged(all, by: ids)
            var changed = false
            for (index, plan) in ordered.enumerated() where plan.sortOrder != index {
                var moved = plan
                moved.sortOrder = index
                moved.updatedAt = now
                try core.records.upsert(moved, save: false)
                changed = true
            }
            if changed {
                try core.save()
                core.changes.plansChanged()
            }
            return try core.records.planRecords()
        }
    }

    /// Deletes a plan with its days and items. Workouts that were started from it stay in the
    /// history. No other plan becomes active by itself.
    /// - Parameters:
    ///   - planID: The plan.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    public func deletePlan(_ planID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) {
        try core.run {
            guard let old = try core.records.record(Plan.self, uuid: planID) else {
                throw StoreError.notFound(.plan, planID)
            }
            try core.records.delete(Plan.self, uuid: planID, now: now, save: false)
            try core.save()
            core.changes.plansChanged()
            undo?.register(kind: .plan, snapshots: [.plan(old)], now: now) { undoTime in
                _ = try restorePlan(old, now: undoTime)
            }
        }
    }

    /// Puts a deleted plan back exactly as it was, with its days, its items and the same UUIDs
    /// (undo). When it was the active plan, it is active again and a plan that was activated in
    /// the meantime becomes inactive.
    /// - Parameters:
    ///   - plan: The record as it was before the delete.
    ///   - now: The time of the change (for a plan that has to be made inactive).
    @discardableResult
    public func restorePlan(_ plan: PlanRecord, now: Date = Date()) throws(StoreError) -> PlanRecord {
        try core.run {
            if plan.isActive {
                try deactivate(try core.records.planRecords().filter { $0.id != plan.id }, now: now)
            }
            return try write(plan)
        }
    }

    // MARK: Workout days

    /// Adds a workout day to the end of a plan. Without a colour it gets the next plate colour no
    /// day of the plan uses (``SeedData/nextPlateColor(avoiding:)``).
    /// - Parameters:
    ///   - planID: The plan.
    ///   - name: The day's name.
    ///   - weekday: 1 = Sunday … 7 = Saturday; `nil` for a day without a fixed weekday.
    ///   - colorHex: The colour as `#RRGGBB`; `nil` for the next free plate colour.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new day; random by default.
    /// - Returns: The new day.
    /// - Throws: ``StoreError/invalidValue(field:)`` for a blank name or a weekday outside 1...7.
    @discardableResult
    public func addDay(
        toPlan planID: UUID,
        name: String,
        weekday: Int? = nil,
        colorHex: String? = nil,
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> PlanDayRecord {
        try core.run {
            var plan = try requirePlan(planID)
            var newDay = SeedData.newPlanDay(
                id: id,
                name: try Self.cleanName(name),
                weekday: try Self.checkedWeekday(weekday),
                after: plan.days,
                updatedAt: now
            )
            if let colorHex {
                newDay.colorHex = colorHex
            }
            plan.days.append(newDay)
            plan.updatedAt = now
            return try storedDay(id, in: try write(plan))
        }
    }

    /// Renames a workout day. Workouts already logged keep the name they were started with.
    /// - Throws: ``StoreError/invalidValue(field:)`` when the name is blank.
    @discardableResult
    public func renameDay(_ dayID: UUID, to name: String, now: Date = Date()) throws(StoreError) -> PlanDayRecord {
        try updateDay(dayID, now: now) { $0.name = name }
    }

    /// Sets the weekday of a workout day: 1 = Sunday … 7 = Saturday, `nil` for "any day".
    /// - Throws: ``StoreError/invalidValue(field:)`` for a weekday outside 1...7.
    @discardableResult
    public func setWeekday(_ weekday: Int?, ofDay dayID: UUID, now: Date = Date()) throws(StoreError) -> PlanDayRecord {
        try updateDay(dayID, now: now) { $0.weekday = weekday }
    }

    /// Sets the colour of a workout day as `#RRGGBB`. Workouts already logged keep their colour.
    @discardableResult
    public func setColor(_ colorHex: String, ofDay dayID: UUID, now: Date = Date()) throws(StoreError) -> PlanDayRecord {
        try updateDay(dayID, now: now) { $0.colorHex = colorHex }
    }

    /// Changes the name, the weekday and the colour of a workout day in one write. Changes to
    /// `id`, `sortOrder`, `items` and `updatedAt` are discarded.
    /// - Parameters:
    ///   - dayID: The day.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the day.
    /// - Throws: ``StoreError/invalidValue(field:)`` for a blank name or a weekday outside 1...7.
    @discardableResult
    public func updateDay(
        _ dayID: UUID,
        now: Date = Date(),
        _ change: (inout PlanDayRecord) -> Void
    ) throws(StoreError) -> PlanDayRecord {
        try core.run {
            var plan = try requirePlan(containingDay: dayID)
            guard let index = plan.days.firstIndex(where: { $0.id == dayID }) else {
                throw StoreError.notFound(.planDay, dayID)
            }
            let old = plan.days[index]
            var new = old
            change(&new)
            new.id = old.id
            new.sortOrder = old.sortOrder
            new.items = old.items
            new.updatedAt = old.updatedAt
            new.name = try Self.cleanName(new.name)
            new.weekday = try Self.checkedWeekday(new.weekday)
            guard new != old else { return old }
            new.updatedAt = now
            plan.days[index] = new
            return try storedDay(dayID, in: try write(plan))
        }
    }

    /// Moves workout days the way a list's drag-and-drop reports it (`onMove`).
    /// - Parameters:
    ///   - planID: The plan.
    ///   - offsets: Positions in plan order.
    ///   - destination: The position to insert before.
    ///   - now: The time of the change.
    @discardableResult
    public func moveDays(
        inPlan planID: UUID,
        fromOffsets offsets: IndexSet,
        toOffset destination: Int,
        now: Date = Date()
    ) throws(StoreError) -> PlanRecord {
        try editPlan(planID) { plan in
            Self.renumber(&plan, days: plan.orderedDays.moving(fromOffsets: offsets, toOffset: destination), now: now)
        }
    }

    /// Puts the workout days of a plan into the given order. Days the list does not name keep
    /// their relative order and follow the named ones.
    @discardableResult
    public func reorderDays(inPlan planID: UUID, order ids: [UUID], now: Date = Date()) throws(StoreError) -> PlanRecord {
        try editPlan(planID) { plan in
            Self.renumber(&plan, days: Self.arranged(plan.orderedDays, by: ids), now: now)
        }
    }

    /// Deletes a workout day with its items. Workouts that were started from it stay in the
    /// history, with their name, colour and sets.
    /// - Parameters:
    ///   - dayID: The day.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    /// - Returns: The plan without the day.
    @discardableResult
    public func deleteDay(_ dayID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) -> PlanRecord {
        try core.run {
            var plan = try requirePlan(containingDay: dayID)
            guard let old = plan.days.first(where: { $0.id == dayID }) else {
                throw StoreError.notFound(.planDay, dayID)
            }
            let planID = plan.id
            plan.days.removeAll { $0.id == dayID }
            plan.updatedAt = now
            let stored = try write(plan)
            undo?.register(kind: .planDay, snapshots: [.planDay(old, planID: planID)], now: now) { undoTime in
                _ = try restoreDay(old, toPlan: planID, now: undoTime)
            }
            return stored
        }
    }

    /// Puts a deleted workout day back with its items, its UUIDs and its place (undo). When
    /// another day has taken its ``PlanDayRecord/sortOrder`` since, it goes before that day and
    /// the days are numbered again.
    /// - Parameters:
    ///   - day: The record as it was before the delete.
    ///   - planID: The plan it belonged to.
    ///   - now: The time of the change (the plan is stamped with it).
    /// - Returns: The plan with the day; the plan as it is when it already has a day with that id.
    @discardableResult
    public func restoreDay(_ day: PlanDayRecord, toPlan planID: UUID, now: Date = Date()) throws(StoreError) -> PlanRecord {
        try editPlan(planID) { plan in
            guard !plan.days.contains(where: { $0.id == day.id }) else { return }
            var days = plan.orderedDays
            if days.contains(where: { $0.sortOrder == day.sortOrder }) {
                let index = days.firstIndex { $0.sortOrder >= day.sortOrder } ?? days.endIndex
                days.insert(day, at: index)
                Self.renumber(&plan, days: days, now: now)
            } else {
                plan.days.append(day)
            }
            plan.updatedAt = now
        }
    }

    // MARK: Items (the exercises of a day)

    /// Adds an exercise to the end of a workout day.
    /// - Parameters:
    ///   - dayID: The day.
    ///   - exerciseID: The library exercise.
    ///   - plannedSets: The number of working sets, at least 1; `nil` for
    ///     ``WorkoutBuilder/defaultPlannedSets``.
    ///   - now: The time of the change.
    ///   - id: The UUID of the new item; random by default.
    /// - Returns: The new item. It has no overrides: it uses the exercise's own rep range, rest
    ///   time and weight step.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the day or the exercise does not exist.
    @discardableResult
    public func addItem(
        toDay dayID: UUID,
        exerciseID: UUID,
        plannedSets: Int? = nil,
        now: Date = Date(),
        id: UUID = UUID()
    ) throws(StoreError) -> PlanItemRecord {
        try core.run {
            _ = try core.exercise(exerciseID)
            var plan = try requirePlan(containingDay: dayID)
            guard let index = plan.days.firstIndex(where: { $0.id == dayID }) else {
                throw StoreError.notFound(.planDay, dayID)
            }
            let item = PlanItemRecord(
                id: id,
                exerciseID: exerciseID,
                order: (plan.days[index].items.map(\.order).max() ?? -1) + 1,
                plannedSets: max(1, plannedSets ?? WorkoutBuilder.defaultPlannedSets),
                updatedAt: now
            )
            plan.days[index].items.append(item)
            plan.days[index].updatedAt = now
            return try storedItem(id, in: try write(plan))
        }
    }

    /// Sets the number of planned working sets of an item (at least 1).
    @discardableResult
    public func setPlannedSets(_ plannedSets: Int, ofItem itemID: UUID, now: Date = Date()) throws(StoreError) -> PlanItemRecord {
        try updateItem(itemID, now: now) { $0.plannedSets = plannedSets }
    }

    /// Sets the overrides of an item: its own rep range, rest time and weight step for this
    /// workout day. `nil` means "use the exercise's own value".
    @discardableResult
    public func setOverrides(
        ofItem itemID: UUID,
        repMin: Int?,
        repMax: Int?,
        restSeconds: Int?,
        stepKg: Double?,
        now: Date = Date()
    ) throws(StoreError) -> PlanItemRecord {
        try updateItem(itemID, now: now) { item in
            item.repMinOverride = repMin
            item.repMaxOverride = repMax
            item.restSecondsOverride = restSeconds
            item.stepKgOverride = stepKg
        }
    }

    /// Sets the superset group of an item: items of a day with the same number are done in turns.
    /// `nil` takes the item out of its superset.
    @discardableResult
    public func setSupersetGroup(_ group: Int?, ofItem itemID: UUID, now: Date = Date()) throws(StoreError) -> PlanItemRecord {
        try updateItem(itemID, now: now) { $0.supersetGroup = group }
    }

    /// Replaces the exercise of an item, keeping its place, planned sets and superset group. The
    /// overrides are cleared: they were chosen for the other exercise.
    /// - Throws: ``StoreError/notFound(_:_:)`` when the item or the exercise does not exist.
    @discardableResult
    public func replaceExercise(ofItem itemID: UUID, with exerciseID: UUID, now: Date = Date()) throws(StoreError) -> PlanItemRecord {
        try core.run {
            _ = try core.exercise(exerciseID)
            return try updateItem(itemID, now: now) { item in
                guard item.exerciseID != exerciseID else { return }
                item.exerciseID = exerciseID
                item.repMinOverride = nil
                item.repMaxOverride = nil
                item.restSecondsOverride = nil
                item.stepKgOverride = nil
            }
        }
    }

    /// Changes fields of an item in one write: planned sets, overrides, superset group, exercise.
    /// Changes to `id`, `order` and `updatedAt` are discarded. Planned sets below 1 are stored as
    /// 1; an override that is not a positive number is stored as `nil` (rest time: 0 is allowed).
    /// - Parameters:
    ///   - itemID: The item.
    ///   - now: The time of the change.
    ///   - change: Edits a copy of the item.
    @discardableResult
    public func updateItem(
        _ itemID: UUID,
        now: Date = Date(),
        _ change: (inout PlanItemRecord) -> Void
    ) throws(StoreError) -> PlanItemRecord {
        try core.run {
            let located = try locateItem(itemID)
            var plan = located.plan
            let dayIndex = located.dayIndex
            let itemIndex = located.itemIndex
            let old = plan.days[dayIndex].items[itemIndex]
            var new = old
            change(&new)
            new.id = old.id
            new.order = old.order
            new.updatedAt = old.updatedAt
            new.plannedSets = max(1, new.plannedSets)
            new.repMinOverride = new.repMinOverride.flatMap { $0 > 0 ? $0 : nil }
            new.repMaxOverride = new.repMaxOverride.flatMap { $0 > 0 ? $0 : nil }
            new.restSecondsOverride = new.restSecondsOverride.flatMap { $0 >= 0 ? $0 : nil }
            new.stepKgOverride = new.stepKgOverride.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
            guard new != old else { return old }
            new.updatedAt = now
            plan.days[dayIndex].items[itemIndex] = new
            return try storedItem(itemID, in: try write(plan))
        }
    }

    /// Moves the items of a workout day the way a list's drag-and-drop reports it (`onMove`).
    /// - Parameters:
    ///   - dayID: The day.
    ///   - offsets: Positions in plan order.
    ///   - destination: The position to insert before.
    ///   - now: The time of the change.
    @discardableResult
    public func moveItems(
        inDay dayID: UUID,
        fromOffsets offsets: IndexSet,
        toOffset destination: Int,
        now: Date = Date()
    ) throws(StoreError) -> PlanDayRecord {
        try editDay(dayID) { day in
            Self.renumber(&day, items: day.orderedItems.moving(fromOffsets: offsets, toOffset: destination), now: now)
        }
    }

    /// Puts the items of a workout day into the given order. Items the list does not name keep
    /// their relative order and follow the named ones.
    @discardableResult
    public func reorderItems(inDay dayID: UUID, order ids: [UUID], now: Date = Date()) throws(StoreError) -> PlanDayRecord {
        try editDay(dayID) { day in
            Self.renumber(&day, items: Self.arranged(day.orderedItems, by: ids), now: now)
        }
    }

    /// Removes an exercise from a workout day. Workouts already logged are not changed.
    /// - Parameters:
    ///   - itemID: The item.
    ///   - now: The time of the change.
    ///   - undo: The service that offers the undo; `nil` for none.
    /// - Returns: The day without the item.
    @discardableResult
    public func deleteItem(_ itemID: UUID, now: Date = Date(), undo: UndoService? = nil) throws(StoreError) -> PlanDayRecord {
        try core.run {
            let located = try locateItem(itemID)
            var plan = located.plan
            let dayIndex = located.dayIndex
            let itemIndex = located.itemIndex
            let old = plan.days[dayIndex].items[itemIndex]
            let dayID = plan.days[dayIndex].id
            plan.days[dayIndex].items.remove(at: itemIndex)
            plan.days[dayIndex].updatedAt = now
            let stored = try storedDay(dayID, in: try write(plan))
            undo?.register(kind: .planItem, snapshots: [.planItem(old, planDayID: dayID)], now: now) { undoTime in
                _ = try restoreItem(old, toDay: dayID, now: undoTime)
            }
            return stored
        }
    }

    /// Puts a removed item back with its UUID, its values and its place (undo). When another item
    /// has taken its ``PlanItemRecord/order`` since, it goes before that item and the items are
    /// numbered again.
    /// - Parameters:
    ///   - item: The record as it was before the removal.
    ///   - dayID: The day it belonged to.
    ///   - now: The time of the change (the day is stamped with it).
    /// - Returns: The day with the item; the day as it is when it already has an item with that id.
    @discardableResult
    public func restoreItem(_ item: PlanItemRecord, toDay dayID: UUID, now: Date = Date()) throws(StoreError) -> PlanDayRecord {
        try editDay(dayID) { day in
            guard !day.items.contains(where: { $0.id == item.id }) else { return }
            var items = day.orderedItems
            if items.contains(where: { $0.order == item.order }) {
                let index = items.firstIndex { $0.order >= item.order } ?? items.endIndex
                items.insert(item, at: index)
                Self.renumber(&day, items: items, now: now)
            } else {
                day.items.append(item)
            }
            day.updatedAt = now
        }
    }

    // MARK: Private

    /// Writes a plan, saves and accounts for the change.
    /// - Returns: The plan as it is stored.
    private func write(_ plan: PlanRecord) throws -> PlanRecord {
        let model = try core.records.upsert(plan, save: false)
        try core.save()
        core.changes.plansChanged()
        return model.record
    }

    private func requirePlan(_ planID: UUID) throws -> PlanRecord {
        guard let plan = try core.records.record(Plan.self, uuid: planID) else {
            throw StoreError.notFound(.plan, planID)
        }
        return plan
    }

    private func requirePlan(containingDay dayID: UUID) throws -> PlanRecord {
        guard let plan = try core.records.planRecords().first(where: { plan in
            plan.days.contains { $0.id == dayID }
        }) else {
            throw StoreError.notFound(.planDay, dayID)
        }
        return plan
    }

    private func locateItem(_ itemID: UUID) throws -> (plan: PlanRecord, dayIndex: Int, itemIndex: Int) {
        for plan in try core.records.planRecords() {
            for (dayIndex, day) in plan.days.enumerated() {
                if let itemIndex = day.items.firstIndex(where: { $0.id == itemID }) {
                    return (plan, dayIndex, itemIndex)
                }
            }
        }
        throw StoreError.notFound(.planItem, itemID)
    }

    private func storedDay(_ dayID: UUID, in plan: PlanRecord) throws -> PlanDayRecord {
        guard let day = plan.days.first(where: { $0.id == dayID }) else {
            throw StoreError.notFound(.planDay, dayID)
        }
        return day
    }

    private func storedItem(_ itemID: UUID, in plan: PlanRecord) throws -> PlanItemRecord {
        for day in plan.days {
            if let item = day.items.first(where: { $0.id == itemID }) {
                return item
            }
        }
        throw StoreError.notFound(.planItem, itemID)
    }

    /// Reads a plan, applies a change and writes the plan when it differs.
    private func editPlan(_ planID: UUID, _ change: (inout PlanRecord) throws -> Void) throws(StoreError) -> PlanRecord {
        try core.run {
            let old = try requirePlan(planID)
            var new = old
            try change(&new)
            guard new != old else { return old }
            return try write(new)
        }
    }

    /// Reads the plan of a day, applies a change to the day and writes the plan when it differs.
    private func editDay(_ dayID: UUID, _ change: (inout PlanDayRecord) throws -> Void) throws(StoreError) -> PlanDayRecord {
        try core.run {
            var plan = try requirePlan(containingDay: dayID)
            guard let index = plan.days.firstIndex(where: { $0.id == dayID }) else {
                throw StoreError.notFound(.planDay, dayID)
            }
            let old = plan.days[index]
            var new = old
            try change(&new)
            guard new != old else { return old }
            plan.days[index] = new
            return try storedDay(dayID, in: try write(plan))
        }
    }

    /// Makes the given plans inactive (those that are active), without saving.
    private func deactivate(_ plans: [PlanRecord], now: Date) throws {
        for plan in plans where plan.isActive {
            var inactive = plan
            inactive.isActive = false
            inactive.updatedAt = now
            try core.records.upsert(inactive, save: false)
        }
    }

    /// Gives `days` the sort orders 0, 1, 2 … in the given order. A day whose number changes is
    /// stamped, and so is the plan.
    private static func renumber(_ plan: inout PlanRecord, days: [PlanDayRecord], now: Date) {
        var changed = false
        var numbered = days
        for index in numbered.indices where numbered[index].sortOrder != index {
            numbered[index].sortOrder = index
            numbered[index].updatedAt = now
            changed = true
        }
        guard changed || numbered.map(\.id) != plan.days.map(\.id) else { return }
        plan.days = numbered
        if changed {
            plan.updatedAt = now
        }
    }

    /// Gives `items` the orders 0, 1, 2 … in the given order. An item whose number changes is
    /// stamped, and so is the day.
    private static func renumber(_ day: inout PlanDayRecord, items: [PlanItemRecord], now: Date) {
        var changed = false
        var numbered = items
        for index in numbered.indices where numbered[index].order != index {
            numbered[index].order = index
            numbered[index].updatedAt = now
            changed = true
        }
        guard changed || numbered.map(\.id) != day.items.map(\.id) else { return }
        day.items = numbered
        if changed {
            day.updatedAt = now
        }
    }

    /// `records` with those named in `ids` first, in that order, followed by the others in the
    /// order they have. Unknown and repeated ids are ignored.
    private static func arranged<Record: Identifiable>(_ records: [Record], by ids: [UUID]) -> [Record] where Record.ID == UUID {
        var byID: [UUID: Record] = [:]
        for record in records {
            byID[record.id] = record
        }
        var seen: Set<UUID> = []
        var result: [Record] = []
        for id in ids where seen.insert(id).inserted {
            if let record = byID[id] {
                result.append(record)
            }
        }
        result.append(contentsOf: records.filter { !seen.contains($0.id) })
        return result
    }

    private static func cleanName(_ name: String) throws -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw StoreError.invalidValue(field: "name")
        }
        return trimmed
    }

    private static func checkedWeekday(_ weekday: Int?) throws -> Int? {
        if let weekday, !(1...7).contains(weekday) {
            throw StoreError.invalidValue(field: "weekday")
        }
        return weekday
    }
}
