import Foundation
import Testing
@testable import LiftCore

private typealias ExampleChoice = SeedData.ExampleChoice

/// The plans of a store, changed as `SeedStore.setUpPlan` changes them.
private struct Shelf {
    var plans: [PlanRecord] = []
    var workouts: [WorkoutRecord] = []

    @discardableResult
    mutating func choose(_ choice: ExampleChoice?, firstWeekday: Int = 1) -> SeedData.ExampleSetupChange {
        let change = SeedData.exampleSetup(
            choosing: choice, firstWeekday: firstWeekday, plans: plans, hasWorkouts: !workouts.isEmpty,
            ownPlanName: "My plan", ownPlanID: Fixed.uuid(900), now: Fixed.now
        )
        plans.removeAll { change.removedPlanIDs.contains($0.id) }
        for plan in change.upserts {
            if let index = plans.firstIndex(where: { $0.id == plan.id }) {
                plans[index] = plan
            } else {
                plans.append(plan)
            }
        }
        return change
    }

    var active: [UUID] { plans.filter(\.isActive).map(\.id) }

    /// A finished workout of the first day of `plan`.
    mutating func train(_ plan: PlanRecord) {
        let day = plan.orderedDays.first
        workouts.append(WorkoutRecord(
            id: Fixed.uuid(800 + workouts.count), planDayID: day?.id, name: day?.name ?? "", colorHex: "",
            startedAt: Fixed.now, endedAt: Fixed.time(1800), status: .done, updatedAt: Fixed.time(1800)
        ))
    }

    var contents: BackupContents { BackupContents(plans: plans, workouts: workouts) }
}

private func id(_ choice: ExampleChoice) -> UUID { SeedData.examplePlanID(for: choice) }

private func own(days: Bool = true, active: Bool = true) -> PlanRecord {
    var plan = SeedData.emptyPlan(id: Fixed.uuid(1), name: "Mine", isActive: active, updatedAt: Fixed.time(-5))
    if days {
        plan.days = [SeedData.newPlanDay(id: Fixed.uuid(2), name: "Day", after: [], updatedAt: Fixed.time(-5))]
    }
    return plan
}

@Suite("Seed: setting up a plan")
struct SeedExampleSetupTests {
    @Test("the first choice adds that plan, active, and choosing it again changes nothing", arguments: ExampleChoice.allCases)
    func twice(_ choice: SeedData.ExampleChoice) {
        var shelf = Shelf()
        shelf.choose(choice, firstWeekday: 2)
        #expect(shelf.plans == [SeedData.examplePlan(for: choice, firstWeekday: 2)])
        #expect(shelf.choose(choice, firstWeekday: 2).isEmpty)
    }

    @Test("a changed choice replaces the untouched example", arguments: ExampleChoice.allCases, ExampleChoice.allCases)
    func changed(_ first: SeedData.ExampleChoice, _ second: SeedData.ExampleChoice) {
        var shelf = Shelf()
        shelf.choose(first)
        shelf.choose(second)
        #expect(shelf.plans == [SeedData.examplePlan(for: second, firstWeekday: 1)])
    }

    @Test("another week start moves the untouched example's days, under the same identifiers")
    func weekStart() {
        var shelf = Shelf()
        shelf.choose(.whenSkipped, firstWeekday: 1)
        shelf.choose(.whenSkipped, firstWeekday: 2)
        #expect(shelf.plans == [SeedData.examplePlan(for: .whenSkipped, firstWeekday: 2)])
    }

    @Test("build my own takes the example's place, and the example can take it back")
    func ownAndBack() {
        var shelf = Shelf()
        shelf.choose(.whenSkipped)
        shelf.choose(nil)
        #expect(shelf.plans.map(\.name) == ["My plan"])
        #expect(shelf.plans.first?.days.isEmpty == true)
        #expect(shelf.choose(nil).isEmpty)

        shelf.choose(.original)
        #expect(Set(shelf.plans.map(\.id)) == [Fixed.uuid(900), id(.original)])
        #expect(shelf.active == [id(.original)])

        shelf.choose(nil)
        #expect(shelf.plans.map(\.id) == [Fixed.uuid(900)])
        #expect(shelf.active == [Fixed.uuid(900)])
    }

