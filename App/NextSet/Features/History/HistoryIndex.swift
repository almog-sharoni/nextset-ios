import Foundation
import LiftCore

// The data of the History tab, computed once per change of the store and never per render.
//
// This file imports Foundation and LiftCore only (no SwiftUI, no SwiftData), so the grouping, the
// month grid and the record index can be compiled and tested on Linux next to LiftCore.

// MARK: - HistoryMonth

/// One month of the Gregorian calendar, as the History calendar shows it.
///
/// Like LiftCore's `DayKey`, a month is always Gregorian whatever calendar the device uses; only the
/// time zone of the user's calendar decides which day a workout belongs to.
struct HistoryMonth: Hashable, Comparable, Identifiable, Sendable {
    /// The first day of the month.
    let firstDay: DayKey

    /// The month a day lies in.
    init(containing day: DayKey) {
        firstDay = day.adding(days: 1 - day.day)
    }

    /// The month an instant lies in, in the time zone of `calendar`.
    init(containing date: Date, calendar: Calendar) {
        self.init(containing: DayKey(date, calendar: calendar))
    }

    /// The year, for example 2026.
    var year: Int { firstDay.year }

    /// The month of the year, 1 (January) … 12.
    var month: Int { firstDay.month }

    /// A number that grows by one per month; the identity of the month.
    var id: Int { year * 12 + (month - 1) }

    /// How many days the month has.
    var dayCount: Int {
        firstDay.days(to: adding(months: 1).firstDay)
    }

    /// The last day of the month.
    var lastDay: DayKey {
        firstDay.adding(days: dayCount - 1)
    }

    /// The month `months` later (earlier for a negative number). Stays where it is at the ends of the
    /// years a `DayKey` can hold (1 … 9999).
    func adding(months: Int) -> HistoryMonth {
        let index = id + months
        // Year 1 is index 12; nothing below it is a month a `DayKey` can hold.
        guard index >= 12, let day = DayKey(year: index / 12, month: index % 12 + 1, day: 1) else { return self }
        return HistoryMonth(containing: day)
    }

    /// The month after this one.
    var next: HistoryMonth { adding(months: 1) }

    /// The month before this one.
    var previous: HistoryMonth { adding(months: -1) }

    /// How many months `other` is after this month (negative when it is earlier).
    func months(to other: HistoryMonth) -> Int {
        other.id - id
    }

    /// Whether `day` lies in this month.
    func contains(_ day: DayKey) -> Bool {
        day.year == year && day.month == month
    }

    /// The days of the month, first to last.
    var days: [DayKey] {
        (0..<dayCount).map { firstDay.adding(days: $0) }
    }

    /// The month as rows of seven cells for a month grid. Every row starts on `firstWeekday`; a cell
    /// outside the month is `nil`. The order of a row is the order of the week, so a right-to-left
    /// layout shows the first weekday at the right without any change here.
    /// - Parameter firstWeekday: 1 (Sunday) … 7 (Saturday), as in `SharedSettings.firstWeekday`; a
    ///   number outside that range counts as Sunday (LiftCore `Schedule.normalizedFirstWeekday`).
    func weeks(firstWeekday: Int) -> [[DayKey?]] {
        let first = Schedule.normalizedFirstWeekday(firstWeekday)
        let leading = (firstDay.weekday - first + 7) % 7
        var cells: [DayKey?] = Array(repeating: nil, count: leading)
        cells.append(contentsOf: days.map { Optional($0) })
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<($0 + 7)]) }
    }

    static func < (lhs: HistoryMonth, rhs: HistoryMonth) -> Bool {
        lhs.id < rhs.id
    }
}

// MARK: - Rows

/// What a row of a finished workout shows. The numbers are computed once when the index is built; the
/// texts are made when the row is drawn, because they depend on the unit and the language.
struct HistoryWorkoutSummary: Identifiable, Hashable, Sendable {
    /// The workout (`WorkoutRecord.id`).
    let id: UUID
    /// The name as the user wrote it.
    let name: String
    /// The stored plate colour.
    let colorHex: String
    /// When the workout was started.
    let startedAt: Date
    /// The local day the workout belongs to: the day it was started on, also when it ended after
    /// midnight.
    let day: DayKey
    /// Start to end in seconds; `nil` when the workout has no end time.
    let duration: TimeInterval?
    /// The number of sets marked done, of every type.
    let setCount: Int
    /// The volume in kg (LiftCore `Volume`); `nil` when no set of the workout has a volume (no weight
    /// was recorded, or only assistance exercises): never shown as 0.
    let volumeKg: Double?
    /// How many personal records the workout set (LiftCore `PersonalRecords.newRecords`).
    let recordCount: Int
    /// The number of cardio entries logged inside the workout.
    let cardioCount: Int
    /// An exercise was heavier than ever before (for assistance: less help).
    var isHeaviest = false

