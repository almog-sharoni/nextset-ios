import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// The plan editor's rules (`PlanEditing`) and composed texts (`PlanText`).
@MainActor
@Suite("Plan editor")
struct PlanEditorTests {
    let now = Sample.time(5_000)

    /// The text without the invisible left-to-right isolates.
    private func plain(_ text: String) -> String {
        String(text.filter { !"\u{2066}\u{2067}\u{2069}".contains($0) }.map { $0 == "\u{00A0}" ? " " : $0 })
    }

    private func hasHebrewLetters(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
    }

    private func day(_ number: Int, weekday: Int?) -> PlanDayRecord {
        PlanDayRecord(id: Sample.id(number), name: "Day \(number)", weekday: weekday, colorHex: "#C8202F", sortOrder: number, updatedAt: now)
    }

    /// What a copy must keep of an item: everything but its identity and time.
    private struct ItemContent: Equatable {
        var exerciseID: UUID
        var order: Int
        var plannedSets: Int
        var repMin: Int?
        var repMax: Int?
        var rest: Int?
        var step: Double?
        var superset: Int?

        init(_ item: PlanItemRecord) {
            exerciseID = item.exerciseID
            order = item.order
            plannedSets = item.plannedSets
            repMin = item.repMinOverride
            repMax = item.repMaxOverride
            rest = item.restSecondsOverride
            step = item.stepKgOverride
            superset = item.supersetGroup
        }
    }

    private func content(_ day: PlanDayRecord) -> [ItemContent] {
        day.orderedItems.map { ItemContent($0) }
    }

    // MARK: Order

    @Test("Week order starts at the first weekday; any-day workouts come last; ties keep their order")
    func weekOrder() {
        let days = [day(1, weekday: nil), day(2, weekday: 4), day(3, weekday: 1), day(4, weekday: 1), day(5, weekday: 7), day(6, weekday: 12)]

        #expect(PlanEditing.weekOrder(of: days, firstWeekday: 1) == [3, 4, 2, 5, 1, 6].map { Sample.id($0) })
        // Monday first: Wednesday, Saturday, then Sunday.
        #expect(PlanEditing.weekOrder(of: days, firstWeekday: 2) == [2, 5, 3, 4, 1, 6].map { Sample.id($0) })
        // Saturday first.
        #expect(PlanEditing.weekOrder(of: days, firstWeekday: 7) == [5, 3, 4, 2, 1, 6].map { Sample.id($0) })
        #expect(PlanEditing.weekOrder(of: [], firstWeekday: 1).isEmpty)

        #expect(!PlanEditing.isInWeekOrder(days, firstWeekday: 1))
        let example = SeedData.examplePlan().orderedDays
        #expect(PlanEditing.isInWeekOrder(example, firstWeekday: 1))
        // Upper A is on Sunday: with Monday first it belongs at the end of the week.
        #expect(!PlanEditing.isInWeekOrder(example, firstWeekday: 2))
        #expect(PlanEditing.weekOrder(of: example, firstWeekday: 2).last == SeedData.PlanID.upperA)
    }

    @Test("Moving one row up or down")
    func movingOneRow() {
        let ids = [1, 2, 3].map { Sample.id($0) }

        #expect(PlanEditing.order(of: ids, moving: Sample.id(2), by: -1) == [2, 1, 3].map { Sample.id($0) })
        #expect(PlanEditing.order(of: ids, moving: Sample.id(2), by: 1) == [1, 3, 2].map { Sample.id($0) })
        #expect(PlanEditing.order(of: ids, moving: Sample.id(1), by: -1) == nil)
        #expect(PlanEditing.order(of: ids, moving: Sample.id(3), by: 1) == nil)
        #expect(PlanEditing.order(of: ids, moving: Sample.id(9), by: 1) == nil)
        #expect(PlanEditing.order(of: ids, moving: Sample.id(2), by: 0) == nil)
    }

    // MARK: Copies

