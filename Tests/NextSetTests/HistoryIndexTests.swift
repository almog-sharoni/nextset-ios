import Foundation
import LiftCore
import Testing
@testable import NextSet

private struct HistorySplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

private func uuid(_ number: Int) -> UUID {
    Sample.id(number)
}

private let base = Date(timeIntervalSince1970: 1_700_000_000)

/// A random history: workouts in random order, some open, sets with blank weights or reps, exercises
/// that are missing from the load-type table, workouts that start at the same moment.
private func randomHistory(seed: UInt64, count: Int) -> ([WorkoutRecord], [UUID: LoadType]) {
    var rng = HistorySplitMix(state: seed)
    let exercises = (1...6).map { uuid($0) }
    var loadTypes: [UUID: LoadType] = [:]
    loadTypes[exercises[0]] = .total
    loadTypes[exercises[1]] = .perHand
    loadTypes[exercises[2]] = .assistance
    loadTypes[exercises[3]] = .platesOnly
    // exercises[4], [5] missing from the table on purpose
    var next = 100
    func id() -> UUID { next += 1; return uuid(next) }
    var workouts: [WorkoutRecord] = []
    var start = base
    for index in 0..<count {
        // Sometimes the same start as the previous workout.
        if index == 0 || Int.random(in: 0..<10, using: &rng) != 0 {
            start = start.addingTimeInterval(Double(Int.random(in: 1...4, using: &rng)) * 86_400)
        }
        var entries: [WorkoutExerciseRecord] = []
        let entryCount = Int.random(in: 0...4, using: &rng)
        for order in 0..<entryCount {
            let exercise = exercises[Int.random(in: 0..<exercises.count, using: &rng)]
            var sets: [SetRecord] = []
            for setOrder in 0..<Int.random(in: 0...4, using: &rng) {
                let type: SetType = [.warmup, .working, .working, .working, .drop, .failure][Int.random(in: 0..<6, using: &rng)]
                let weight: Double? = Int.random(in: 0..<8, using: &rng) == 0 ? nil : Double(Int.random(in: 0...8, using: &rng)) * 2.5 + 20
                let reps: Int? = Int.random(in: 0..<8, using: &rng) == 0 ? nil : Int.random(in: 0...18, using: &rng)
                let done: Date? = Int.random(in: 0..<10, using: &rng) == 0 ? nil : start
                sets.append(SetRecord(id: id(), order: setOrder, type: type, weightKg: weight, reps: reps, rir: nil, completedAt: done, updatedAt: start))
            }
            entries.append(WorkoutExerciseRecord(id: id(), exerciseID: exercise, order: order, plannedSets: 3, repMin: 8, repMax: 12, restSeconds: 90, stepKg: 2.5, isFromPlan: true, sets: sets, updatedAt: start))
        }
        let status: WorkoutStatus = Int.random(in: 0..<25, using: &rng) == 0 ? .open : .done
        workouts.append(WorkoutRecord(id: id(), name: "W\(index)", colorHex: "#C8202F", startedAt: start, endedAt: start.addingTimeInterval(3000), status: status, exercises: entries, updatedAt: start))
    }
    workouts.shuffle(using: &rng)
    return (workouts, loadTypes)
}

/// The index of the History tab (`HistoryIndex`, `HistoryMonth`): pure logic, no store.
@Suite("History index")
struct HistoryIndexTests {
    @Test("The record count of every workout is what LiftCore finds for that workout")
    func recordCountsAgreeWithLiftCore() {
        var total = 0
        for seed in UInt64(1)...40 {
            let (history, loadTypes) = randomHistory(seed: seed, count: 60)
            let counts = HistoryIndex.recordCounts(history: history, loadTypes: loadTypes)
            for workout in history where workout.isDone {
                let expected = PersonalRecords.newRecords(in: workout, history: history, loadTypes: loadTypes).count
                #expect((counts[workout.id] ?? 0) == expected, "seed \(seed) workout \(workout.name)")
                total += expected
            }
            for workout in history where !workout.isDone {
                #expect(counts[workout.id] == nil)
            }
        }
        #expect(total > 500)
    }

