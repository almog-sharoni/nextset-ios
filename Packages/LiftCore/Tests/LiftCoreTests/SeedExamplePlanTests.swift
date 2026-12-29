import Foundation
import Testing
@testable import LiftCore

extension SeedSpec {
    /// One day of the example plan as the tests expect it.
    struct Day: Sendable, CustomTestStringConvertible {
        let number: Int
        let name: String
        let weekday: Int
        let colorHex: String
        /// Exercise names (library names, not the plan table's short names) and planned sets.
        let items: [(name: String, sets: Int)]

        var testDescription: String { name }
        var uuidString: String { "4E585453-4554-4003-8000-00000000000\(number)" }

        func itemUUIDString(position: Int) -> String {
            "4E585453-4554-4004-8000-000000000\(number)0\(position)"
        }
    }

    /// SPEC, "Starting plan", first table, with "Chest Press" read as "Chest Press Machine" and
    /// "Incline Chest Press" as "Incline Chest Press Machine", and the colours of SPEC "Design".
    static let days: [Day] = [
        Day(number: 1, name: "Upper A", weekday: 1, colorHex: "#C8202F", items: [
            ("Chest Press Machine", 3), ("Wide Grip Lat Pulldown", 3), ("One-Arm DB Row", 3),
            ("Seated DB Shoulder Press", 2), ("Standing Lateral Raises", 2), ("DB Biceps Curl", 2),
            ("Triceps Pushdown (bar)", 2),
        ]),
        Day(number: 2, name: "Lower A", weekday: 2, colorHex: "#1550C0", items: [
            ("45\u{00B0} Incline Leg Press", 3), ("Seated Leg Curl", 3), ("Leg Extension", 2),
            ("Goblet Squat", 2), ("Standing Calf Raises", 3), ("Total Abdominal", 3),
        ]),
        Day(number: 3, name: "Upper B", weekday: 4, colorHex: "#F4B400", items: [
            ("Incline Chest Press Machine", 3), ("Neutral Grip Lat Pulldown", 2), ("Seated Cable Row", 3),
            ("Shoulder Press Machine", 2), ("Standing Lateral Raises", 2), ("Hammer Curl", 2),
            ("Triceps Rope Pushdown", 2),
        ]),
        Day(number: 4, name: "Lower B", weekday: 5, colorHex: "#0B7A3E", items: [
            ("Goblet Squat", 2), ("Leg Press", 3), ("Seated Leg Curl", 3), ("Leg Extension", 2),
            ("Standing Calf Raises", 3), ("Total Abdominal", 3),
        ]),
    ]
}

@Suite("Seed: example plan")
struct SeedExamplePlanTests {
    let plan = SeedData.examplePlan(updatedAt: Fixed.now)
    let namesByID = Dictionary(
        uniqueKeysWithValues: SeedData.exerciseLibrary(updatedAt: Fixed.now).map { ($0.id, $0.name) }
    )

    // MARK: Plan

    @Test("the plan is called Upper/Lower and has the stable plan identifier")
    func planIdentity() {
        #expect(plan.name == "Upper/Lower")
        #expect(SeedData.examplePlanName == "Upper/Lower")
        #expect(plan.id.uuidString == "4E585453-4554-4002-8000-000000000001")
        #expect(plan.id == SeedData.PlanID.examplePlan)
        #expect(SeedData.isExamplePlan(id: plan.id))
        #expect(!SeedData.isExamplePlan(id: Fixed.uuid(1)))
    }

    @Test("the plan is active and first by default, and both can be chosen")
    func planActiveAndOrder() {
        #expect(plan.isActive == true)
        #expect(plan.sortOrder == 0)
        let second = SeedData.examplePlan(isActive: false, sortOrder: 3, updatedAt: Fixed.now)
        #expect(second.isActive == false)
        #expect(second.sortOrder == 3)
        #expect(second.days == plan.days)
        #expect(second.id == plan.id)
    }

    @Test("the plan has no training block or deload schedule")
    func planHasNoBlock() {
        #expect(plan.blockStartDate == nil)
        #expect(plan.blockLengthWeeks == nil)
        #expect(plan.deloadEveryWeeks == nil)
    }

