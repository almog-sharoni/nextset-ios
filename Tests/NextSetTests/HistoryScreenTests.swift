import Foundation
import LiftCore
import LiftData
import Testing
@testable import NextSet

/// What the History screens read from the stores: the index of the tab, the day the calendar
/// selects, the remembered mode, and the snapshot of the workout detail.
@MainActor
@Suite("History screens")
struct HistoryScreenTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Makes one working set of a finished workout far heavier than anything before it, so that the
    /// workout sets records whatever the suggestions prefilled.
    /// - Returns: The workout as stored after the change.
    private func makeHeavier(_ workout: WorkoutRecord, in world: StoreWorld, at now: Date) throws -> WorkoutRecord {
        let loadTypes = LoadType.table(for: try world.library())
        let entry = try #require(workout.orderedExercises.first { entry in
            loadTypes[entry.exerciseID] != .assistance && entry.orderedSets.contains { $0.type == .working }
        })
        let set = try #require(entry.orderedSets.first { $0.type == .working })
        return try world.workouts.updateSet(set.id, in: workout.id, now: now) { edited in
            edited.weightKg = 300
            edited.reps = 10
        }
    }

    // MARK: Mode

    @Test("List or Calendar is remembered; nothing or nonsense stored means the list")
    func modeIsRemembered() throws {
        let scratch = try ScratchDefaults()
        defer { scratch.remove() }
        #expect(HistoryMode.stored(in: scratch.defaults) == .list)
        HistoryMode.calendar.store(in: scratch.defaults)
        #expect(HistoryMode.stored(in: scratch.defaults) == .calendar)
        HistoryMode.list.store(in: scratch.defaults)
        #expect(HistoryMode.stored(in: scratch.defaults) == .list)
        scratch.defaults.set("grid", forKey: HistoryMode.defaultsKey)
        #expect(HistoryMode.stored(in: scratch.defaults) == .list)
    }

    // MARK: Index

    @Test("An empty store gives an empty index; an open workout is not history")
    func emptyIndex() throws {
        let world = try StoreWorld()
        #expect(try HistoryRootView.readIndex(workouts: world.workouts, exercises: world.exercises, calendar: utc).isEmpty)
        _ = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: Sample.base, idGenerator: IDSource().next)
        #expect(try HistoryRootView.readIndex(workouts: world.workouts, exercises: world.exercises, calendar: utc).isEmpty)
    }

    @Test("The index reads finished workouts and stand-alone cardio from the stores")
    func indexFromStores() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        // Sample.base is Friday 15 January 2027, 08:00 UTC.
        let first = try world.logSession(at: Sample.base, ids: ids, weight: 40, reps: 8)
        let second = try makeHeavier(
            try world.logSession(at: Sample.time(week), ids: ids, weight: 42.5, reps: 8), in: world, at: Sample.time(week + 3500)
        )
        let inside = try world.workouts.addCardio(
            toWorkout: second.id, type: CardioType.treadmill.rawValue, minutes: 12, now: Sample.time(week + 4000)
        )
        let walk = try world.workouts.addCardio(
            toWorkout: nil, type: CardioType.walk.rawValue, date: Sample.time(week + 6 * 3600), minutes: 40, speedKmh: 5,
            now: Sample.time(week + 7 * 3600)
        )

        let index = try HistoryRootView.readIndex(workouts: world.workouts, exercises: world.exercises, calendar: utc)
        #expect(index.sections.count == 1)
        #expect(index.sections.first?.month == HistoryMonth(containing: Sample.base, calendar: utc))
        // Newest first; the cardio logged inside a workout is part of that workout, not a row.
        #expect(index.sections.first?.items.map(\.id) == [walk.id, second.id, first.id])
        #expect(index.sections.flatMap(\.items).count == 3)

        let firstDay = DayKey(Sample.base, calendar: utc)
        let secondDay = firstDay.adding(days: 7)
        #expect(index.day(firstDay)?.workouts.map(\.id) == [first.id])
        #expect(index.day(secondDay)?.workouts.map(\.id) == [second.id])
        #expect(index.day(secondDay)?.cardio.map(\.id) == [walk.id])
        #expect(index.day(firstDay.adding(days: 1)) == nil)

        let firstRow = try #require(index.day(firstDay)?.workouts.first)
        let secondRow = try #require(index.day(secondDay)?.workouts.first)
        #expect(firstRow.name == first.name)
        #expect(firstRow.colorHex == first.colorHex)
        #expect(firstRow.setCount == first.countedDoneSetCount)
        #expect(firstRow.setCount > 0)
        #expect(firstRow.duration == first.duration)
        #expect(secondRow.cardioCount == 1)
        #expect(inside.workoutID == second.id)

        // Volume and records are LiftCore's, with the load types of the library.
        let history = try world.workouts.history()
        let loadTypes = LoadType.table(for: try world.library())
        let firstVolume = try #require(firstRow.volumeKg)
        #expect(abs(firstVolume - Volume.volume(of: first, loadTypes: loadTypes)) < 0.001)
        #expect(firstVolume > 0)
        let storedSecond = try #require(history.first { $0.id == second.id })
        #expect(secondRow.recordCount == PersonalRecords.newRecords(in: storedSecond, history: history, loadTypes: loadTypes).count)
        #expect(secondRow.recordCount > 0, "A far heavier set in the second session is a record")
        // The first time an exercise is done is a baseline, not a record.
        #expect(firstRow.recordCount == 0)
    }

    @Test("Deleting a workout or a cardio entry removes its row, and Undo brings it back")
    func deleteAndUndo() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let workout = try world.logSession(at: Sample.base, ids: ids)
        let walk = try world.workouts.addCardio(
            toWorkout: nil, type: CardioType.walk.rawValue, date: Sample.time(3600 * 5), minutes: 30, now: Sample.time(3600 * 6)
        )
        func rows() throws -> [UUID] {
            try HistoryRootView.readIndex(workouts: world.workouts, exercises: world.exercises, calendar: utc)
                .sections.flatMap(\.items).map(\.id)
        }
        #expect(try rows() == [walk.id, workout.id])

        try world.workouts.deleteWorkout(workout.id, now: Sample.time(86_400), undo: world.undo)
        #expect(try rows() == [walk.id])
        #expect(try world.undo.performUndo(now: Sample.time(86_401)) != nil)
        #expect(try rows() == [walk.id, workout.id])

        try world.workouts.removeCardio(walk.id, now: Sample.time(86_500), undo: world.undo)
        #expect(try rows() == [workout.id])
        #expect(try world.undo.performUndo(now: Sample.time(86_501)) != nil)
        #expect(try rows() == [walk.id, workout.id])
    }

    // MARK: Calendar

    @Test("Turning the month selects today, else the last day with an entry, else the first day")
    func daySelectedWhenTheMonthTurns() throws {
        func day(_ year: Int, _ month: Int, _ day: Int) throws -> DayKey {
            try #require(DayKey(year: year, month: month, day: day))
        }
        func workout(_ number: Int, on day: DayKey) -> WorkoutRecord {
            let start = day.startDate(in: utc).addingTimeInterval(18 * 3600)
            return WorkoutRecord(
                id: Sample.id(number), name: "W\(number)", colorHex: "#1550C0", startedAt: start,
                endedAt: start.addingTimeInterval(3000), status: .done, updatedAt: start
            )
        }
        let today = try day(2026, 3, 15)
        let early = try day(2026, 2, 5)
        let late = try day(2026, 2, 26)
        let recent = try day(2026, 3, 12)
        let firstOfApril = try day(2026, 4, 1)
        let firstOfJanuary = try day(2026, 1, 1)
        let index = HistoryIndex.build(
            history: [workout(1, on: early), workout(2, on: late), workout(3, on: recent)],
            cardio: [],
            loadTypes: [:],
            calendar: utc
        )
        let march = HistoryMonth(containing: today)
        #expect(HistoryRootView.daySelected(whenShowing: march, index: index, today: today) == today)
        #expect(HistoryRootView.daySelected(whenShowing: march.previous, index: index, today: today) == late)
        #expect(HistoryRootView.daySelected(whenShowing: march.next, index: index, today: today) == firstOfApril)
        #expect(HistoryRootView.daySelected(whenShowing: march.adding(months: -2), index: index, today: today) == firstOfJanuary)
    }

    @Test("The calendar runs from the month of the oldest entry to the current month, and never shows a month outside")
    func monthsOfTheCalendar() throws {
        func day(_ year: Int, _ month: Int, _ day: Int) throws -> DayKey {
            try #require(DayKey(year: year, month: month, day: day))
        }
        func workout(_ number: Int, on day: DayKey) -> WorkoutRecord {
            let start = day.startDate(in: utc).addingTimeInterval(18 * 3600)
            return WorkoutRecord(
                id: Sample.id(number), name: "W\(number)", colorHex: "#1550C0", startedAt: start,
                endedAt: start.addingTimeInterval(3000), status: .done, updatedAt: start
            )
        }
        let today = try day(2026, 3, 15)
        let march = HistoryMonth(containing: today)

        // No history: the current month alone.
        #expect(HistoryIndex.empty.calendarMonths(current: march) == [march])
        #expect(HistoryRootView.monthShown(nil, in: [march], today: today) == march)
        #expect(HistoryRootView.monthShown(march.previous, in: [march], today: today) == march)

        // History since November 2024: seventeen months, oldest first, without a gap.
        let index = HistoryIndex.build(
            history: [workout(1, on: try day(2024, 11, 30)), workout(2, on: try day(2026, 1, 2))],
            cardio: [],
            loadTypes: [:],
            calendar: utc
        )
        let months = index.calendarMonths(current: march)
        #expect(months.count == 17)
        #expect(months.first == HistoryMonth(containing: try day(2024, 11, 1)))
        #expect(months.last == march)
        #expect(zip(months, months.dropFirst()).allSatisfy { $0.next == $1 })
        #expect(months.map(\.id) == Array(months[0].id...march.id), "The identity of a month counts months")

        #expect(HistoryRootView.monthShown(nil, in: months, today: today) == march)
        #expect(HistoryRootView.monthShown(months[3], in: months, today: today) == months[3])
        #expect(HistoryRootView.monthShown(march.next, in: months, today: today) == march)
        #expect(HistoryRootView.monthShown(months[0].previous, in: months, today: today) == months[0])

        // An entry after today (the clock was set back): the calendar reaches it.
        let ahead = HistoryIndex.build(history: [workout(3, on: try day(2026, 5, 1))], cardio: [], loadTypes: [:], calendar: utc)
        #expect(ahead.calendarMonths(current: march) == [march, march.next, march.next.next])
    }

    // MARK: Workout detail

    @Test("The detail reads every set, the volume and the records of the workout")
    func detailSnapshot() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let first = try world.logSession(at: Sample.base, ids: ids, weight: 40, reps: 8)
        let second = try makeHeavier(
            try world.logSession(at: Sample.time(week), ids: ids, weight: 42.5, reps: 8), in: world, at: Sample.time(week + 3500)
        )
        let history = try world.workouts.history()
        let loadTypes = LoadType.table(for: try world.library())

        let baseline = try WorkoutDetailView.snapshot(of: first.id, workouts: world.workouts, exercises: world.exercises)
        #expect(baseline.workout?.id == first.id)
        #expect(baseline.records.isEmpty, "A first session is a baseline, not a record")
        let baselineVolume = try #require(baseline.volumeKg)
        #expect(abs(baselineVolume - Volume.volume(of: first, loadTypes: loadTypes)) < 0.001)

        let snapshot = try WorkoutDetailView.snapshot(of: second.id, workouts: world.workouts, exercises: world.exercises)
        let workout = try #require(snapshot.workout)
        let stored = try #require(history.first { $0.id == second.id })
        #expect(snapshot.records == PersonalRecords.newRecords(in: stored, history: history, loadTypes: loadTypes))
        #expect(!snapshot.records.isEmpty)
        // Every record points at a set of this workout, so its row can show the trophy.
        let setIDs = Set(workout.exercises.flatMap(\.sets).map(\.id))
        #expect(snapshot.records.allSatisfy { setIDs.contains($0.setID) && $0.workoutID == workout.id })
        for entry in workout.exercises {
            #expect(snapshot.loadTypes[entry.exerciseID] == loadTypes[entry.exerciseID])
            #expect(snapshot.exerciseNames[entry.exerciseID]?.isEmpty == false)
        }
        // The same numbers as the row of the list.
        let index = try HistoryRootView.readIndex(workouts: world.workouts, exercises: world.exercises, calendar: utc)
        let row = try #require(index.day(DayKey(second.startedAt, calendar: utc))?.workouts.first)
        #expect(row.recordCount == snapshot.records.count)
        #expect(row.volumeKg == snapshot.volumeKg)
        #expect(row.setCount == workout.countedDoneSetCount)
    }

    @Test("A workout without weights has no volume (blank, not 0); an open workout has no records")
    func detailSnapshotWithoutNumbers() throws {
        let world = try StoreWorld()
        let open = try world.workouts.start(planDay: SeedData.PlanID.upperA, now: Sample.base, idGenerator: IDSource().next)
        let snapshot = try WorkoutDetailView.snapshot(of: open.id, workouts: world.workouts, exercises: world.exercises)
        #expect(snapshot.workout?.isDone == false)
        #expect(snapshot.records.isEmpty)
        #expect(snapshot.volumeKg == nil)

        let missing = try WorkoutDetailView.snapshot(of: Sample.id(987_654), workouts: world.workouts, exercises: world.exercises)
        #expect(missing.workout == nil)
        #expect(missing.records.isEmpty && missing.loadTypes.isEmpty && missing.volumeKg == nil)
    }

    @Test("Repeating a past workout opens a new one; a second repeat is refused while it is open")
    func repeatWorkout() throws {
        let world = try StoreWorld()
        let ids = IDSource()
        let past = try world.logSession(at: Sample.base, ids: ids)
        let repeated = try world.workouts.repeatWorkout(past: past.id, now: Sample.time(week), idGenerator: ids.next)
        #expect(!repeated.isDone)
        #expect(repeated.name == past.name)
        #expect(repeated.orderedExercises.map(\.exerciseID) == past.orderedExercises.map(\.exerciseID))
        #expect(try world.workouts.openWorkout()?.id == repeated.id)
        // History still shows the past workout only.
        #expect(try HistoryRootView.readIndex(workouts: world.workouts, exercises: world.exercises, calendar: utc).sections.flatMap(\.items).count == 1)
        #expect(throws: StoreError.openWorkoutExists(repeated.id)) {
            try world.workouts.repeatWorkout(past: past.id, now: Sample.time(week + 60), idGenerator: ids.next)
        }
    }
}
