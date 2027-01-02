import Foundation
import Testing
@testable import LiftCore

private typealias ExampleChoice = SeedData.ExampleChoice

/// The five plans besides the original one, written out independently of the code under test.
private struct Plan: Sendable, CustomTestStringConvertible {
    struct Day: Sendable {
        let name: String
        let colorHex: String
        /// The weekday when the week starts on Sunday.
        let sunday: Int
        /// The app's estimate of the visit.
        let minutes: Int
        let items: [(name: String, sets: Int, repMin: Int, repMax: Int, rest: Int)]
    }

    let choice: ExampleChoice
    let number: Int
    let name: String
    let days: [Day]

    var testDescription: String { "\(choice.workoutsPerWeek.rawValue) days, \(choice.experience.rawValue)" }

    static let all: [Plan] = [
        Plan(choice: ExampleChoice(.two, .newToIt), number: 2, name: "Full Body", days: [
            Day(name: "Full Body A", colorHex: "#C8202F", sunday: 1, minutes: 35, items: [
                    ("Leg Press", 2, 12, 15, 180),
                    ("Chest Press Machine", 2, 10, 12, 150),
                    ("Wide Grip Lat Pulldown", 2, 10, 12, 150),
                    ("Leg Extension", 2, 12, 15, 90),
                    ("Shoulder Press Machine", 2, 10, 12, 120),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
            Day(name: "Full Body B", colorHex: "#1550C0", sunday: 4, minutes: 35, items: [
                    ("Leg Press", 2, 12, 15, 180),
                    ("Seated Cable Row", 2, 12, 15, 150),
                    ("Incline Chest Press Machine", 2, 12, 15, 150),
                    ("Seated Leg Curl", 2, 10, 12, 120),
                    ("Neutral Grip Lat Pulldown", 2, 12, 15, 150),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
        ]),
        Plan(choice: ExampleChoice(.two, .liftedBefore), number: 3, name: "Full Body", days: [
            Day(name: "Full Body A", colorHex: "#C8202F", sunday: 1, minutes: 60, items: [
                    ("45\u{00B0} Incline Leg Press", 3, 12, 15, 180),
                    ("Chest Press Machine", 3, 10, 12, 150),
                    ("Wide Grip Lat Pulldown", 3, 10, 12, 150),
                    ("Seated Leg Curl", 3, 10, 12, 120),
                    ("Seated DB Shoulder Press", 2, 10, 15, 120),
                    ("Standing Lateral Raises", 2, 15, 18, 90),
                    ("Triceps Pushdown (bar)", 2, 10, 15, 90),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
            Day(name: "Full Body B", colorHex: "#1550C0", sunday: 4, minutes: 60, items: [
                    ("Leg Press", 3, 12, 15, 180),
                    ("Incline Chest Press Machine", 3, 12, 15, 150),
                    ("Seated Cable Row", 3, 12, 15, 150),
                    ("Seated Leg Curl", 3, 10, 12, 120),
                    ("Neutral Grip Lat Pulldown", 2, 12, 15, 150),
                    ("Hammer Curl", 2, 10, 12, 90),
                    ("Standing Calf Raises", 2, 15, 18, 90),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
        ]),
        Plan(choice: ExampleChoice(.three, .newToIt), number: 4, name: "Full Body", days: [
            Day(name: "Full Body A", colorHex: "#C8202F", sunday: 1, minutes: 35, items: [
                    ("Leg Press", 2, 12, 15, 180),
                    ("Chest Press Machine", 2, 10, 12, 150),
                    ("Wide Grip Lat Pulldown", 2, 10, 12, 150),
                    ("Seated Leg Curl", 2, 10, 12, 120),
                    ("Shoulder Press Machine", 2, 10, 12, 120),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
            Day(name: "Full Body B", colorHex: "#1550C0", sunday: 3, minutes: 35, items: [
                    ("Goblet Squat", 2, 10, 15, 120),
                    ("Incline Chest Press Machine", 2, 12, 15, 150),
                    ("Seated Cable Row", 2, 12, 15, 150),
                    ("Seated Leg Curl", 2, 10, 12, 120),
                    ("Neutral Grip Lat Pulldown", 2, 12, 15, 150),
                    ("Standing Calf Raises", 2, 15, 18, 90),
            ]),
            Day(name: "Full Body C", colorHex: "#F4B400", sunday: 5, minutes: 35, items: [
                    ("Leg Press", 2, 12, 15, 180),
                    ("Chest Press Machine", 2, 10, 12, 150),
                    ("Wide Grip Lat Pulldown", 2, 10, 12, 150),
                    ("Leg Extension", 2, 12, 15, 90),
                    ("Seated Cable Row", 2, 12, 15, 150),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
        ]),
        Plan(choice: ExampleChoice(.three, .liftedBefore), number: 5, name: "Upper/Lower/Full Body", days: [
            Day(name: "Upper", colorHex: "#C8202F", sunday: 1, minutes: 50, items: [
                    ("Chest Press Machine", 3, 10, 12, 150),
                    ("Wide Grip Lat Pulldown", 3, 10, 12, 150),
                    ("Seated DB Shoulder Press", 2, 10, 15, 120),
                    ("Seated Cable Row", 3, 12, 15, 150),
                    ("Standing Lateral Raises", 2, 15, 18, 90),
                    ("DB Biceps Curl", 2, 12, 15, 90),
                    ("Triceps Pushdown (bar)", 2, 10, 15, 90),
            ]),
            Day(name: "Lower", colorHex: "#1550C0", sunday: 3, minutes: 50, items: [
                    ("45\u{00B0} Incline Leg Press", 3, 12, 15, 180),
                    ("Seated Leg Curl", 3, 10, 12, 120),
                    ("Leg Extension", 3, 12, 15, 90),
                    ("Goblet Squat", 2, 10, 15, 120),
                    ("Standing Calf Raises", 3, 15, 18, 90),
                    ("Total Abdominal", 3, 10, 15, 90),
            ]),
            Day(name: "Full Body", colorHex: "#F4B400", sunday: 5, minutes: 55, items: [
                    ("Leg Press", 3, 12, 15, 180),
                    ("Incline Chest Press Machine", 3, 12, 15, 150),
                    ("Neutral Grip Lat Pulldown", 3, 12, 15, 150),
                    ("Seated Leg Curl", 3, 10, 12, 120),
                    ("One-Arm DB Row", 3, 10, 12, 120),
                    ("Standing Lateral Raises", 2, 15, 18, 90),
                    ("Hammer Curl", 2, 10, 12, 90),
            ]),
        ]),
        Plan(choice: ExampleChoice(.four, .newToIt), number: 6, name: "Upper/Lower", days: [
            Day(name: "Upper A", colorHex: "#C8202F", sunday: 1, minutes: 30, items: [
                    ("Chest Press Machine", 2, 10, 12, 150),
                    ("Wide Grip Lat Pulldown", 2, 10, 12, 150),
                    ("Shoulder Press Machine", 2, 10, 12, 120),
                    ("Seated Cable Row", 2, 12, 15, 150),
                    ("Standing Lateral Raises", 2, 15, 18, 90),
            ]),
            Day(name: "Lower A", colorHex: "#1550C0", sunday: 2, minutes: 30, items: [
                    ("Leg Press", 2, 12, 15, 180),
                    ("Seated Leg Curl", 2, 10, 12, 120),
                    ("Leg Extension", 2, 12, 15, 90),
                    ("Standing Calf Raises", 2, 15, 18, 90),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
            Day(name: "Upper B", colorHex: "#F4B400", sunday: 4, minutes: 30, items: [
                    ("Incline Chest Press Machine", 2, 12, 15, 150),
                    ("Neutral Grip Lat Pulldown", 2, 12, 15, 150),
                    ("Seated Cable Row", 2, 12, 15, 150),
                    ("DB Biceps Curl", 2, 12, 15, 90),
                    ("Triceps Pushdown (bar)", 2, 10, 15, 90),
            ]),
            Day(name: "Lower B", colorHex: "#0B7A3E", sunday: 5, minutes: 30, items: [
                    ("Goblet Squat", 2, 10, 15, 120),
                    ("Leg Press", 2, 12, 15, 180),
                    ("Seated Leg Curl", 2, 10, 12, 120),
                    ("Standing Calf Raises", 2, 15, 18, 90),
                    ("Total Abdominal", 2, 10, 15, 90),
            ]),
        ]),
    ]
}

@Suite("Seed: the six example plans")
struct SeedExampleChoicesTests {
    private let library = Dictionary(uniqueKeysWithValues: SeedData.exerciseLibrary().map { ($0.id, $0) })

    @Test("the plan has the planned days, colours and exercises, with the library's reps and rest", arguments: Plan.all)
    private func content(_ expected: Plan) throws {
        let plan = SeedData.examplePlan(for: expected.choice, firstWeekday: 1)
        #expect(plan.name == expected.name)
        #expect(plan.days.map(\.name) == expected.days.map(\.name))
        #expect(plan.days.map(\.colorHex) == expected.days.map(\.colorHex))
        #expect(plan.days.map(\.weekday) == expected.days.map(\.sunday))
        #expect(plan.days.map(\.sortOrder) == Array(0..<expected.days.count))
        for (day, wanted) in zip(plan.days, expected.days) {
            let exercises = try day.items.map { try #require(library[$0.exerciseID]) }
            #expect(exercises.map(\.name) == wanted.items.map(\.name))
            #expect(day.items.map(\.plannedSets) == wanted.items.map(\.sets))
            #expect(exercises.map(\.repMin) == wanted.items.map(\.repMin))
            #expect(exercises.map(\.repMax) == wanted.items.map(\.repMax))
            #expect(exercises.map(\.restSeconds) == wanted.items.map(\.rest))
            #expect(day.items.map(\.order) == Array(0..<wanted.items.count))
        }
    }

    @Test("the identifiers are the fixed ones", arguments: Plan.all)
    private func identifiers(_ expected: Plan) {
        let plan = SeedData.examplePlan(for: expected.choice, firstWeekday: 1)
        #expect(plan.id.uuidString == "4E585453-4554-4002-8000-00000000000\(expected.number)")
        #expect(SeedData.examplePlanID(for: expected.choice) == plan.id)
        for (dayIndex, day) in plan.days.enumerated() {
            #expect(day.id.uuidString == "4E585453-4554-4003-8000-000000000\(expected.number)0\(dayIndex + 1)")
            for (itemIndex, item) in day.items.enumerated() {
                let tail = "0\(expected.number)0\(dayIndex + 1)0\(itemIndex + 1)"
                #expect(item.id.uuidString == "4E585453-4554-4004-8000-000000\(tail)")
            }
        }
    }

    @Test("no identifier is used twice across the six plans, and asking again gives the same ones")
    func identifiersAreUnique() {
        let plans = ExampleChoice.allCases.map { SeedData.examplePlan(for: $0, firstWeekday: 1) }
        let ids = plans.map(\.id) + plans.flatMap(\.days).map(\.id) + plans.flatMap(\.days).flatMap(\.items).map(\.id)
        #expect(plans.count == 6)
        #expect(Set(ids).count == ids.count)
        #expect(Set(ids).isDisjoint(with: SeedData.exerciseIDs))
        #expect(plans == ExampleChoice.allCases.map { SeedData.examplePlan(for: $0, firstWeekday: 1) })
        #expect(plans.allSatisfy { SeedData.isExamplePlan(id: $0.id) })
    }

    @Test("nothing is invented or overridden, and no exercise is one the app never suggests", arguments: ExampleChoice.allCases)
    func plain(_ choice: SeedData.ExampleChoice) throws {
        let plan = SeedData.examplePlan(for: choice, firstWeekday: 2)
        #expect(plan.isActive)
        #expect(plan.blockStartDate == nil && plan.blockLengthWeeks == nil && plan.deloadEveryWeeks == nil)
        #expect(plan.updatedAt == SeedData.seedUpdatedAt)
        #expect(plan.days.allSatisfy { $0.updatedAt == SeedData.seedUpdatedAt })
        #expect(plan.days.count == choice.workoutsPerWeek.rawValue)
        for item in plan.days.flatMap(\.items) {
            #expect(item.updatedAt == SeedData.seedUpdatedAt)
            #expect(item.repMinOverride == nil && item.repMaxOverride == nil && item.restSecondsOverride == nil)
            #expect(item.stepKgOverride == nil && item.supersetGroup == nil)
            let exercise = try #require(library[item.exerciseID])
            #expect(!SeedData.isNeverSuggested(name: exercise.name))
            // The limits of the app's plan editor (`PlanEditing`).
            #expect((1...20).contains(item.plannedSets))
            #expect((1...100).contains(exercise.repMin) && (exercise.repMin...100).contains(exercise.repMax))
            #expect((0...900).contains(exercise.restSeconds))
        }
    }

    @Test("every workout is at most 60 minutes by the app's estimate", arguments: ExampleChoice.allCases)
    func minutes(_ choice: SeedData.ExampleChoice) throws {
        let plan = SeedData.examplePlan(for: choice, firstWeekday: 1)
        let estimates = try plan.days.map { day in
            try #require(UsualDuration.of(planDay: day, history: [], now: Fixed.now)).minutes
        }
        #expect(estimates.allSatisfy { $0 <= 60 })
        if let expected = Plan.all.first(where: { $0.choice == choice }) {
            #expect(estimates == expected.days.map(\.minutes))
        }
    }

    // MARK: Weekdays

    @Test("a Sunday week and a Monday week have the planned weekdays")
    func weekdays() {
        func days(_ count: SeedData.WorkoutsPerWeek, _ first: Int) -> [Int] {
            SeedData.exampleWeekdays(count, firstWeekday: first)
        }
        #expect(days(.two, 1) == [1, 4])
        #expect(days(.three, 1) == [1, 3, 5])
        #expect(days(.four, 1) == [1, 2, 4, 5])
        #expect(days(.two, 2) == [2, 5])
        #expect(days(.three, 2) == [2, 4, 6])
        #expect(days(.four, 2) == [2, 3, 5, 6])
        #expect(days(.four, 7) == [7, 1, 3, 4])
    }

    @Test("whatever day the week starts on, the rest days between are the same", arguments: 1...7)
    func rest(_ first: Int) {
        let gaps: [SeedData.WorkoutsPerWeek: [Int]] = [.two: [3, 4], .three: [2, 2, 3], .four: [1, 2, 1, 3]]
        for choice in ExampleChoice.allCases {
            let days = SeedData.examplePlan(for: choice, firstWeekday: first).days.compactMap(\.weekday)
            #expect(days.first == first)
            #expect(days.allSatisfy { (1...7).contains($0) })
            let between = days.indices.map { (days[($0 + 1) % days.count] - days[$0] + 7) % 7 }
            #expect(between == gaps[choice.workoutsPerWeek])
        }
    }

    // MARK: The original plan

    @Test("skipping means 3 days, new to it")
    func named() {
        #expect(ExampleChoice.whenSkipped == ExampleChoice(.three, .newToIt))
        #expect(ExampleChoice.original == ExampleChoice(.four, .liftedBefore))
    }

    @Test("the 4-day example is unchanged byte for byte")
    func originalUnchanged() throws {
        #expect(SeedData.examplePlan(for: .original, firstWeekday: 1) == SeedData.examplePlan())
        for plan in [SeedData.examplePlan(), SeedData.examplePlan(for: .original, firstWeekday: 1)] {
            let text = try BackupCoder.encodeToString(BackupDocument(
                exportedAt: Date(timeIntervalSince1970: 0), appVersion: "", contents: BackupContents(plans: [plan])
            ))
            // Length and FNV-1a of the backup text, taken before there were other plans.
            var hash: UInt64 = 0xcbf2_9ce4_8422_2325
            for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
            #expect(text.utf8.count == 8554)
            #expect(hash == 423_354_840_202_128_136)
        }
    }
}
