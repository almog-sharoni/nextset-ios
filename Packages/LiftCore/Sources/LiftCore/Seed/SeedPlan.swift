import Foundation

extension SeedData {
    /// The stable identifiers of the example plan and its four days.
    ///
    /// These values are part of the data format: they are stored on devices and in backups. **Never
    /// change or reuse one.**
    ///
    /// Scheme (see ``SeedData/ExerciseID``): `…-4002-…` marks the plan, `…-4003-…` a day (01–04)
    /// and `…-4004-…` a plan item, whose number is `ddpp`: day `dd` and position `pp`, both counted
    /// from 1 (see ``itemID(day:position:)``).
    public enum PlanID {
        /// The example plan "Upper/Lower".
        public static let examplePlan = SeedData.uuid("4E585453-4554-4002-8000-000000000001")
        /// "Upper A" (Sunday).
        public static let upperA = SeedData.uuid("4E585453-4554-4003-8000-000000000001")
        /// "Lower A" (Monday).
        public static let lowerA = SeedData.uuid("4E585453-4554-4003-8000-000000000002")
        /// "Upper B" (Wednesday).
        public static let upperB = SeedData.uuid("4E585453-4554-4003-8000-000000000003")
        /// "Lower B" (Thursday).
        public static let lowerB = SeedData.uuid("4E585453-4554-4003-8000-000000000004")

        /// The four day identifiers in plan order: Upper A, Lower A, Upper B, Lower B.
        public static let days: [UUID] = [upperA, lowerA, upperB, lowerB]

        /// The identifier of a seeded plan item.
        ///
        /// - Parameters:
        ///   - day: The day's number in the example plan, 1 (Upper A) to 4 (Lower B).
        ///   - position: The item's position within that day as seeded, counted from 1.
        /// - Returns: The identifier, or `nil` when the example plan has no such item.
        public static func itemID(day: Int, position: Int) -> UUID? {
            guard SeedPlanDayDefinition.all.indices.contains(day - 1) else { return nil }
            let items = SeedPlanDayDefinition.all[day - 1].items
            guard items.indices.contains(position - 1) else { return nil }
            return items[position - 1].id
        }
    }
}

/// One exercise of a seeded plan day.
struct SeedPlanItemDefinition: Sendable {
    let id: UUID
    let exerciseID: UUID
    let plannedSets: Int
}

/// One day of the example plan.
struct SeedPlanDayDefinition: Sendable {
    let id: UUID
    let name: String
    /// 1 = Sunday … 7 = Saturday (`Calendar` convention).
    let weekday: Int
    let colorHex: String
    let items: [SeedPlanItemDefinition]

    /// The canonical record of this day, with items ordered from 0.
    func record(sortOrder: Int, updatedAt: Date) -> PlanDayRecord {
        PlanDayRecord(
            id: id,
            name: name,
            weekday: weekday,
            colorHex: colorHex,
            sortOrder: sortOrder,
            items: items.enumerated().map { index, item in
                PlanItemRecord(
                    id: item.id,
                    exerciseID: item.exerciseID,
                    order: index,
                    plannedSets: item.plannedSets,
                    updatedAt: updatedAt
                )
            },
            updatedAt: updatedAt
        )
    }

    /// An item row. `number` is the item's hard-coded identifier number `ddpp` (day, position);
    /// it stays with the row even if rows are ever reordered.
    private static func item(_ number: String, _ exerciseID: UUID, sets: Int) -> SeedPlanItemDefinition {
        SeedPlanItemDefinition(
            id: SeedData.uuid("4E585453-4554-4004-8000-00000000\(number)"),
            exerciseID: exerciseID,
            plannedSets: sets
        )
    }

    private typealias ID = SeedData.ExerciseID

    /// The four days of the spec's "Starting plan" table, in table order. "Chest Press" there is
    /// "Chest Press Machine" and "Incline Chest Press" is "Incline Chest Press Machine".
    static let all: [SeedPlanDayDefinition] = [
        SeedPlanDayDefinition(
            id: SeedData.PlanID.upperA, name: "Upper A", weekday: 1, colorHex: SeedData.PlateColorHex.red,
            items: [
                item("0101", ID.chestPressMachine, sets: 3),
                item("0102", ID.wideGripLatPulldown, sets: 3),
                item("0103", ID.oneArmDBRow, sets: 3),
                item("0104", ID.seatedDBShoulderPress, sets: 2),
                item("0105", ID.standingLateralRaises, sets: 2),
                item("0106", ID.dbBicepsCurl, sets: 2),
                item("0107", ID.tricepsPushdownBar, sets: 2),
            ]
        ),
        SeedPlanDayDefinition(
            id: SeedData.PlanID.lowerA, name: "Lower A", weekday: 2, colorHex: SeedData.PlateColorHex.blue,
            items: [
                item("0201", ID.inclineLegPress45, sets: 3),
                item("0202", ID.seatedLegCurl, sets: 3),
                item("0203", ID.legExtension, sets: 2),
                item("0204", ID.gobletSquat, sets: 2),
                item("0205", ID.standingCalfRaises, sets: 3),
                item("0206", ID.totalAbdominal, sets: 3),
            ]
        ),
        SeedPlanDayDefinition(
            id: SeedData.PlanID.upperB, name: "Upper B", weekday: 4, colorHex: SeedData.PlateColorHex.yellow,
            items: [
                item("0301", ID.inclineChestPressMachine, sets: 3),
                item("0302", ID.neutralGripLatPulldown, sets: 2),
                item("0303", ID.seatedCableRow, sets: 3),
                item("0304", ID.shoulderPressMachine, sets: 2),
                item("0305", ID.standingLateralRaises, sets: 2),
                item("0306", ID.hammerCurl, sets: 2),
                item("0307", ID.tricepsRopePushdown, sets: 2),
            ]
        ),
        SeedPlanDayDefinition(
            id: SeedData.PlanID.lowerB, name: "Lower B", weekday: 5, colorHex: SeedData.PlateColorHex.green,
            items: [
                item("0401", ID.gobletSquat, sets: 2),
                item("0402", ID.legPress, sets: 3),
                item("0403", ID.seatedLegCurl, sets: 3),
                item("0404", ID.legExtension, sets: 2),
                item("0405", ID.standingCalfRaises, sets: 3),
                item("0406", ID.totalAbdominal, sets: 3),
            ]
        ),
    ]
}