    @Test("The volume is LiftCore's, and blank (not 0) when no set has one")
    func volumeAgreesWithLiftCoreAndIsBlankWithoutWeights() {
        for seed in UInt64(1)...20 {
            let (history, loadTypes) = randomHistory(seed: seed, count: 40)
            for workout in history {
                let mine = HistoryIndex.volume(of: workout, loadTypes: loadTypes)
                let core = Volume.volume(of: workout, loadTypes: loadTypes)
                if let mine { #expect(abs(mine - core) < 0.0001) } else { #expect(core == 0) }
            }
        }
        let bare = WorkoutRecord(name: "Bare", colorHex: "", startedAt: base, status: .done, exercises: [
            WorkoutExerciseRecord(exerciseID: uuid(1), order: 0, plannedSets: 1, repMin: 8, repMax: 12, restSeconds: 60, stepKg: 2.5, isFromPlan: false, sets: [
                SetRecord(order: 0, weightKg: nil, reps: 12, completedAt: base, updatedAt: base)
            ], updatedAt: base)
        ], updatedAt: base)
        #expect(HistoryIndex.volume(of: bare, loadTypes: [:]) == nil)
    }

    @Test("Months: length, neighbours, distance, limits")
    func monthArithmetic() {
        let march = HistoryMonth(containing: DayKey(year: 2026, month: 3, day: 15)!)
        #expect(march.year == 2026 && march.month == 3)
        #expect(march.dayCount == 31)
        #expect(march.next.month == 4 && march.next.dayCount == 30)
        #expect(march.previous.month == 2 && march.previous.dayCount == 28)
        #expect(march.adding(months: 10).year == 2027 && march.adding(months: 10).month == 1)
        #expect(march.adding(months: -3).year == 2025 && march.adding(months: -3).month == 12)
        #expect(march.adding(months: -27).year == 2023 && march.adding(months: -27).month == 12)
        #expect(march.months(to: march.adding(months: -27)) == -27)
        #expect(HistoryMonth(containing: DayKey(year: 2024, month: 2, day: 1)!).dayCount == 29)
        #expect(march.lastDay == DayKey(year: 2026, month: 3, day: 31)!)
        #expect(march.contains(DayKey(year: 2026, month: 3, day: 1)!))
        #expect(!march.contains(DayKey(year: 2026, month: 4, day: 1)!))
        #expect(march < march.next)
        let first = HistoryMonth(containing: DayKey(year: 1, month: 1, day: 5)!)
        #expect(first.previous == first)
        let last = HistoryMonth(containing: DayKey(year: 9999, month: 12, day: 5)!)
        #expect(last.next == last)
        #expect(last.dayCount == 0 || last.dayCount == 31)
    }

    @Test("The month grid starts every row on the first weekday, for every first weekday")
    func monthGrid() {
        // March 2026 starts on a Sunday.
        let march = HistoryMonth(containing: DayKey(year: 2026, month: 3, day: 15)!)
        let sunday = march.weeks(firstWeekday: 1)
        #expect(sunday.count == 5)
        #expect(sunday.allSatisfy { $0.count == 7 })
        #expect(sunday[0][0] == DayKey(year: 2026, month: 3, day: 1)!)
        #expect(sunday[4][2] == DayKey(year: 2026, month: 3, day: 31)!)
        #expect(sunday[4][3] == nil)
        let monday = march.weeks(firstWeekday: 2)
        #expect(monday.count == 6)
        #expect(monday[0][6] == DayKey(year: 2026, month: 3, day: 1)!)
        #expect(monday[0][0] == nil)
        #expect(monday[1][0] == DayKey(year: 2026, month: 3, day: 2)!)
        let saturday = march.weeks(firstWeekday: 7)
        #expect(saturday[0][0] == nil && saturday[0][1] == DayKey(year: 2026, month: 3, day: 1)!)
        #expect(march.weeks(firstWeekday: 0) == sunday)
        for first in 1...7 {
            for offset in -30...30 {
                let month = march.adding(months: offset)
                let weeks = month.weeks(firstWeekday: first)
                let days = weeks.flatMap { $0 }.compactMap { $0 }
                #expect(days == month.days)
                for row in weeks {
                    #expect(row.count == 7)
                    for (column, day) in row.enumerated() {
                        if let day { #expect((day.weekday - first + 7) % 7 == column) }
                    }
                    #expect(row.contains { $0 != nil })
                }
            }
        }
    }

    @Test("The index groups by month (newest first) and by the day a workout started on")
    func indexGroupsByMonthAndDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Jerusalem")!
        func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
        }
        func workout(_ n: Int, _ start: Date, hours: Double = 1, status: WorkoutStatus = .done) -> WorkoutRecord {
            WorkoutRecord(id: uuid(n), name: "W\(n)", colorHex: "#1550C0", startedAt: start, endedAt: start.addingTimeInterval(hours * 3600), status: status, updatedAt: start)
        }
        let late = workout(1, at(2026, 2, 28, 23, 30), hours: 1.5)        // ends on 1 March
        let march1 = workout(2, at(2026, 3, 1, 18))
        let march1b = workout(3, at(2026, 3, 1, 7))
        let march14 = workout(4, at(2026, 3, 14, 18))
        let open = workout(5, at(2026, 3, 15, 9), status: .open)
        let walk = CardioRecord(id: uuid(10), date: at(2026, 3, 12, 20), type: CardioType.walk, minutes: 40, updatedAt: base)
        let inside = CardioRecord(id: uuid(11), workoutID: uuid(4), date: at(2026, 3, 14, 19), type: CardioType.bike, updatedAt: base)
        let index = HistoryIndex.build(history: [march14, open, late, march1, march1b], cardio: [inside, walk], loadTypes: [:], calendar: calendar)

        #expect(index.sections.map { $0.month.month } == [3, 2])
        #expect(index.sections[0].items.map(\.id) == [uuid(4), uuid(10), uuid(2), uuid(3)])
        #expect(index.sections[1].items.map(\.id) == [uuid(1)])
        #expect(index.sections.flatMap(\.items).count == 5)
        #expect(index.firstMonth?.month == 2 && index.lastMonth?.month == 3)
        let feb28 = DayKey(year: 2026, month: 2, day: 28)!
        let mar1 = DayKey(year: 2026, month: 3, day: 1)!
        #expect(index.day(feb28)?.workouts.map(\.id) == [uuid(1)])
        #expect(index.day(mar1)?.workouts.map(\.id) == [uuid(3), uuid(2)])
        #expect(index.day(DayKey(year: 2026, month: 3, day: 12)!)?.cardio.map(\.id) == [uuid(10)])
        #expect(index.day(DayKey(year: 2026, month: 3, day: 12)!)?.workouts.isEmpty == true)
        #expect(index.day(DayKey(year: 2026, month: 3, day: 15)!) == nil)
        #expect(index.day(DayKey(year: 2026, month: 3, day: 14)!)?.cardio.isEmpty == true)
        #expect(index.day(DayKey(year: 2026, month: 3, day: 14)!)?.workouts.first?.cardioCount == 0)
        #expect(index.day(mar1)?.items.map(\.id) == [uuid(3), uuid(2)])
        #expect(index.sections[0].items.first.map { item -> Bool in
            if case .workout(let s) = item { return s.volumeKg == nil && s.setCount == 0 && s.duration == 3600 && s.recordCount == 0 }
            return false
        } == true)
        #expect(HistoryIndex.build(history: [open], cardio: [inside], loadTypes: [:], calendar: calendar).isEmpty)
        #expect(HistoryIndex.empty.isEmpty)
    }

    @Test("Years of history are indexed in one pass")
    func buildIsFastForYearsOfHistory() {
        let (history, loadTypes) = randomHistory(seed: 7, count: 3000)
        let clock = ContinuousClock()
        var index = HistoryIndex.empty
        let elapsed = clock.measure {
            index = HistoryIndex.build(history: history, cardio: [], loadTypes: loadTypes, calendar: Calendar(identifier: .gregorian))
        }
        #expect(index.sections.flatMap(\.items).count > 2500)
        #expect(elapsed < .seconds(5))
    }
}