    @Test("A copy of a workout has the same exercises, comes right after it, is for any day and has its own colour")
    func duplicateWorkout() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let source = try world.upperA()
        let first = try #require(source.orderedItems.first)
        try world.plans.updateItem(first.id, now: now) { item in
            item.plannedSets = 5
            item.repMinOverride = 6
            item.repMaxOverride = 8
            item.restSecondsOverride = 200
            item.stepKgOverride = 1.25
            item.supersetGroup = 1
        }
        let edited = try world.upperA()
        let known = Set(try world.exercises.exercisesByID().keys)

        let copy = try PlanEditing.duplicateDay(
            SeedData.PlanID.upperA,
            named: "Upper A copy",
            in: world.plans,
            knownExercises: known,
            now: now.addingTimeInterval(1),
            newID: ids.next
        )

        #expect(copy.id == Sample.id(50_000))
        #expect(copy.name == "Upper A copy")
        #expect(copy.weekday == nil)
        // Red, blue, yellow and green are taken by the example plan: the next plate is purple.
        #expect(copy.colorHex == "#6F42C1")
        #expect(content(copy) == content(edited))
        #expect(Set(copy.items.map(\.id)).isDisjoint(with: edited.items.map(\.id)))

        let plan = try #require(try world.plans.activePlan())
        #expect(plan.orderedDays.map(\.name) == ["Upper A", "Upper A copy", "Lower A", "Upper B", "Lower B"])
        // The original is as it was.
        #expect(try world.upperA().orderedItems == edited.orderedItems)