    // MARK: Days

    @Test("there are four days: Upper A, Lower A, Upper B, Lower B")
    func dayNames() {
        #expect(plan.days.count == 4)
        #expect(plan.days.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
    }

    @Test("weekdays are Sunday, Monday, Wednesday and Thursday")
    func weekdays() {
        #expect(plan.days.map(\.weekday) == [1, 2, 4, 5])
    }

    @Test("Tuesday, Friday and Saturday are rest days")
    func restDays() {
        let training = Set(plan.days.compactMap(\.weekday))
        #expect(Set(1...7).subtracting(training) == [3, 6, 7])
    }

    @Test("weekday numbers follow the Calendar convention")
    func weekdayConvention() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Jerusalem"))
        // 2026-05-31 is a Sunday.
        let sunday = try #require(calendar.date(from: DateComponents(year: 2026, month: 5, day: 31, hour: 12)))
        #expect(calendar.component(.weekday, from: sunday) == plan.days[0].weekday)
        let thursday = try #require(calendar.date(byAdding: .day, value: 4, to: sunday))
        #expect(calendar.component(.weekday, from: thursday) == plan.days[3].weekday)
    }

    @Test("colours are the spec's plate colours: red, blue, yellow, green")
    func colours() {
        #expect(plan.days.map(\.colorHex) == ["#C8202F", "#1550C0", "#F4B400", "#0B7A3E"])
        #expect(SeedData.examplePlanColors == ["#C8202F", "#1550C0", "#F4B400", "#0B7A3E"])
        #expect(SeedData.PlateColorHex.red == "#C8202F")
        #expect(SeedData.PlateColorHex.blue == "#1550C0")
        #expect(SeedData.PlateColorHex.yellow == "#F4B400")
        #expect(SeedData.PlateColorHex.green == "#0B7A3E")
    }

    @Test("days are sorted 0 to 3 and orderedDays keeps that order")
    func daySortOrder() {
        #expect(plan.days.map(\.sortOrder) == [0, 1, 2, 3])
        #expect(plan.orderedDays == plan.days)
    }

    @Test("day identifiers are the hard-coded ones")
    func dayIdentifiers() {
        #expect(plan.days.map(\.id.uuidString) == [
            "4E585453-4554-4003-8000-000000000001",
            "4E585453-4554-4003-8000-000000000002",
            "4E585453-4554-4003-8000-000000000003",
            "4E585453-4554-4003-8000-000000000004",
        ])
        #expect(plan.days.map(\.id) == SeedData.PlanID.days)
        #expect(SeedData.PlanID.days == [
            SeedData.PlanID.upperA, SeedData.PlanID.lowerA, SeedData.PlanID.upperB, SeedData.PlanID.lowerB,
        ])
    }

    // MARK: Items, day by day

    @Test("day matches the spec row: name, weekday, colour, exercises in order, planned sets", arguments: SeedSpec.days)
    func dayMatchesSpec(_ expected: SeedSpec.Day) throws {
        let day = try #require(plan.days.first { $0.name == expected.name })
        #expect(day.id == UUID(uuidString: expected.uuidString))
        #expect(day.weekday == expected.weekday)
        #expect(day.colorHex == expected.colorHex)
        #expect(day.sortOrder == expected.number - 1)
        #expect(day.items.map { namesByID[$0.exerciseID] } == expected.items.map(\.name))
        #expect(day.items.map(\.plannedSets) == expected.items.map(\.sets))
    }

    @Test("item identifiers are the hard-coded ones", arguments: SeedSpec.days)
    func itemIdentifiers(_ expected: SeedSpec.Day) throws {
        let day = try #require(plan.days.first { $0.name == expected.name })
        let golden = (1...expected.items.count).map { expected.itemUUIDString(position: $0) }
        #expect(day.items.map(\.id.uuidString) == golden)
        for position in 1...expected.items.count {
            #expect(SeedData.PlanID.itemID(day: expected.number, position: position) == day.items[position - 1].id)
        }
    }

    @Test("items are ordered from 0 without gaps and orderedItems keeps that order", arguments: SeedSpec.days)
    func itemOrder(_ expected: SeedSpec.Day) throws {
        let day = try #require(plan.days.first { $0.name == expected.name })
        #expect(day.items.map(\.order) == Array(0..<expected.items.count))
        #expect(day.orderedItems == day.items)
    }

    @Test("the days have 7, 6, 7 and 6 exercises and 17, 16, 16 and 16 planned sets")
    func itemAndSetCounts() {
        #expect(plan.days.map(\.items.count) == [7, 6, 7, 6])
        #expect(plan.days.map { $0.items.reduce(0) { $0 + $1.plannedSets } } == [17, 16, 16, 16])
    }

    @Test("Upper A spelled out in full")
    func upperASpelledOut() {
        let day = plan.days[0]
        typealias ID = SeedData.ExerciseID
        #expect(day.items.map(\.exerciseID) == [
            ID.chestPressMachine, ID.wideGripLatPulldown, ID.oneArmDBRow, ID.seatedDBShoulderPress,
            ID.standingLateralRaises, ID.dbBicepsCurl, ID.tricepsPushdownBar,
        ])
        #expect(day.items.map(\.plannedSets) == [3, 3, 3, 2, 2, 2, 2])
    }

    @Test("Lower B starts with Goblet Squat and uses the regular leg press, Lower A the 45\u{00B0} one")
    func lowerDaysDiffer() {
        typealias ID = SeedData.ExerciseID
        let lowerA = plan.days[1].items.map(\.exerciseID)
        let lowerB = plan.days[3].items.map(\.exerciseID)
        #expect(lowerB.first == ID.gobletSquat)
        #expect(lowerA.first == ID.inclineLegPress45)
        #expect(lowerB.contains(ID.legPress))
        #expect(!lowerB.contains(ID.inclineLegPress45))
        #expect(!lowerA.contains(ID.legPress))
    }

    @Test("\"Chest Press\" is the Chest Press Machine and \"Incline Chest Press\" the incline machine")
    func chestPressAliases() {
        #expect(plan.days[0].items[0].exerciseID == SeedData.ExerciseID.chestPressMachine)
        #expect(plan.days[2].items[0].exerciseID == SeedData.ExerciseID.inclineChestPressMachine)
    }

    @Test("items have no overrides and no superset group")
    func noOverrides() {
        for item in plan.days.flatMap(\.items) {
            #expect(item.repMinOverride == nil)
            #expect(item.repMaxOverride == nil)
            #expect(item.restSecondsOverride == nil)
            #expect(item.stepKgOverride == nil)
            #expect(item.supersetGroup == nil)
        }
    }

    @Test("every planned set count is 2 or 3")
    func plannedSetsRange() {
        for item in plan.days.flatMap(\.items) {
            #expect([2, 3].contains(item.plannedSets))
        }
    }

    @Test("each item takes rep range, rest and step from its exercise")
    func effectiveValuesComeFromTheExercise() throws {
        let library = Dictionary(
            uniqueKeysWithValues: SeedData.exerciseLibrary(updatedAt: Fixed.now).map { ($0.id, $0) }
        )
        let first = plan.days[0].items[0]
        let chestPress = try #require(library[first.exerciseID])
        #expect(first.repMin(for: chestPress) == 10)
        #expect(first.repMax(for: chestPress) == 12)
        #expect(first.restSeconds(for: chestPress) == 150)
        #expect(first.stepKg(for: chestPress) == 2.5)
        for item in plan.days.flatMap(\.items) {
            let exercise = try #require(library[item.exerciseID])
            #expect(item.repMin(for: exercise) == exercise.repMin)
            #expect(item.repMax(for: exercise) == exercise.repMax)
            #expect(item.restSeconds(for: exercise) == exercise.restSeconds)
            #expect(item.stepKg(for: exercise) == exercise.stepKg)
        }
    }

    // MARK: References and identifiers

    @Test("every item refers to an exercise of the seeded library")
    func itemsReferToTheLibrary() {
        for item in plan.days.flatMap(\.items) {
            #expect(SeedData.isSeededExercise(id: item.exerciseID))
        }
    }

    @Test("the plan uses all 20 table exercises and none of the alternatives")
    func planUsesExactlyTheTableExercises() {
        let used = Set(plan.days.flatMap(\.items).map(\.exerciseID))
        #expect(used == Set(SeedData.planTableExerciseIDs))
        #expect(used.isDisjoint(with: SeedData.alternativeExerciseIDs))
    }

    @Test("no day lists an exercise twice")
    func noDuplicateExerciseInADay() {
        for day in plan.days {
            #expect(Set(day.items.map(\.exerciseID)).count == day.items.count, "\(day.name)")
        }
    }

    @Test("the example plan has no floor exercise")
    func planAvoidsFloorExercises() {
        #expect(!plan.days.flatMap(\.items).map(\.exerciseID).contains(SeedData.ExerciseID.reverseCrunch))
    }

    @Test("all 26 item identifiers are unique")
    func itemIdentifiersUnique() {
        let ids = plan.days.flatMap(\.items).map(\.id)
        #expect(ids.count == 26)
        #expect(Set(ids).count == 26)
    }

    @Test("no identifier is shared between exercises, the plan, days and items")
    func allSeedIdentifiersUnique() {
        let all = SeedData.exerciseIDs + [plan.id] + plan.days.map(\.id) + plan.days.flatMap(\.items).map(\.id)
        #expect(all.count == 36 + 1 + 4 + 26)
        #expect(Set(all).count == all.count)
    }

    @Test("plan, day and item identifiers are well-formed version 4 UUIDs")
    func identifiersWellFormed() {
        for id in [plan.id] + plan.days.map(\.id) + plan.days.flatMap(\.items).map(\.id) {
            let bytes = id.uuid
            #expect(bytes.6 >> 4 == 4, "version nibble of \(id)")
            #expect(bytes.8 >> 6 == 0b10, "variant bits of \(id)")
        }
    }

    @Test("itemID(day:position:) is nil outside the plan")
    func itemIDOutOfRange() {
        #expect(SeedData.PlanID.itemID(day: 1, position: 1)?.uuidString == "4E585453-4554-4004-8000-000000000101")
        #expect(SeedData.PlanID.itemID(day: 4, position: 6)?.uuidString == "4E585453-4554-4004-8000-000000000406")
        #expect(SeedData.PlanID.itemID(day: 0, position: 1) == nil)
        #expect(SeedData.PlanID.itemID(day: 5, position: 1) == nil)
        #expect(SeedData.PlanID.itemID(day: 1, position: 0) == nil)
        #expect(SeedData.PlanID.itemID(day: 1, position: 8) == nil)
        #expect(SeedData.PlanID.itemID(day: 2, position: 7) == nil)
        #expect(SeedData.PlanID.itemID(day: -1, position: -1) == nil)
    }

    // MARK: updatedAt and re-seeding

    @Test("the plan, every day and every item carry the given updatedAt")
    func updatedAtIsTheParameter() {
        let date = Fixed.time(-777)
        let dated = SeedData.examplePlan(updatedAt: date)
        #expect(dated.updatedAt == date)
        for day in dated.days {
            #expect(day.updatedAt == date)
            for item in day.items {
                #expect(item.updatedAt == date)
            }
        }
    }

    @Test("seeding twice gives equal plans; a different date changes only updatedAt")
    func seedingTwiceIsIdempotent() {
        #expect(SeedData.examplePlan(updatedAt: Fixed.now) == plan)

        let later = SeedData.examplePlan(updatedAt: Fixed.time(3_600))
        #expect(later != plan)
        #expect(later.id == plan.id)
        #expect(later.days.map(\.id) == plan.days.map(\.id))
        #expect(later.days.flatMap(\.items).map(\.id) == plan.days.flatMap(\.items).map(\.id))
        #expect(later.days.flatMap(\.items).map(\.exerciseID) == plan.days.flatMap(\.items).map(\.exerciseID))
    }

    @Test("the plan survives a JSON round trip unchanged")
    func jsonRoundTrip() throws {
        #expect(try TestJSON.roundTrip(plan) == plan)
    }
}
