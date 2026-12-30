import Foundation
import LiftCore
import LiftData
import SwiftData
import Testing

/// ``BodyStore``: weight and waist, the goal, and the series the charts draw.
@MainActor
@Suite("Stores: body")
struct StoresBodyTests {
    let now = Sample.time(1_000)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 1
        return calendar
    }

    @Test("Logging weight and waist stores the values as entered")
    func log() throws {
        let world = try StoreWorld(seeded: false)
        let before = world.body.changes.body

        let weight = try world.body.logWeight(82.4, now: now, id: Sample.id(1))
        #expect(weight == BodyMeasurementRecord(id: Sample.id(1), date: now, kind: .weight, value: 82.4, updatedAt: now))

        let rough = try world.body.logWeight(83, date: Sample.time(-86_400), isApproximate: true, note: "Gym scale", now: now.addingTimeInterval(1), id: Sample.id(2))
        #expect(rough == BodyMeasurementRecord(
            id: Sample.id(2), date: Sample.time(-86_400), kind: .weight, value: 83, isApproximate: true, note: "Gym scale",
            updatedAt: now.addingTimeInterval(1)
        ))

        let waist = try world.body.logWaist(88.5, date: Sample.time(-3_600), now: now.addingTimeInterval(2), id: Sample.id(3))
        #expect(waist.kind == .waist)
        #expect(waist.value == 88.5)

        // Oldest first, and by kind.
        #expect(try world.body.measurements() == [rough, waist, weight])
        #expect(try world.body.measurements(kind: .weight) == [rough, weight])
        #expect(try world.body.measurements(kind: .waist) == [waist])
        #expect(try world.body.waistSeries() == [waist])
        #expect(try world.body.measurement(id: waist.id) == waist)
        #expect(try world.body.measurement(id: Sample.id(9)) == nil)
        #expect(try world.store.saved.bodyMeasurementRecords() == [rough, waist, weight])
        #expect(world.body.changes.body == before + 3)
    }

    @Test("A value that is not a positive number is refused and nothing is stored")
    func validation() throws {
        let world = try StoreWorld(seeded: false)

        for value in [0, -80, Double.nan, Double.infinity] {
            #expect(throws: StoreError.invalidValue(field: "value")) {
                try world.body.logWeight(value, now: now)
            }
            #expect(throws: StoreError.invalidValue(field: "value")) {
                try world.body.logWaist(value, now: now)
            }
        }
        #expect(try world.body.measurements().isEmpty)
        #expect(try world.store.savedCounts()["BodyMeasurement"] == 0)
    }

    @Test("Editing and deleting a measurement")
    func updateAndDelete() throws {
        let world = try StoreWorld(seeded: false)
        let weight = try world.body.logWeight(82.4, now: now, id: Sample.id(1))

        let edited = try world.body.update(weight.id, now: now.addingTimeInterval(10)) { measurement in
            measurement.value = 82.1
            measurement.date = Sample.time(500)
            measurement.isApproximate = true
            measurement.note = "after breakfast"
            // Not editable here:
            measurement.kind = .waist
            measurement.id = Sample.id(5)
        }
        #expect(edited == BodyMeasurementRecord(
            id: Sample.id(1), date: Sample.time(500), kind: .weight, value: 82.1, isApproximate: true, note: "after breakfast",
            updatedAt: now.addingTimeInterval(10)
        ))
        #expect(try world.store.saved.record(BodyMeasurement.self, uuid: weight.id) == edited)

        // Nothing changed, nothing written; a bad value changes nothing.
        #expect(try world.body.update(weight.id, now: now.addingTimeInterval(20)) { $0.value = 82.1 } == edited)
        #expect(throws: StoreError.invalidValue(field: "value")) {
            try world.body.update(weight.id, now: now.addingTimeInterval(30)) { $0.value = 0 }
        }
        #expect(try world.body.measurement(id: weight.id) == edited)
        #expect(throws: StoreError.notFound(.bodyMeasurement, Sample.id(9))) {
            try world.body.update(Sample.id(9), now: now) { $0.value = 80 }
        }

        try world.body.delete(weight.id, now: now.addingTimeInterval(40))
        #expect(try world.body.measurements().isEmpty)
        #expect(try world.store.savedCounts()["BodyMeasurement"] == 0)
        #expect(throws: StoreError.notFound(.bodyMeasurement, weight.id)) {
            try world.body.delete(weight.id, now: now)
        }
    }

    @Test("The goal: nothing until it is set, then one record that is edited in place")
    func goal() throws {
        let world = try StoreWorld(seeded: false)
        #expect(try world.body.goal() == nil)

        let created = try world.body.setGoal(now: now) { goal in
            goal.startWeightKg = 84
            goal.startDate = Sample.time(0)
            goal.targetMinKg = 78
            goal.targetMaxKg = 80
        }
        #expect(created.startWeightKg == 84)
        #expect(created.targetMinKg == 78)
        #expect(created.targetMaxKg == 80)
        // What was not set is unknown, not a default.
        #expect(created.targetDate == nil)
        #expect(created.dailyProteinGrams == nil)
        #expect(created.dailyCalories == nil)
        #expect(created.dailySteps == nil)
        #expect(created.weeklyCardioMinutes == nil)
        #expect(created.updatedAt == now)
        #expect(try world.body.goal() == created)

        let edited = try world.body.setGoal(now: now.addingTimeInterval(60)) { goal in
            goal.targetDate = Sample.time(90 * 86_400)
            goal.dailyProteinGrams = 160
            goal.dailySteps = 8_000
            goal.targetMinKg = nil
        }
        #expect(edited.id == created.id)
        #expect(edited.targetDate == Sample.time(90 * 86_400))
        #expect(edited.dailyProteinGrams == 160)
        #expect(edited.dailySteps == 8_000)
        #expect(edited.targetMinKg == nil)
        #expect(edited.targetMaxKg == 80)
        #expect(edited.updatedAt == now.addingTimeInterval(60))
        #expect(try world.store.saved.goalRecords() == [edited])

        // Nothing changed, nothing written.
        #expect(try world.body.setGoal(now: now.addingTimeInterval(120)) { _ in } == edited)
        #expect(try world.store.savedCounts()["Goal"] == 1)
    }

    @Test("With goals from two devices the one changed last is the goal")
    func newestGoalWins() throws {
        let world = try StoreWorld(seeded: false)
        var older = Sample.bareGoal
        older.updatedAt = Sample.time(10)
        older.targetMaxKg = 90
        var newer = Sample.fullGoal
        newer.updatedAt = Sample.time(20)
        try world.store.records.upsert(older, save: false)
        try world.store.records.upsert(newer, save: true)

        #expect(try world.body.goal() == newer)
        let edited = try world.body.setGoal(now: now) { $0.dailySteps = 9_999 }
        #expect(edited.id == newer.id)
    }

    @Test("The chart series and the summaries are LiftCore's Trend over the stored measurements")
    func series() throws {
        let world = try StoreWorld(seeded: false)
        let today = Sample.time(20 * 86_400)
        // Three weeks of weigh-ins, most days, two on one day, one approximate.
        for day in 0..<20 where day % 5 != 4 {
            try world.body.logWeight(
                84 - Double(day) * 0.1,
                date: Sample.time(Double(day) * 86_400),
                isApproximate: day == 7,
                now: Sample.time(Double(day) * 86_400),
                id: Sample.id(100 + day)
            )
        }
        try world.body.logWeight(83.0, date: Sample.time(3 * 86_400 + 3_600), now: now, id: Sample.id(200))
        try world.body.logWaist(90, date: Sample.time(86_400), now: now, id: Sample.id(300))
        try world.body.logWaist(89, date: Sample.time(15 * 86_400), now: now, id: Sample.id(301))
        let goal = try world.body.setGoal(now: now) { goal in
            goal.startWeightKg = 84
            goal.startDate = Sample.time(0)
            goal.targetMinKg = 79
            goal.targetMaxKg = 80
            goal.targetDate = Sample.time(80 * 86_400)
        }
        let stored = try world.store.saved.bodyMeasurementRecords()
        #expect(stored.count == 19)

        let daily = try world.body.dailyWeights(calendar: calendar)
        #expect(daily == Trend.dailyWeights(stored, calendar: calendar))
        #expect(daily.count == 16)

        let points = try world.body.weightSeries(now: today, calendar: calendar)
        #expect(points == Trend.rollingAverages(stored, now: today, calendar: calendar))
        #expect(!points.isEmpty)

        let summary = try world.body.weightSummary(now: today, calendar: calendar)
        #expect(summary == Trend.weightSummary(measurements: stored, goal: goal, now: today, calendar: calendar))

        let waist = try world.body.waistSummary(now: today, calendar: calendar)
        #expect(waist == Trend.waistSummary(measurements: stored, now: today, calendar: calendar))
        #expect(waist.latestCm == 89)
        #expect(waist.changeCm == -1)
    }

    @Test("Without measurements the series are empty and nothing is invented")
    func emptySeries() throws {
        let world = try StoreWorld(seeded: false)

        #expect(try world.body.dailyWeights(calendar: calendar).isEmpty)
        #expect(try world.body.weightSeries(now: now, calendar: calendar).isEmpty)
        #expect(try world.body.waistSeries().isEmpty)
        #expect(try world.body.weightSummary(now: now, calendar: calendar) == Trend.weightSummary(measurements: [], goal: nil, now: now, calendar: calendar))
        #expect(try world.body.waistSummary(now: now, calendar: calendar).latest == nil)
    }
}