        #expect(throws: StoreError.notFound(.planDay, Sample.id(7))) {
            try PlanEditing.duplicateDay(Sample.id(7), named: "X", in: world.plans, knownExercises: known, now: now)
        }
    }

    @Test("A copy of a plan has the same workouts and block, and is not active")
    func duplicatePlan() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let example = SeedData.PlanID.examplePlan
        let item = try #require(try world.upperA().orderedItems.first)
        try world.plans.setOverrides(ofItem: item.id, repMin: 5, repMax: 7, restSeconds: 120, stepKg: 5, now: now)
        try world.plans.setBlock(ofPlan: example, startDate: Sample.time(0), lengthWeeks: 8, deloadEveryWeeks: 4, now: now)
        let source = try #require(try world.plans.plan(id: example))
        let known = Set(try world.exercises.exercisesByID().keys)

        let copy = try PlanEditing.duplicatePlan(
            example,
            named: "Summer",
            in: world.plans,
            knownExercises: known,
            now: now.addingTimeInterval(1),
            newID: ids.next
        )

        #expect(copy.id == Sample.id(50_000))
        #expect(copy.name == "Summer")
        #expect(!copy.isActive)
        #expect(copy.orderedDays.map(\.name) == source.orderedDays.map(\.name))
        #expect(copy.orderedDays.map(\.weekday) == source.orderedDays.map(\.weekday))
        #expect(copy.orderedDays.map(\.colorHex) == source.orderedDays.map(\.colorHex))
        #expect(copy.orderedDays.map { content($0) } == source.orderedDays.map { content($0) })
        #expect(Set(copy.days.map(\.id)).isDisjoint(with: source.days.map(\.id)))
        #expect(copy.blockStartDate == source.blockStartDate)
        #expect(copy.blockLengthWeeks == 8)
        #expect(copy.deloadEveryWeeks == 4)

        // The original is untouched and still the active plan.
        #expect(try world.plans.plan(id: example) == source)
        #expect(try world.plans.activePlan()?.id == example)
        #expect(try world.plans.plans().count == 2)

        #expect(throws: StoreError.notFound(.plan, Sample.id(7))) {
            try PlanEditing.duplicatePlan(Sample.id(7), named: "X", in: world.plans, knownExercises: known, now: now)
        }
    }

    @Test("The example workouts are added to an empty plan as new records")
    func exampleWorkouts() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let empty = try world.plans.createPlan(name: "Mine", activate: true, now: now, id: Sample.id(1))
        let known = Set(try world.exercises.exercisesByID().keys)

        let filled = try PlanEditing.addExampleWorkouts(toPlan: empty.id, in: world.plans, knownExercises: known, now: now, newID: ids.next)

        let example = SeedData.examplePlan()
        #expect(filled.id == empty.id)
        #expect(filled.orderedDays.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(filled.orderedDays.map(\.weekday) == [1, 2, 4, 5])
        #expect(filled.orderedDays.map(\.colorHex) == example.orderedDays.map(\.colorHex))
        #expect(filled.orderedDays.map { content($0) } == example.orderedDays.map { content($0) })
        #expect(Set(filled.days.map(\.id)).isDisjoint(with: example.days.map(\.id)))
        // The seeded example plan itself is unchanged.
        #expect(try world.plans.plan(id: SeedData.PlanID.examplePlan)?.days == example.days)
    }

    @Test("Without the library the example workouts come without exercises")
    func exampleWorkoutsWithoutLibrary() throws {
        let world = try StoreWorld(seeded: false)
        let empty = try world.plans.createPlan(name: "Mine", now: now, id: Sample.id(1))

        let filled = try PlanEditing.addExampleWorkouts(toPlan: empty.id, in: world.plans, knownExercises: [], now: now)

        #expect(filled.orderedDays.map(\.name) == ["Upper A", "Lower A", "Upper B", "Lower B"])
        #expect(filled.days.allSatisfy { $0.items.isEmpty })
    }

    // MARK: History stays

    @Test("Editing the plan changes neither a finished workout nor the open one")
    func planEditsKeepWorkouts() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let finished = try world.logSession(at: Sample.time(0), ids: ids)
        let open = try world.workouts.start(planDay: SeedData.PlanID.lowerA, now: Sample.time(week), idGenerator: ids.next)
        let later = Sample.time(week + 600)
        let known = Set(try world.exercises.exercisesByID().keys)

        let upperItem = try #require(try world.upperA().orderedItems.first)
        try world.plans.updateItem(upperItem.id, now: later) { item in
            item.plannedSets = 6
            item.repMinOverride = 3
            item.repMaxOverride = 5
            item.restSecondsOverride = 300
            item.stepKgOverride = 10
        }
        let lowerItem = try #require(try world.day(SeedData.PlanID.lowerA).orderedItems.first)
        try world.plans.deleteItem(lowerItem.id, now: later, undo: world.undo)
        try world.plans.renameDay(SeedData.PlanID.upperA, to: "Push", now: later)
        try world.plans.setColor("#0E8C8C", ofDay: SeedData.PlanID.upperA, now: later)
        try world.plans.setWeekday(nil, ofDay: SeedData.PlanID.lowerA, now: later)
        try PlanEditing.duplicateDay(SeedData.PlanID.upperA, named: "Push copy", in: world.plans, knownExercises: known, now: later)
        try world.plans.deleteDay(SeedData.PlanID.lowerA, now: later, undo: world.undo)
        try world.plans.deletePlan(SeedData.PlanID.examplePlan, now: later, undo: world.undo)

        #expect(try world.workouts.workout(id: finished.id) == finished)
        #expect(try world.workouts.workout(id: open.id) == open)
        #expect(try world.workouts.openWorkout() == open)
    }

    // MARK: Weight steps

    @Test("The weight step stepper walks a list of common steps in the display unit")
    func weightSteps() throws {
        #expect(PlanEditing.stepKg(above: 2.5, in: .kg) == 5)
        #expect(PlanEditing.stepKg(below: 2.5, in: .kg) == 2)
        #expect(PlanEditing.stepKg(above: 20, in: .kg) == nil)
        #expect(PlanEditing.stepKg(below: 0.25, in: .kg) == nil)
        // A step that is not in the list moves to its neighbours.
        #expect(PlanEditing.stepKg(above: 3, in: .kg) == 5)
        #expect(PlanEditing.stepKg(below: 3, in: .kg) == 2.5)
        #expect(PlanEditing.stepKg(above: 50, in: .kg) == nil)
        #expect(PlanEditing.stepKg(below: 50, in: .kg) == 20)

        // 2.5 kg is the 5 lb plate pair: the neighbours are 2.5 lb and 10 lb, stored in kg.
        let up = try #require(PlanEditing.stepKg(above: 2.5, in: .lb))
        let down = try #require(PlanEditing.stepKg(below: 2.5, in: .lb))
        #expect(abs(up - Units.kilograms(fromPounds: 10)) < 0.000_001)
        #expect(abs(down - Units.kilograms(fromPounds: 2.5)) < 0.000_001)
        #expect(plain(PlanText.step(up, unit: .lb)) == "10 lb")
        #expect(plain(PlanText.step(down, unit: .lb)) == "2.5 lb")
        // Walking up and down again lands on the same step.
        #expect(PlanEditing.stepKg(below: up, in: .lb).map { abs($0 - Units.kilograms(fromPounds: 5)) < 0.000_001 } == true)
        #expect(PlanEditing.stepKg(above: Units.kilograms(fromPounds: 20), in: .lb) == nil)
        #expect(PlanEditing.stepKg(below: Units.kilograms(fromPounds: 0.5), in: .lb) == nil)

        #expect(plain(PlanText.step(2.5, unit: .kg)) == "2.5 kg")
        #expect(plain(PlanText.step(1.25, unit: .kg)) == "1.25 kg")
        #expect(plain(PlanText.step(2.5, unit: .lb)) == "5 lb")
    }

    @Test("Weekdays outside 1 to 7 count as any day")
    func validWeekday() {
        #expect(PlanEditing.validWeekday(nil) == nil)
        #expect(PlanEditing.validWeekday(0) == nil)
        #expect(PlanEditing.validWeekday(8) == nil)
        #expect(PlanEditing.validWeekday(1) == 1)
        #expect(PlanEditing.validWeekday(7) == 7)
    }

    // MARK: Texts

    @Test("Counts, weekdays and the line under a workout, in English and Hebrew")
    func countsAndWeekdays() {
        #expect(PlanText.weekday(nil, language: .english) == "Any day")
        #expect(PlanText.weekday(9, language: .english) == "Any day")
        #expect(PlanText.weekday(1, language: .english) == "Sunday")
        #expect(PlanText.weekday(7, language: .english) == "Saturday")
        #expect(PlanText.weekday(nil, language: .hebrew) == "כל יום")
        #expect(hasHebrewLetters(PlanText.weekday(1, language: .hebrew)))

        #expect(PlanText.exerciseCount(0, language: .english) == "No exercises")
        #expect(PlanText.exerciseCount(1, language: .english) == "1 exercise")
        #expect(PlanText.exerciseCount(6, language: .english) == "6 exercises")
        #expect(PlanText.exerciseCount(1, language: .hebrew) == "תרגיל אחד")
        #expect(PlanText.exerciseCount(6, language: .hebrew) == "6 תרגילים")

        #expect(PlanText.workoutCount(0, language: .english) == "No workouts")
        #expect(PlanText.workoutCount(1, language: .english) == "1 workout")
        #expect(PlanText.workoutCount(4, language: .english) == "4 workouts")
        #expect(PlanText.workoutCount(4, language: .hebrew) == "4 אימונים")

        #expect(PlanText.setCount(1, language: .english) == "1 set")
        #expect(PlanText.setCount(3, language: .english) == "3 sets")
        #expect(PlanText.setCount(3, language: .hebrew) == "3 סטים")

    }

    @Test("The sentence of the week, the line of a workout and of its exercises")
    func sentences() throws {
        let plan = SeedData.examplePlan()
        #expect(plain(PlanText.weekSentence(of: plan, language: .english)).hasSuffix("Four workouts, three days off."))
        #expect(hasHebrewLetters(PlanText.weekSentence(of: plan, language: .hebrew)))

        let upperA = plan.orderedDays[0]
        #expect(plain(PlanText.everyWeekday(1, language: .english)) == "Every Sunday")
        #expect(PlanText.everyWeekday(nil, language: .english) == "Any day")
        #expect(PlanText.daySummary(day(1, weekday: nil), minutes: 0, language: .english) == "No exercises")
        #expect(plain(PlanText.daySummary(upperA, minutes: 45, language: .english)).hasSuffix("about 45 minutes"))
        #expect(plain(PlanText.builderLine(day(1, weekday: 1), language: .english)) == "Sunday, no exercises yet")
        #expect(plain(PlanText.newWorkoutName(taken: ["Workout 1"], language: .english)) == "Workout 2")

        let world = try StoreWorld()
        let item = try #require(try world.upperA().orderedItems.first)
        // Chest Press Machine: 10–12 reps.
        let exercise = try #require(try world.exercises.exercise(id: item.exerciseID))
        #expect(plain(PlanText.setsOfReps(item, exercise: exercise, language: .english)) == "3 sets of 10–12")
        #expect(PlanText.setsOfReps(item, exercise: nil, language: .english) == "3 sets")
        var custom = item
        custom.plannedSets = 1
        custom.repMinOverride = 6
        custom.repMaxOverride = 6
        #expect(plain(PlanText.setsOfReps(custom, exercise: exercise, language: .english)) == "1 set of 6")
    }

    @Test("Rest steps by 15 seconds inside its limits")
    func restSteps() {
        #expect(PlanEditing.restSeconds(120, steps: 1) == 135)
        #expect(PlanEditing.restSeconds(100, steps: 1) == 105)
        #expect(PlanEditing.restSeconds(100, steps: -1) == 90)
        #expect(PlanEditing.restSeconds(0, steps: -1) == 0)
        #expect(PlanEditing.restSeconds(900, steps: 1) == 900)
    }

    @Test("The name of a copy does not repeat a name in use")
    func copyNames() {
        #expect(PlanText.copyName(of: "Upper A", taken: ["Upper A", "Lower A"], language: .english) == "Upper A copy")
        #expect(PlanText.copyName(of: "Upper A", taken: ["Upper A", "upper a COPY"], language: .english) == "Upper A copy 2")
        #expect(PlanText.copyName(of: "Upper A", taken: ["Upper A copy", "Upper A copy 2"], language: .english) == "Upper A copy 3")
        #expect(PlanText.copyName(of: "Upper A", taken: [], language: .hebrew) == "Upper A (עותק)")
        #expect(PlanText.copyName(of: "Upper A", taken: ["Upper A (עותק)"], language: .hebrew) == "Upper A (עותק 2)")
    }

    @Test("Every plate colour of the palette has a name in English and Hebrew")
    func colourNames() {
        let english = SeedData.defaultPlateColors.map { PlanText.colorName(hex: $0, language: .english) }
        let hebrew = SeedData.defaultPlateColors.map { PlanText.colorName(hex: $0, language: .hebrew) }
        let slugs = SeedData.defaultPlateColors.map { PlanText.colorSlug(hex: $0) }

        #expect(english == ["Red", "Blue", "Yellow", "Green", "Purple", "Orange", "Teal", "Pink", "Slate", "Brown"])
        #expect(Set(hebrew).count == SeedData.defaultPlateColors.count)
        #expect(hebrew.allSatisfy { hasHebrewLetters($0) })
        #expect(slugs == ["red", "blue", "yellow", "green", "purple", "orange", "teal", "pink", "grey", "brown"])

        #expect(PlanText.colorName(hex: " #c8202f ", language: .english) == "Red")
        #expect(PlanText.colorSlug(hex: "#c8202f") == "red")
        #expect(PlanText.colorName(hex: "#123456", language: .english) == "Other colour")
        #expect(PlanText.colorName(hex: "", language: .hebrew) == "צבע אחר")
        #expect(PlanText.colorSlug(hex: "#123456") == "other")
    }

    @Test("The colours other workouts use, by colour")
    func colourUsage() {
        let plan = SeedData.examplePlan()

        let all = PlanEditing.colorUsage(in: plan, except: nil)
        #expect(all["#C8202F"] == ["Upper A"])
        #expect(all["#1550C0"] == ["Lower A"])
        #expect(all.count == 4)

        let others = PlanEditing.colorUsage(in: plan, except: SeedData.PlanID.upperA)
        #expect(others["#C8202F"] == nil)
        #expect(others.count == 3)
    }
    // MARK: What a workout trains

    @Test("The parts of the body in everyday words, each once, in the order of the exercises")
    func bodyParts() {
        func english(_ groups: [MuscleGroup]) -> String? { BodyPartWords.line(for: groups, language: .english) }
        func hebrew(_ groups: [MuscleGroup]) -> String? {
            BodyPartWords.line(for: groups, language: .hebrew).map { plain($0).replacingOccurrences(of: "\u{200F}", with: "") }
        }
        let upper: [MuscleGroup] = [.chest, .back, .shoulders, .biceps, .triceps, .chest]
        #expect(english(upper) == "Chest, back, shoulders and arms")
        #expect(hebrew(upper) == "חזה, גב, כתפיים וידיים")
        let lower: [MuscleGroup] = [.quads, .hamstrings, .calves, .abs]
        #expect(english(lower) == "Legs and abs")
        #expect(hebrew(lower) == "רגליים ובטן")
        #expect(english([.chest, .back, .quads, .abs]) == "Whole body")
        #expect(hebrew([.chest, .back, .calves]) == "כל הגוף")
        // One part of the legs keeps its own name.
        #expect(english([.quads]) == "Thighs")
        #expect(english([.other]) == nil)
        #expect(english([]) == nil)
    }

    // MARK: When the weight goes up

    @Test("The sentence under the numbers of an exercise, in every form and both languages")
    func weightRule() {
        func rule(
            _ fewest: Int, _ most: Int, step: Double = 2.5, load: LoadType = .total, language: DisplayLanguage = .english
        ) -> String? {
            PlanText.weightRule(fewest: fewest, most: most, stepKg: step, loadType: load, unit: .kg, language: language)
                .map { text in
                    String(String.UnicodeScalarView(text.unicodeScalars.filter {
                        !(0x2066...0x2069).contains($0.value) && $0.value != 0x200F
                    })).replacingOccurrences(of: "\u{00A0}", with: " ")
                }
        }
        #expect(rule(10, 12) == "When you do 12 in every set with 2 to spare, the app adds 2.5 kg and starts again from 10.")
        #expect(rule(12, 12) == "When you do 12 in every set with 2 to spare, the app adds 2.5 kg.")
        #expect(rule(10, 12, load: .assistance) == "When you do 12 in every set with 2 to spare, the app takes away 2.5 kg of help and starts again from 10.")
        #expect(rule(8, 8, load: .assistance) == "When you do 8 in every set with 2 to spare, the app takes away 2.5 kg of help.")
        #expect(rule(10, 12, language: .hebrew) == "כשמגיעים ל-12 בכל הסטים ונשאר כוח לעוד 2, האפליקציה מוסיפה 2.5 ק״ג וחוזרים ל-10.")
        #expect(rule(12, 12, language: .hebrew) == "כשמגיעים ל-12 בכל הסטים ונשאר כוח לעוד 2, האפליקציה מוסיפה 2.5 ק״ג.")
        #expect(rule(10, 12, load: .assistance, language: .hebrew) == "כשמגיעים ל-12 בכל הסטים ונשאר כוח לעוד 2, האפליקציה מורידה 2.5 ק״ג של עזרה וחוזרים ל-10.")
        #expect(rule(10, 12, step: 0) == nil)
        #expect(rule(10, 12, step: .nan) == nil)
    }

    // MARK: Automatic names

    @Test("Empty workouts with an automatic name are numbered in week order; given names stay")
    func renumbering() {
        var second = day(2, weekday: 1)
        second.name = "Workout 2"
        var given = day(1, weekday: 2)
        given.name = "Push"
        var first = day(3, weekday: 4)
        first.name = "אימון 1"
        let changes = PlanEditing.renumbered([second, given, first], language: .english)
        #expect(changes.map(\.id) == [second.id, first.id])
        #expect(changes.map { plain($0.name) } == ["Workout 1", "Workout 2"])
        #expect(Set(changes.map(\.colorHex) + [given.colorHex]).count == 3)

        // A deleted workout that Undo can bring back keeps its name.
        var gone = day(4, weekday: 3)
        gone.name = "Workout 1"
        #expect(PlanEditing.renumbered([second], reserved: [gone], language: .english).map { plain($0.name) } == ["Workout 2"])
        #expect(!PlanText.isAutomaticWorkoutName("Workout A"))
        #expect(!PlanText.isAutomaticWorkoutName("Leg day 2"))
    }

    @Test("In a button the number of a workout stays with the word before it")
    func unbrokenName() {
        #expect(PlanText.unbroken("Workout 1") == "Workout\u{00A0}1")
        #expect(PlanText.unbroken("אימון 12") == "אימון\u{00A0}12")
        #expect(PlanText.unbroken("Upper body") == "Upper body")
    }
}