    /// `true` when the workout set at least one record: the row shows a trophy.
    var hasRecords: Bool { recordCount > 0 }
}

/// One row of the history list: a finished workout, or a cardio entry that belongs to no workout.
enum HistoryItem: Identifiable, Hashable, Sendable {
    /// A finished workout.
    case workout(HistoryWorkoutSummary)
    /// A cardio entry logged on its own.
    case cardio(CardioRecord)

    var id: UUID {
        switch self {
        case .workout(let summary): summary.id
        case .cardio(let entry): entry.id
        }
    }

    /// The instant the row is sorted by: the start of a workout, the date of a cardio entry.
    var date: Date {
        switch self {
        case .workout(let summary): summary.startedAt
        case .cardio(let entry): entry.date
        }
    }
}

/// The rows of one month, newest first.
struct HistoryMonthSection: Identifiable, Hashable, Sendable {
    /// The month.
    let month: HistoryMonth
    /// The rows of the month, newest first.
    let items: [HistoryItem]

    var id: Int { month.id }
}

/// What happened on one day: the calendar's marker and the list under the grid.
struct HistoryDay: Hashable, Sendable {
    /// The finished workouts started on the day, oldest first.
    var workouts: [HistoryWorkoutSummary] = []
    /// The stand-alone cardio entries of the day, oldest first.
    var cardio: [CardioRecord] = []

    /// The rows of the day in the order they happened.
    var items: [HistoryItem] {
        (workouts.map { HistoryItem.workout($0) } + cardio.map { HistoryItem.cardio($0) })
            .sorted { HistoryIndex.isOrderedBefore($0, $1) }
    }
}

// MARK: - HistoryIndex

/// Everything the History tab shows, built in one pass over the history: the rows by month, the rows
/// by day and the record count of every workout.
///
/// Building is O(n log n) in the number of workouts and linear in the number of sets. It is done once
/// when the store changed (`StoreChanges.history`, `.cardio`, `.exercises`); drawing a row or a month
/// reads a dictionary.
struct HistoryIndex: Hashable, Sendable {
    /// The months that have rows, newest first.
    let sections: [HistoryMonthSection]
    /// What happened on each day that has a workout or stand-alone cardio.
    let days: [DayKey: HistoryDay]
    /// The month of the oldest row; `nil` without history.
    let firstMonth: HistoryMonth?
    /// The month of the newest row; `nil` without history.
    let lastMonth: HistoryMonth?

    /// An index without rows.
    static let empty = HistoryIndex(sections: [], days: [:], firstMonth: nil, lastMonth: nil)

    /// `true` when there is neither a finished workout nor a stand-alone cardio entry.
    var isEmpty: Bool { sections.isEmpty }

    /// The number of rows.
    var itemCount: Int { sections.reduce(0) { $0 + $1.items.count } }

    /// What happened on a day; `nil` for a day without rows.
    func day(_ key: DayKey) -> HistoryDay? {
        days[key]
    }

    /// The months the calendar can show, oldest first: from the month of the oldest row to the month
    /// of the newest, widened to hold the current month. Without history it is the current month alone.
    /// - Parameter current: The month of today.
    func calendarMonths(current: HistoryMonth) -> [HistoryMonth] {
        let first = min(firstMonth ?? current, current)
        let last = max(lastMonth ?? current, current)
        return (0...max(first.months(to: last), 0)).map { first.adding(months: $0) }
    }

