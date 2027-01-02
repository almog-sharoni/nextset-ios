import Foundation

// What setting up a plan changes in a store that may already hold something. Pure: `SeedStore`
// applies the result.

extension SeedData {
    /// The changes of one plan set-up, see ``exampleSetup(choosing:firstWeekday:plans:hasWorkouts:ownPlanName:ownPlanID:now:)``.
    public struct ExampleSetupChange: Hashable, Sendable {
        /// Untouched example plans to delete.
        public var removedPlanIDs: [UUID]
        /// Plans to insert or update, whole.
        public var upserts: [PlanRecord]

        public init(removedPlanIDs: [UUID] = [], upserts: [PlanRecord] = []) {
            self.removedPlanIDs = removedPlanIDs
            self.upserts = upserts
        }

        public var isEmpty: Bool { removedPlanIDs.isEmpty && upserts.isEmpty }
    }

    /// Whether `plan` is an example plan exactly as it was seeded, on the weekdays of any week
    /// start: nothing in it is the user's own. Whether it is active and where it stands in the list
    /// do not count.
    public static func isUntouchedExample(_ plan: PlanRecord) -> Bool {
        guard plan.blockStartDate == nil, plan.blockLengthWeeks == nil, plan.deloadEveryWeeks == nil,
              let choice = ExampleChoice.allCases.first(where: { examplePlanID(for: $0) == plan.id }),
              plan.name == examplePlanName(for: choice)
        else { return false }
        let days = normalizedDays(plan)
        return (1...7).contains { firstWeekday in
            normalizedDays(examplePlan(for: choice, firstWeekday: firstWeekday)) == days
        }
    }

    /// What choosing a plan changes, for the first choice and for a changed mind.
    ///
    /// - Nothing of the user's own is ever removed. Only an untouched example plan
    ///   (``isUntouchedExample(_:)``) can be, and only while there is no workout at all.
    /// - When the active plan has workout days and is the user's own, or is any plan once something
    ///   was logged, nothing changes: this covers a restored backup.
    /// - Otherwise the chosen plan becomes the active one. A plan that is already there under its
    ///   identifier is not added again, and keeps whatever the user changed in it.
    ///
    /// Applying the result and asking again with the same answers changes nothing.
    ///
    /// - Parameters:
    ///   - choice: The example plan wanted; `nil` for "build my own".
    ///   - firstWeekday: The first day of the user's week, 1 = Sunday … 7 = Saturday.
    ///   - plans: Every plan in the store.
    ///   - hasWorkouts: Whether the store holds any workout.
    ///   - ownPlanName: The name of the empty plan for "build my own".
    ///   - ownPlanID: Its identifier.
    ///   - now: The `updatedAt` of what counts as an edit: a new empty plan, a plan switched off.
    public static func exampleSetup(
        choosing choice: ExampleChoice?,
        firstWeekday: Int,
        plans: [PlanRecord],
        hasWorkouts: Bool,
        ownPlanName: String,
        ownPlanID: UUID = UUID(),
        now: Date
    ) -> ExampleSetupChange {
        let keepsTheActivePlan = plans.contains { plan in
            plan.isActive && !plan.days.isEmpty && (hasWorkouts || !isUntouchedExample(plan))
        }
        if keepsTheActivePlan { return ExampleSetupChange() }

        let chosenID = choice.map { examplePlanID(for: $0) }
        let removed = hasWorkouts ? [] : plans.filter { $0.id != chosenID && isUntouchedExample($0) }.map(\.id)
        let remaining = plans.filter { !removed.contains($0.id) }
        var change = ExampleSetupChange(removedPlanIDs: removed)
        let nextSortOrder = (remaining.map(\.sortOrder).max() ?? -1) + 1

        guard let choice, let chosenID else {
            if remaining.isEmpty {
                change.upserts = [emptyPlan(id: ownPlanID, name: ownPlanName, updatedAt: now)]
            } else if !remaining.contains(where: \.isActive), var empty = remaining.first(where: { $0.days.isEmpty }) {
                empty.isActive = true
                empty.updatedAt = now
                change.upserts = [empty]
            }
            return change
        }

        if let existing = remaining.first(where: { $0.id == chosenID }) {
            var chosen = existing
            if !hasWorkouts && isUntouchedExample(existing) {
                // Still the example: put it in use, on the weekdays asked for now. Not an edit, so
                // no new time stamp.
                chosen.isActive = true
                chosen.days = examplePlan(for: choice, firstWeekday: firstWeekday).days
            } else if !existing.isActive {
                chosen.isActive = true
                chosen.updatedAt = now
            }
            if chosen.isActive != existing.isActive || normalizedDays(chosen) != normalizedDays(existing) {
                change.upserts.append(chosen)
            }
        } else {
            change.upserts.append(examplePlan(for: choice, firstWeekday: firstWeekday, sortOrder: nextSortOrder))
        }

        for plan in remaining where plan.isActive && plan.id != chosenID {
            var inactive = plan
            inactive.isActive = false
            inactive.updatedAt = now
            change.upserts.append(inactive)
        }
        return change
    }

    /// The days of a plan in one order, so that two plans can be compared.
    private static func normalizedDays(_ plan: PlanRecord) -> [PlanDayRecord] {
        BackupContents(plans: [plan]).canonicalized().plans.first?.days ?? []
    }
}