    @Test("a plan of the user's own is left as it is", arguments: [ExampleChoice.whenSkipped, nil])
    func ownPlanStays(_ choice: SeedData.ExampleChoice?) {
        var shelf = Shelf(plans: [own()])
        #expect(shelf.choose(choice).isEmpty)
    }

    @Test("an own plan that is not in use survives a changed choice")
    func inactiveOwnPlanStays() {
        let mine = own(active: false)
        var shelf = Shelf(plans: [mine])
        shelf.choose(.whenSkipped)
        shelf.choose(.original)
        #expect(shelf.plans.first == mine)
        #expect(shelf.plans.count == 2)
        #expect(shelf.active == [id(.original)])
    }

    @Test("an edited example is the user's own: never removed, never overwritten")
    func editedStays() throws {
        let edits: [(inout PlanRecord) -> Void] = [
            { $0.name = "Renamed" },
            { $0.days[0].name = "Push" },
            { $0.days[0].weekday = 7 },
            { $0.days[0].items[0].plannedSets = 3 },
            { $0.days[0].items.removeLast() },
            { $0.days.removeLast() },
            { $0.blockLengthWeeks = 6 },
        ]
        for edit in edits {
            var plan = SeedData.examplePlan(for: .whenSkipped, firstWeekday: 1)
            edit(&plan)
            #expect(!SeedData.isUntouchedExample(plan))

            var active = Shelf(plans: [plan])
            #expect(active.choose(.original).isEmpty)
            #expect(active.choose(nil).isEmpty)

            plan.isActive = false
            var aside = Shelf(plans: [plan])
            aside.choose(.original)
            aside.choose(.whenSkipped)
            let kept = try #require(aside.plans.first { $0.id == plan.id })
            #expect(kept.days == plan.days && kept.name == plan.name)
            #expect(aside.active == [plan.id])
        }
    }

    @Test("once something is logged, nothing is removed or switched")
    func logged() {
        var shelf = Shelf()
        shelf.choose(.original)
        shelf.train(shelf.plans[0])
        #expect(shelf.choose(.whenSkipped).isEmpty)
        #expect(shelf.choose(nil).isEmpty)
        #expect(shelf.choose(.original, firstWeekday: 2).isEmpty)
    }

    @Test("with workouts and no plan in use, the chosen plan is added and nothing goes")
    func loggedWithoutActivePlan() {
        var old = SeedData.examplePlan()
        old.isActive = false
        var shelf = Shelf(plans: [old])
        shelf.train(old)
        shelf.choose(.whenSkipped)
        #expect(shelf.plans.first == old)
        #expect(shelf.active == [id(.whenSkipped)])
    }

    // MARK: Restored backups

    private func merged(_ store: Shelf, _ backup: Shelf) -> Shelf {
        let result = MergePlan.make(incoming: backup.contents, existing: store.contents).applying(to: store.contents)
        return Shelf(plans: result.plans, workouts: result.workouts)
    }

    @Test("restoring over a fresh set-up never doubles a plan, and the trained one stays in use",
          arguments: ExampleChoice.allCases, ExampleChoice.allCases)
    func restored(_ picked: SeedData.ExampleChoice, _ backedUp: SeedData.ExampleChoice) {
        var backup = Shelf()
        backup.choose(backedUp)
        backup.train(backup.plans[0])
        var fresh = Shelf()
        fresh.choose(picked)

        var after = merged(fresh, backup)
        #expect(Set(after.plans.map(\.id)) == [id(picked), id(backedUp)])
        #expect(after.plans.count == (picked == backedUp ? 1 : 2))
        #expect(after.plans.flatMap(\.days).count == Set(after.plans.flatMap(\.days).map(\.id)).count)
        #expect(after.active == [id(backedUp)])
        #expect(after.choose(.whenSkipped).isEmpty)
        #expect(after.choose(nil).isEmpty)
        #expect(merged(after, backup).contents.canonicalized() == after.contents.canonicalized())
    }

    @Test("a set-up after a restore keeps what was restored", arguments: ExampleChoice.allCases)
    func setUpAfterRestore(_ choice: SeedData.ExampleChoice) {
        var shelf = Shelf(plans: [own()])
        shelf.train(shelf.plans[0])
        let before = shelf.contents
        #expect(shelf.choose(choice).isEmpty)
        #expect(shelf.contents == before)
    }
}