    /// Builds the index.
    /// - Parameters:
    ///   - history: The workouts, in any order. Workouts that are not finished are ignored.
    ///   - cardio: The cardio entries that belong to no workout, in any order. Entries that name a
    ///     workout are ignored: they are shown inside their workout.
    ///   - loadTypes: Load type by exercise id (LiftCore `LoadType.table(for:)`), for volume and records.
    ///   - calendar: The user's calendar; its time zone decides the day of a workout.
    static func build(
        history: [WorkoutRecord],
        cardio: [CardioRecord],
        loadTypes: [UUID: LoadType],
        calendar: Calendar
    ) -> HistoryIndex {
        let ordered = History.chronological(history)
        let records = recordCounts(chronological: ordered, loadTypes: loadTypes)

        let heaviest = heaviestWorkouts(chronological: ordered, loadTypes: loadTypes)

        var days: [DayKey: HistoryDay] = [:]
        var items: [HistoryItem] = []
        items.reserveCapacity(ordered.count + cardio.count)

        for workout in ordered {
            let summary = HistoryWorkoutSummary(
                id: workout.id,
                name: workout.name,
                colorHex: workout.colorHex,
                startedAt: workout.startedAt,
                day: Schedule.day(of: workout, calendar: calendar),
                duration: workout.duration,
                setCount: workout.doneSetCount,
                volumeKg: volume(of: workout, loadTypes: loadTypes),
                recordCount: records[workout.id] ?? 0,
                cardioCount: workout.cardio.count,
                isHeaviest: heaviest.contains(workout.id)
            )
            days[summary.day, default: HistoryDay()].workouts.append(summary)
            items.append(.workout(summary))
        }

        let standalone = cardio
            .filter { $0.workoutID == nil }
            .sorted { isOrderedBefore(.cardio($0), .cardio($1)) }
        for entry in standalone {
            days[DayKey(entry.date, calendar: calendar), default: HistoryDay()].cardio.append(entry)
            items.append(.cardio(entry))
        }

        // Newest first. The sort is stable in effect: the order is total (date, then kind, then id).
        items.sort { isOrderedBefore($1, $0) }

        var sections: [HistoryMonthSection] = []
        var currentMonth: HistoryMonth?
        var currentItems: [HistoryItem] = []
        for item in items {
            let month = HistoryMonth(containing: item.date, calendar: calendar)
            if month != currentMonth {
                if let finished = currentMonth {
                    sections.append(HistoryMonthSection(month: finished, items: currentItems))
                }
                currentMonth = month
                currentItems = []
            }
            currentItems.append(item)
        }
        if let finished = currentMonth {
            sections.append(HistoryMonthSection(month: finished, items: currentItems))
        }

        return HistoryIndex(
            sections: sections,
            days: days,
            firstMonth: sections.last?.month,
            lastMonth: sections.first?.month
        )
    }

