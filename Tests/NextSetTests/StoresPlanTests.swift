import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// ``PlanStore``: plans, workout days, items, and the rule that plan edits never touch history.
@MainActor
@Suite("Stores: plans")
struct StoresPlanTests {
    let now = Sample.time(1_000)

    // MARK: Plans

    @Test("The seeded example plan is the active plan")
    func activePlanAfterSeed() throws {
        let world = try StoreWorld()

        #expect(try world.plans.activePlan() == SeedData.examplePlan())
        #expect(try world.plans.plans() == [SeedData.examplePlan()])
        #expect(try world.plans.plan(id: SeedData.PlanID.examplePlan) == SeedData.examplePlan())
        #expect(try world.plans.planDay(id: SeedData.PlanID.lowerA)?.name == "Lower A")
        #expect(try world.plans.plan(id: Sample.id(1)) == nil)
        #expect(try world.plans.planDay(id: Sample.id(1)) == nil)
    }

    @Test("Several plans, one active")
    func severalPlansOneActive() throws {
        let world = try StoreWorld(seeded: false)
        #expect(try world.plans.activePlan() == nil)

        // The first plan becomes active by itself; a later one does not.
        let first = try world.plans.createPlan(name: "  Push / Pull  ", now: now, id: Sample.id(1))
        #expect(first == PlanRecord(id: Sample.id(1), name: "Push / Pull", isActive: true, sortOrder: 0, updatedAt: now))
        let second = try world.plans.createPlan(name: "Travel", now: now.addingTimeInterval(1), id: Sample.id(2))
        #expect(!second.isActive)
        #expect(second.sortOrder == 1)
        #expect(try world.plans.activePlan() == first)

        let activated = try world.plans.setActivePlan(second.id, now: now.addingTimeInterval(2))
        #expect(activated.isActive)
        #expect(activated.updatedAt == now.addingTimeInterval(2))
        #expect(try world.plans.activePlan()?.id == second.id)
        let firstNow = try #require(try world.plans.plan(id: first.id))
        #expect(!firstNow.isActive)
        #expect(firstNow.updatedAt == now.addingTimeInterval(2))
        #expect(try world.plans.plans().filter(\.isActive).count == 1)

        // A plan created as active takes over.
        let third = try world.plans.createPlan(name: "Deload block", activate: true, now: now.addingTimeInterval(3), id: Sample.id(3))
        #expect(try world.plans.plans().filter(\.isActive).map(\.id) == [third.id])
        #expect(try world.plans.plans().map(\.id) == [first.id, second.id, third.id])
        #expect(try world.store.saved.planRecords().filter(\.isActive).map(\.id) == [third.id])

        // Activating the active plan changes nothing.
        #expect(try world.plans.setActivePlan(third.id, now: now.addingTimeInterval(50)) == third)

        #expect(throws: StoreError.invalidValue(field: "name")) {
            try world.plans.createPlan(name: " \n", now: now)
        }
        #expect(throws: StoreError.notFound(.plan, Sample.id(9))) {
            try world.plans.setActivePlan(Sample.id(9), now: now)
        }
    }

    @Test("Renaming a plan, its training block, and the order of plans")
    func planDetails() throws {
        let world = try StoreWorld()
        let example = SeedData.PlanID.examplePlan
        let other = try world.plans.createPlan(name: "Travel", now: now, id: Sample.id(2))

        let renamed = try world.plans.renamePlan(example, to: "Upper / Lower 4x", now: now.addingTimeInterval(1))
        #expect(renamed.name == "Upper / Lower 4x")
        #expect(renamed.updatedAt == now.addingTimeInterval(1))
        #expect(renamed.days == SeedData.examplePlan().days)
        // The same name again writes nothing.
        #expect(try world.plans.renamePlan(example, to: "Upper / Lower 4x", now: now.addingTimeInterval(9)) == renamed)
        #expect(throws: StoreError.invalidValue(field: "name")) {
            try world.plans.renamePlan(example, to: "", now: now)
        }

        let block = try world.plans.setBlock(ofPlan: example, startDate: Sample.time(0), lengthWeeks: 8, deloadEveryWeeks: 4, now: now.addingTimeInterval(2))
        #expect(block.blockStartDate == Sample.time(0))
        #expect(block.blockLengthWeeks == 8)
        #expect(block.deloadEveryWeeks == 4)
        let cleared = try world.plans.setBlock(ofPlan: example, startDate: nil, lengthWeeks: 0, deloadEveryWeeks: nil, now: now.addingTimeInterval(3))
        #expect(cleared.blockStartDate == nil)
        #expect(cleared.blockLengthWeeks == nil)
        #expect(cleared.deloadEveryWeeks == nil)

        let reordered = try world.plans.reorderPlans([other.id, example], now: now.addingTimeInterval(4))
        #expect(reordered.map(\.id) == [other.id, example])
        #expect(reordered.map(\.sortOrder) == [0, 1])
        #expect(try world.store.saved.planRecords().map(\.id) == [other.id, example])
    }

    @Test("Deleting the active plan activates nothing by itself")
    func deleteActivePlan() throws {
        let world = try StoreWorld()
        let other = try world.plans.createPlan(name: "Travel", now: now, id: Sample.id(2))

        try world.plans.deletePlan(SeedData.PlanID.examplePlan, now: now.addingTimeInterval(1))

        #expect(try world.plans.plans() == [other])
        #expect(try world.plans.activePlan() == nil)
        let counts = try world.store.savedCounts()
        #expect(counts["Plan"] == 1)
        #expect(counts["PlanDay"] == 0)
        #expect(counts["PlanItem"] == 0)
        #expect(throws: StoreError.notFound(.plan, SeedData.PlanID.examplePlan)) {
            try world.plans.deletePlan(SeedData.PlanID.examplePlan, now: now)
        }
    }

    // MARK: Days

    @Test("A new workout day gets the next plate colour no day of the plan uses")
    func newDayColour() throws {
        let world = try StoreWorld()
        let plan = try #require(try world.plans.activePlan())
        let used = plan.days.map(\.colorHex)

        let day = try world.plans.addDay(toPlan: plan.id, name: " Arms ", weekday: 6, now: now, id: Sample.id(1))

        #expect(day == SeedData.newPlanDay(id: Sample.id(1), name: "Arms", weekday: 6, after: plan.days, updatedAt: now))
        #expect(day.colorHex == SeedData.nextPlateColor(avoiding: used))
        #expect(!used.contains(day.colorHex))
        #expect(SeedData.defaultPlateColors.contains(day.colorHex))
        #expect(day.sortOrder == plan.days.count)
        #expect(day.items.isEmpty)
        let stored = try #require(try world.plans.plan(id: plan.id))
        #expect(stored.orderedDays.map(\.id) == plan.orderedDays.map(\.id) + [day.id])
        #expect(stored.updatedAt == now)

        // The next one avoids that colour too; a colour that is asked for is used.
        let next = try world.plans.addDay(toPlan: plan.id, name: "Core", now: now.addingTimeInterval(1), id: Sample.id(2))
        #expect(next.colorHex == SeedData.nextPlateColor(avoiding: used + [day.colorHex]))
        #expect(next.weekday == nil)
        let chosen = try world.plans.addDay(toPlan: plan.id, name: "Mobility", colorHex: "#123456", now: now.addingTimeInterval(2), id: Sample.id(3))
        #expect(chosen.colorHex == "#123456")
        #expect(try world.store.saved.record(PlanDay.self, uuid: chosen.id) == chosen)
    }

    @Test("In an empty plan the days take the plate colours in order")
    func coloursInEmptyPlan() throws {
        let world = try StoreWorld(seeded: false)
        let plan = try world.plans.createPlan(name: "Mine", now: now, id: Sample.id(1))

        var colours: [String] = []
        for index in 0..<4 {
            let day = try world.plans.addDay(toPlan: plan.id, name: "Day \(index + 1)", now: now.addingTimeInterval(Double(index)), id: Sample.id(10 + index))
            colours.append(day.colorHex)
        }

        #expect(colours == Array(SeedData.defaultPlateColors.prefix(4)))
        #expect(try world.plans.plan(id: plan.id)?.orderedDays.map(\.sortOrder) == [0, 1, 2, 3])
    }

    @Test("Name, weekday and colour of a workout day, with validation")
    func editDay() throws {
        let world = try StoreWorld()
        let id = SeedData.PlanID.upperA
        let before = try world.upperA()

        let renamed = try world.plans.renameDay(id, to: "Push", now: now)
        #expect(renamed.name == "Push")
        #expect(renamed.updatedAt == now)
        #expect(renamed.items == before.items)

        let moved = try world.plans.setWeekday(3, ofDay: id, now: now.addingTimeInterval(1))
        #expect(moved.weekday == 3)
        let free = try world.plans.setWeekday(nil, ofDay: id, now: now.addingTimeInterval(2))
        #expect(free.weekday == nil)
        let coloured = try world.plans.setColor("#00AA55", ofDay: id, now: now.addingTimeInterval(3))
        #expect(coloured.colorHex == "#00AA55")

        let all = try world.plans.updateDay(id, now: now.addingTimeInterval(4)) { day in
            day.name = "Upper A"
            day.weekday = 1
            day.sortOrder = 7
            day.items = []
        }
        #expect(all.name == "Upper A")
        #expect(all.weekday == 1)
        // The order and the items are not changed through updateDay.
        #expect(all.sortOrder == before.sortOrder)
        #expect(all.items == before.items)
        #expect(try world.store.saved.record(PlanDay.self, uuid: id) == all)
        // Only the day was stamped, not the plan.
        #expect(try world.plans.plan(id: SeedData.PlanID.examplePlan)?.updatedAt == SeedData.seedUpdatedAt)

        #expect(throws: StoreError.invalidValue(field: "weekday")) {
            try world.plans.setWeekday(8, ofDay: id, now: now)
        }
        #expect(throws: StoreError.invalidValue(field: "weekday")) {
            try world.plans.setWeekday(0, ofDay: id, now: now)
        }
        #expect(throws: StoreError.invalidValue(field: "name")) {
            try world.plans.renameDay(id, to: "  ", now: now)
        }
        #expect(throws: StoreError.invalidValue(field: "weekday")) {
            try world.plans.addDay(toPlan: SeedData.PlanID.examplePlan, name: "X", weekday: 9, now: now)
        }
        #expect(throws: StoreError.notFound(.planDay, Sample.id(5))) {
            try world.plans.renameDay(Sample.id(5), to: "X", now: now)
        }
        #expect(throws: StoreError.notFound(.plan, Sample.id(5))) {
            try world.plans.addDay(toPlan: Sample.id(5), name: "X", now: now)
        }
    }

    @Test("Reordering workout days")
    func reorderDays() throws {
        let world = try StoreWorld()
        let plan = try #require(try world.plans.activePlan())
        let ids = plan.orderedDays.map(\.id)

        let moved = try world.plans.moveDays(inPlan: plan.id, fromOffsets: IndexSet(integer: 0), toOffset: 4, now: now)
        #expect(moved.orderedDays.map(\.id) == [ids[1], ids[2], ids[3], ids[0]])
        #expect(moved.orderedDays.map(\.sortOrder) == [0, 1, 2, 3])
        #expect(moved.updatedAt == now)
        #expect(moved.orderedDays.allSatisfy { $0.updatedAt == now })
        #expect(moved.orderedDays.map(\.items) == [ids[1], ids[2], ids[3], ids[0]].map { id in plan.days.first { $0.id == id }?.items })

        let back = try world.plans.reorderDays(inPlan: plan.id, order: [ids[0], ids[1]], now: now.addingTimeInterval(1))
        #expect(back.orderedDays.map(\.id) == ids)
        #expect(try world.store.saved.record(Plan.self, uuid: plan.id) == back)

        // The same order again writes nothing.
        #expect(try world.plans.reorderDays(inPlan: plan.id, order: ids, now: now.addingTimeInterval(9)) == back)
    }

    // MARK: Items

    @Test("Adding, editing and reordering the exercises of a workout day")
    func items() throws {
        let world = try StoreWorld()
        let day = try world.upperA()
        let used = Set(day.items.map(\.exerciseID))
        let extra = try #require(try world.exercises.exercises().first { !used.contains($0.id) })

        let added = try world.plans.addItem(toDay: day.id, exerciseID: extra.id, now: now, id: Sample.id(1))
        #expect(added == PlanItemRecord(id: Sample.id(1), exerciseID: extra.id, order: day.items.count, plannedSets: WorkoutBuilder.defaultPlannedSets, updatedAt: now))
        #expect(try world.upperA().updatedAt == now)
        #expect(try world.upperA().orderedItems.last == added)

        let sets = try world.plans.setPlannedSets(5, ofItem: added.id, now: now.addingTimeInterval(1))
        #expect(sets.plannedSets == 5)
        #expect(try world.plans.setPlannedSets(0, ofItem: added.id, now: now.addingTimeInterval(2)).plannedSets == 1)

        let overridden = try world.plans.setOverrides(ofItem: added.id, repMin: 6, repMax: 8, restSeconds: 150, stepKg: 1.25, now: now.addingTimeInterval(3))
        #expect(overridden.repMinOverride == 6)
        #expect(overridden.repMaxOverride == 8)
        #expect(overridden.restSecondsOverride == 150)
        #expect(overridden.stepKgOverride == 1.25)
        let cleared = try world.plans.setOverrides(ofItem: added.id, repMin: nil, repMax: -2, restSeconds: 0, stepKg: 0, now: now.addingTimeInterval(4))
        #expect(cleared.repMinOverride == nil)
        #expect(cleared.repMaxOverride == nil)
        #expect(cleared.restSecondsOverride == 0)
        #expect(cleared.stepKgOverride == nil)

        let grouped = try world.plans.setSupersetGroup(1, ofItem: added.id, now: now.addingTimeInterval(5))
        #expect(grouped.supersetGroup == 1)
        #expect(grouped.updatedAt == now.addingTimeInterval(5))
        #expect(try world.store.saved.record(PlanItem.self, uuid: added.id) == grouped)

        let other = try #require(try world.exercises.exercises().first { !used.contains($0.id) && $0.id != extra.id })
        try world.plans.setOverrides(ofItem: added.id, repMin: 5, repMax: 7, restSeconds: nil, stepKg: nil, now: now.addingTimeInterval(6))
        let replaced = try world.plans.replaceExercise(ofItem: added.id, with: other.id, now: now.addingTimeInterval(7))
        #expect(replaced.exerciseID == other.id)
        #expect(replaced.repMinOverride == nil)
        #expect(replaced.repMaxOverride == nil)
        #expect(replaced.supersetGroup == 1)
        #expect(replaced.order == added.order)

        let ids = try world.upperA().orderedItems.map(\.id)
        let moved = try world.plans.moveItems(inDay: day.id, fromOffsets: IndexSet(integer: ids.count - 1), toOffset: 0, now: now.addingTimeInterval(8))
        #expect(moved.orderedItems.map(\.id) == [added.id] + ids.dropLast())
        #expect(moved.orderedItems.map(\.order) == Array(0..<ids.count))
        let reordered = try world.plans.reorderItems(inDay: day.id, order: ids, now: now.addingTimeInterval(9))
        #expect(reordered.orderedItems.map(\.id) == ids)
        #expect(try world.store.saved.record(PlanDay.self, uuid: day.id) == reordered)

        let without = try world.plans.deleteItem(added.id, now: now.addingTimeInterval(10))
        #expect(without.orderedItems.map(\.id) == day.orderedItems.map(\.id))
        #expect(try world.store.saved.record(PlanItem.self, uuid: added.id) == nil)

        #expect(throws: StoreError.notFound(.exercise, Sample.id(7))) {
            try world.plans.addItem(toDay: day.id, exerciseID: Sample.id(7), now: now)
        }
        #expect(throws: StoreError.notFound(.planDay, Sample.id(7))) {
            try world.plans.addItem(toDay: Sample.id(7), exerciseID: extra.id, now: now)
        }
        #expect(throws: StoreError.notFound(.planItem, Sample.id(7))) {
            try world.plans.setPlannedSets(3, ofItem: Sample.id(7), now: now)
        }
        #expect(throws: StoreError.notFound(.planItem, Sample.id(7))) {
            try world.plans.deleteItem(Sample.id(7), now: now)
        }
    }

    @Test("An item's overrides are what the next workout of that day uses")
    func overridesReachTheWorkout() throws {
        let world = try StoreWorld()
        let day = try world.upperA()
        let item = try #require(day.orderedItems.first)
        try world.plans.setOverrides(ofItem: item.id, repMin: 4, repMax: 6, restSeconds: 200, stepKg: 5, now: now)
        try world.plans.setPlannedSets(5, ofItem: item.id, now: now.addingTimeInterval(1))

        let workout = try world.workouts.start(planDay: day.id, now: now.addingTimeInterval(60), idGenerator: IDSource().next)

        let entry = try #require(workout.orderedExercises.first)
        #expect(entry.repMin == 4)
        #expect(entry.repMax == 6)
        #expect(entry.restSeconds == 200)
        #expect(entry.stepKg == 5)
        #expect(entry.sets.count == 5)
    }

    // MARK: History is not touched

    @Test("Editing or deleting plan days and items never alters a past workout")
    func planEditsLeaveHistoryAlone() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let upper = try world.logSession(planDay: SeedData.PlanID.upperA, at: Sample.time(0), ids: ids)
        let lower = try world.logSession(planDay: SeedData.PlanID.lowerA, at: Sample.time(86_400), ids: ids)
        let open = try world.workouts.start(planDay: SeedData.PlanID.upperB, now: Sample.time(2 * 86_400), idGenerator: ids.next)
        let history = [upper, lower]
        let day = try world.upperA()
        let item = try #require(day.orderedItems.first)
        let later = Sample.time(3 * 86_400)

        try world.plans.renameDay(day.id, to: "Push day", now: later)
        try world.plans.setColor("#000000", ofDay: day.id, now: later)
        try world.plans.setWeekday(5, ofDay: day.id, now: later)
        try world.plans.setOverrides(ofItem: item.id, repMin: 3, repMax: 5, restSeconds: 300, stepKg: 10, now: later)
        try world.plans.setPlannedSets(6, ofItem: item.id, now: later)
        try world.plans.moveItems(inDay: day.id, fromOffsets: IndexSet(integer: 0), toOffset: 3, now: later)
        try world.plans.deleteItem(day.orderedItems[1].id, now: later)
        try world.plans.renamePlan(SeedData.PlanID.examplePlan, to: "New name", now: later)
        #expect(try world.workouts.history() == history)

        // Deleting a workout day, even one with an open workout, deletes no workout.
        try world.plans.deleteDay(SeedData.PlanID.lowerA, now: later)
        try world.plans.deleteDay(SeedData.PlanID.upperB, now: later)
        #expect(try world.workouts.history() == history)
        #expect(try world.workouts.openWorkout() == open)
        #expect(try world.store.saved.workoutRecords(status: .done) == history)

        // Deleting the whole plan deletes no workout either.
        try world.plans.deletePlan(SeedData.PlanID.examplePlan, now: later)
        world.workouts.changes.invalidateAll()
        #expect(try world.workouts.history() == history)
        #expect(try world.workouts.openWorkout() == open)
        let counts = try world.store.savedCounts()
        #expect(counts["Workout"] == 3)
        #expect(counts["WorkoutSet"] == (history + [open]).flatMap(\.exercises).flatMap(\.sets).count)
        #expect(counts["PlanDay"] == 0)

        // The past workout still knows its name and colour, and can still be repeated.
        #expect(lower.name == "Lower A")
        try world.workouts.discard(open.id, now: later)
        let repeated = try world.workouts.repeatWorkout(past: lower.id, now: later.addingTimeInterval(60), idGenerator: ids.next)
        #expect(repeated.name == "Lower A")
        #expect(repeated.exercises.map(\.exerciseID) == lower.orderedExercises.map(\.exerciseID))
    }

    @Test("Plan changes move the plans counter")
    func plansCounter() throws {
        let world = try StoreWorld()
        let before = world.plans.changes.plans

        try world.plans.renameDay(SeedData.PlanID.upperA, to: "Push", now: now)
        #expect(world.plans.changes.plans == before + 1)
        // Nothing changed, nothing counted.
        try world.plans.renameDay(SeedData.PlanID.upperA, to: "Push", now: now.addingTimeInterval(1))
        #expect(world.plans.changes.plans == before + 1)
    }
}
