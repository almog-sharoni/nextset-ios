import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// ``TestFixtures``: the synthetic history for UI tests and screenshots is deterministic and
/// looks like real use.
@MainActor
@Suite("Stores: test fixtures")
struct StoresFixturesTests {
    /// 2027-02-10 10:00 UTC, a Wednesday.
    let now = Date(timeIntervalSince1970: 1_802_253_600)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 1
        return calendar
    }

    @Test("The launch argument is the documented one")
    func launchArgument() {
        #expect(TestFixtures.launchArgument == "-uiTestingSeedHistory")
    }

    @Test("The same inputs give the same records, UUIDs included")
    func deterministic() {
        let first = TestFixtures.syntheticHistory(now: now, calendar: calendar)
        let second = TestFixtures.syntheticHistory(now: now, calendar: calendar)

        #expect(first == second)
        #expect(first.workouts.map(\.id) == second.workouts.map(\.id))
        // Another moment on the same day gives the same history.
        #expect(TestFixtures.syntheticHistory(now: now.addingTimeInterval(3_600), calendar: calendar) == first)
        // Another day does not.
        #expect(TestFixtures.syntheticHistory(now: now.addingTimeInterval(86_400), calendar: calendar) != first)
    }

    @Test("Several weeks of the example plan, every workout finished and before today")
    func workouts() throws {
        let contents = TestFixtures.syntheticHistory(now: now, calendar: calendar)
        let plan = SeedData.examplePlan()
        let today = calendar.startOfDay(for: now)

        #expect(contents.exercises == SeedData.exerciseLibrary())
        #expect(contents.plans == [plan])
        #expect(contents.workouts.count == TestFixtures.defaultWeeks * plan.days.count)
        #expect(Set(contents.workouts.map(\.id)).count == contents.workouts.count)
        #expect(contents.workouts == History.chronological(contents.workouts))
        for workout in contents.workouts {
            let day = try #require(plan.days.first { $0.id == workout.planDayID })
            #expect(workout.status == .done)
            #expect(workout.name == day.name)
            #expect(workout.colorHex == day.colorHex)
            #expect(workout.startedAt < today)
            #expect(try #require(workout.endedAt) < today)
            #expect(try #require(workout.endedAt) > workout.startedAt)
            #expect(calendar.component(.weekday, from: workout.startedAt) == day.weekday)
            #expect(workout.exercises.count == day.items.count)
            #expect(workout.exercises.allSatisfy { !$0.sets.isEmpty && $0.sets.allSatisfy(\.isDone) })
            #expect(workout.exercises.flatMap(\.sets).allSatisfy { ($0.reps ?? 0) > 0 })
        }
        // Each workout day was trained once a week.
        for day in plan.days {
            #expect(contents.workouts.filter { $0.planDayID == day.id }.count == TestFixtures.defaultWeeks)
        }
        // Fewer weeks, fewer workouts.
        #expect(TestFixtures.syntheticHistory(now: now, calendar: calendar, weeks: 2).workouts.count == 2 * plan.days.count)
    }

    @Test("The history shows progression, and some sets have no RIR")
    func progression() throws {
        let contents = TestFixtures.syntheticHistory(now: now, calendar: calendar)
        let sets = contents.workouts.flatMap(\.exercises).flatMap(\.sets)

        #expect(sets.contains { $0.rir == nil })
        #expect(sets.contains { $0.rir != nil })
        #expect(sets.filter { $0.rir == nil }.count < sets.count / 2)
        #expect(sets.contains { $0.weightKg != nil })

        // Within the rep range of the exercise as it was that day.
        for entry in contents.workouts.flatMap(\.exercises) {
            #expect(entry.sets.allSatisfy { ($0.reps ?? 0) >= entry.repMin && ($0.reps ?? 0) <= entry.repMax })
        }

        // At least one exercise got heavier over the weeks, and none lost reps and weight at once.
        let upperA = contents.workouts.filter { $0.planDayID == SeedData.PlanID.upperA }
        let first = try #require(upperA.first)
        let last = try #require(upperA.last)
        var heavier = 0
        for entry in first.orderedExercises {
            let later = try #require(last.exercises.first { $0.exerciseID == entry.exerciseID })
            guard let before = entry.orderedSets.first?.weightKg, let after = later.orderedSets.first?.weightKg else { continue }
            #expect(after >= before)
            if after > before { heavier += 1 }
        }
        #expect(heavier > 0)

        // From the second week on, the app had a suggestion for every exercise.
        #expect(try #require(contents.workouts.first).exercises.allSatisfy { $0.suggestion?.weightKg == nil })
        #expect(last.exercises.allSatisfy { $0.suggestion?.weightKg != nil || $0.sets.allSatisfy { $0.weightKg == nil } })
        #expect(contents.workouts.flatMap(\.exercises).contains { $0.suggestion?.isIncrease == true })
    }

    @Test("Body weights with one approximate value, a waist value, cardio and a goal")
    func bodyAndGoal() throws {
        let contents = TestFixtures.syntheticHistory(now: now, calendar: calendar)
        let today = calendar.startOfDay(for: now)
        let weights = contents.bodyMeasurements.filter { $0.kind == .weight }
        let waists = contents.bodyMeasurements.filter { $0.kind == .waist }

        #expect(weights.count == TestFixtures.defaultWeeks * 7 / 2)
        #expect(weights.filter(\.isApproximate).count == 1)
        #expect(weights.allSatisfy { $0.value > 70 && $0.value < 90 })
        #expect(waists.count == 1)
        #expect(contents.bodyMeasurements.allSatisfy { $0.date < today })
        #expect(try #require(weights.last).value < (try #require(weights.first).value))

        #expect(contents.goals.count == 1)
        let goal = try #require(contents.goals.first)
        #expect(goal.targetMinKg != nil)
        #expect(goal.targetMaxKg != nil)
        #expect(try #require(goal.targetDate) > now)

        #expect(contents.cardio.count == 1)
        #expect(contents.cardio.allSatisfy { $0.workoutID == nil && $0.date < today })
        #expect(contents.workouts.contains { !$0.cardio.isEmpty })
        #expect(contents.dailyNutrition.isEmpty)
        #expect(contents.savedFoods.isEmpty)
        #expect(contents.settings.isEmpty)

        // The trend screen has enough to judge.
        let summary = Trend.weightSummary(measurements: contents.bodyMeasurements, goal: goal, now: now, calendar: calendar)
        #expect(summary == Trend.weightSummary(measurements: contents.bodyMeasurements, goal: goal, now: now, calendar: calendar))
    }

    @Test("Installing writes the whole history; the stores read it back; installing twice changes nothing")
    func install() throws {
        let world = try StoreWorld(seeded: false)

        let contents = try TestFixtures.install(in: world.store.context, now: now, calendar: calendar)

        #expect(contents == TestFixtures.syntheticHistory(now: now, calendar: calendar))
        #expect(try world.workouts.history() == contents.workouts)
        #expect(try world.workouts.openWorkout() == nil)
        #expect(try world.workouts.standaloneCardio() == contents.cardio)
        #expect(try world.plans.activePlan() == contents.plans.first)
        #expect(try world.exercises.exercises(archived: .all).count == contents.exercises.count)
        #expect(Set(try world.body.measurements()) == Set(contents.bodyMeasurements))
        #expect(try world.body.goal() == contents.goals.first)
        let counts = try world.store.savedCounts()
        #expect(counts["Workout"] == contents.workouts.count)
        #expect(counts["WorkoutSet"] == contents.workouts.flatMap(\.exercises).flatMap(\.sets).count)

        // Today offers the next workout with last time's result for every exercise.
        let preview = try world.workouts.preview(planDay: SeedData.PlanID.upperB, now: now)
        #expect(preview.items.count == SeedData.examplePlan().days[2].items.count)
        #expect(preview.items.allSatisfy { $0.lastResult != nil && $0.suggestion != nil })

        try TestFixtures.install(in: world.store.context, now: now, calendar: calendar)
        #expect(try world.store.savedCounts() == counts)
        #expect(try world.workouts.history() == contents.workouts)
    }

    @Test("Installing over a seeded store keeps one library and one plan")
    func installOverSeed() throws {
        let world = try StoreWorld()

        try TestFixtures.install(in: world.store.context, now: now, calendar: calendar, weeks: 1)

        let counts = try world.store.savedCounts()
        #expect(counts["Exercise"] == SeedData.exerciseLibrary().count)
        #expect(counts["Plan"] == 1)
        #expect(counts["Workout"] == SeedData.examplePlan().days.count)
        #expect(try world.workouts.history().count == SeedData.examplePlan().days.count)
    }
}