    /// The order of two rows in time: by instant, a workout before a cardio entry of the same instant,
    /// then by id, so that the order never depends on the order of the input.
    static func isOrderedBefore(_ lhs: HistoryItem, _ rhs: HistoryItem) -> Bool {
        if lhs.date != rhs.date { return lhs.date < rhs.date }
        switch (lhs, rhs) {
        case (.workout, .cardio): return true
        case (.cardio, .workout): return false
        default: return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    // MARK: Volume

    /// The volume of a workout in kg (LiftCore `Volume`), or `nil` when no set of it has a volume.
    ///
    /// `Volume.volume(of:loadTypes:)` returns 0 for a workout in which no weight was recorded; a
    /// screen must show that as blank, not as 0 kg. When the result is not `nil` it is the same number.
    static func volume(of workout: WorkoutRecord, loadTypes: [UUID: LoadType]) -> Double? {
        var total = 0.0
        var counted = false
        for entry in workout.exercises {
            let loadType = loadTypes[entry.exerciseID] ?? .unknownFallback
            for set in entry.sets {
                if let value = Volume.volume(of: set, loadType: loadType) {
                    total += value
                    counted = true
                }
            }
        }
        return counted ? total : nil
    }

    // MARK: Records

    /// The workouts in which an exercise beat its heaviest weight so far.
    private static func heaviestWorkouts(chronological ordered: [WorkoutRecord], loadTypes: [UUID: LoadType]) -> Set<UUID> {
        var best: [UUID: Double] = [:]
        var result: Set<UUID> = []
        for workout in ordered {
            for entry in workout.exercises {
                let loadType = loadTypes[entry.exerciseID] ?? .unknownFallback
                let session = PersonalRecords.records(of: entry.exerciseID, loadType: loadType, in: [workout])
                guard let weight = session.heaviestWeight?.value else { continue }
                if let before = best[entry.exerciseID] {
                    guard ProgressionEngine.isProgress(weight, over: before, loadType: loadType) else { continue }
                    result.insert(workout.id)
                }
                best[entry.exerciseID] = weight
            }
        }
        return result
    }

    /// How many personal records each workout set, for every workout that set at least one.
    ///
    /// The numbers are those of `PersonalRecords.newRecords(in:history:loadTypes:).count`, which reads
    /// the whole history for one workout. Calling it per row would be quadratic; this walks the
    /// history once, oldest first, and carries the best values of every exercise along.
    /// - Parameters:
    ///   - history: The workouts, in any order. Workouts that are not finished are ignored.
    ///   - loadTypes: Load type by exercise id.
    static func recordCounts(history: [WorkoutRecord], loadTypes: [UUID: LoadType]) -> [UUID: Int] {
        recordCounts(chronological: History.chronological(history), loadTypes: loadTypes)
    }

    /// The best values of one exercise so far.
    private struct Best {
        /// The heaviest weight in kg (the least assistance for an assistance exercise).
        var heaviestKg: Double
        /// The best estimated one-rep max in kg; `nil` while no set had one.
        var estimateKg: Double?
        /// The most reps by weight in grams (`Units.gramKey`).
        var repsByWeight: [Int: Int]
    }

    /// Two estimates closer than this (a milligram) are the same value, as in `PersonalRecords`.
    private static let estimateTolerance = 0.000_001

    private static func recordCounts(chronological ordered: [WorkoutRecord], loadTypes: [UUID: LoadType]) -> [UUID: Int] {
        var best: [UUID: Best] = [:]
        var counts: [UUID: Int] = [:]
        var index = 0
        while index < ordered.count {
            // A workout is compared with the workouts started before it: workouts that started at the
            // same instant do not see each other, so they are judged together and added together.
            var end = index + 1
            while end < ordered.count, ordered[end].startedAt == ordered[index].startedAt {
                end += 1
            }
            var sessions: [ExercisePersonalRecords] = []
            for workout in ordered[index..<end] {
                var seen: Set<UUID> = []
                var count = 0
                for entry in workout.exercises where seen.insert(entry.exerciseID).inserted {
                    let loadType = loadTypes[entry.exerciseID] ?? .unknownFallback
                    let session = PersonalRecords.records(of: entry.exerciseID, loadType: loadType, in: [workout])
                    guard !session.isEmpty else { continue }
                    if let before = best[entry.exerciseID] {
                        count += beaten(by: session, before: before)
                    }
                    sessions.append(session)
                }
                if count > 0 {
                    counts[workout.id] = count
                }
            }
            for session in sessions {
                best[session.exerciseID] = merged(session, into: best[session.exerciseID])
            }
            index = end
        }
        return counts
    }

    /// How many records of `before` the session beats: the rules of `PersonalRecords.newRecords`.
    private static func beaten(by session: ExercisePersonalRecords, before: Best) -> Int {
        var count = 0
        if let heaviest = session.heaviestWeight,
           ProgressionEngine.isProgress(heaviest.value, over: before.heaviestKg, loadType: session.loadType) {
            count += 1
        }
        if let old = before.estimateKg, let estimate = session.bestE1RM, estimate.value > old + estimateTolerance {
            count += 1
        }
        for record in session.bestRepsAtWeight {
            if let old = before.repsByWeight[Units.gramKey(record.weightKg)], record.reps > old {
                count += 1
            }
        }
        return count
    }

    /// The best values after a session.
    private static func merged(_ session: ExercisePersonalRecords, into before: Best?) -> Best? {
        guard let heaviest = session.heaviestWeight else { return before }
        var result = before ?? Best(heaviestKg: heaviest.value, estimateKg: nil, repsByWeight: [:])
        if ProgressionEngine.isProgress(heaviest.value, over: result.heaviestKg, loadType: session.loadType) {
            result.heaviestKg = heaviest.value
        }
        if let estimate = session.bestE1RM {
            if let old = result.estimateKg {
                if estimate.value > old + estimateTolerance {
                    result.estimateKg = estimate.value
                }
            } else {
                result.estimateKg = estimate.value
            }
        }
        for record in session.bestRepsAtWeight {
            let key = Units.gramKey(record.weightKg)
            result.repsByWeight[key] = max(result.repsByWeight[key] ?? 0, record.reps)
        }
        return result
    }
}
