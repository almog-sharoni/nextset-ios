import Foundation

// Nutrition: daily protein, calories and steps against the goal's daily targets, what is left, and
// averages over a week (ARCHITECTURE 3.2, Release 2).
//
// Missing is not zero:
//
// - A food item may lack protein or calories (`nil`). A day's total is the sum of the values that
//   ARE known; it is `nil` when the day has no known value at all (no items, or no item with that
//   value). The summary counts the items that lack a value, so the screen can say the total is a
//   lower bound.
// - Steps are `nil` when they are not known for the day.
// - An average is taken over the days that HAVE a total. Days without one are left out; they do not
//   pull the average towards zero. The result says how many days were counted.
// - A value that is not a finite number, or is negative, is treated as missing (nobody eats -50 g
//   of protein or walks -200 steps; such a number is an input slip, and counting it would lower the
//   total). A target that is not a positive finite number is treated as not set.
//
// Several `DailyNutritionRecord`s with the same `dayKey` (possible after a sync, because CloudKit
// cannot enforce uniqueness) are read as one day: their items are put together (an item id counts
// once, the newest `updatedAt` wins) and the steps are the highest known value, because steps are a
// running total for the day and adding two copies would double it.
//
// The result never depends on the order of the records or of their items. When two copies of an
// item have the same `updatedAt` but differ, one fixed copy is used whichever is read first: the
// one logged later, then the one with the greater name, protein and calories (a missing value
// counts as the smallest). The values are added up in a fixed order (by `loggedAt`, then id).

// MARK: - Values

/// A daily amount against its target.
public struct NutritionProgress: Hashable, Sendable {
    /// What is recorded so far; `nil` when nothing is known (see the top of this file).
    public var total: Double?
    /// The daily target; `nil` when the goal sets none.
    public var target: Double?

    /// Creates a progress value. A `total` that is not finite becomes `nil`; a `target` that is not
    /// a positive finite number becomes `nil`.
    public init(total: Double?, target: Double?) {
        self.total = total.flatMap { $0.isFinite ? $0 : nil }
        self.target = target.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }

    /// `true` when something is recorded. When `false` the screen shows a blank, not `0`.
    public var hasData: Bool { total != nil }

    /// What is left to reach the target, never negative; `nil` without a target. With nothing
    /// recorded the whole target is left.
    public var remaining: Double? {
        target.map { max(0, $0 - (total ?? 0)) }
    }

    /// How far the total is above the target, never negative; `nil` without a target.
    public var excess: Double? {
        target.map { max(0, (total ?? 0) - $0) }
    }

    /// The total as a fraction of the target (`1` = reached, more than `1` = above); `nil` without
    /// a target. `0` with nothing recorded.
    public var fraction: Double? {
        target.map { (total ?? 0) / $0 }
    }

    /// Whether the total has reached the target; `nil` without a target.
    public var isMet: Bool? {
        target.map { (total ?? 0) >= $0 }
    }
}

/// One day of nutrition against the daily targets.
public struct NutritionDaySummary: Hashable, Sendable {
    /// The local day as `"yyyy-MM-dd"`.
    public var dayKey: String
    /// Protein in grams: the sum of the items that have a protein value.
    public var protein: NutritionProgress
    /// Energy in kcal: the sum of the items that have a calorie value.
    public var calories: NutritionProgress
    /// Steps walked.
    public var steps: NutritionProgress
    /// Number of food items logged on the day.
    public var itemCount: Int
    /// Number of items without a protein value. When not `0`, ``protein`` is a lower bound.
    public var itemsWithoutProtein: Int
    /// Number of items without a calorie value. When not `0`, ``calories`` is a lower bound.
    public var itemsWithoutCalories: Int

    /// Steps walked as a whole number; `nil` when not known.
    public var stepCount: Int? { steps.total.map { Int($0.rounded()) } }

    /// Creates a day summary. Normally produced by ``Nutrition``.
    public init(
        dayKey: String,
        protein: NutritionProgress,
        calories: NutritionProgress,
        steps: NutritionProgress,
        itemCount: Int,
        itemsWithoutProtein: Int,
        itemsWithoutCalories: Int
    ) {
        self.dayKey = dayKey
        self.protein = protein
        self.calories = calories
        self.steps = steps
        self.itemCount = itemCount
        self.itemsWithoutProtein = itemsWithoutProtein
        self.itemsWithoutCalories = itemsWithoutCalories
    }
}

/// Daily averages over a span of calendar days. Each average is taken over the days that have a
/// value; days without one are left out, never counted as zero.
public struct NutritionAverages: Hashable, Sendable {
    /// The first day of the span.
    public var firstDay: DayKey
    /// The last day of the span. Before ``firstDay`` when the span is empty.
    public var lastDay: DayKey
    /// Average protein per day in grams, over ``proteinDays``; `nil` when no day has a value.
    public var proteinGrams: Double?
    /// Average energy per day in kcal, over ``calorieDays``; `nil` when no day has a value.
    public var calories: Double?
    /// Average steps per day, over ``stepDays``; `nil` when no day has a value.
    public var steps: Double?
    /// Number of days with a protein total.
    public var proteinDays: Int
    /// Number of days with a calorie total.
    public var calorieDays: Int
    /// Number of days with a step count.
    public var stepDays: Int
    /// Number of the ``proteinDays`` on which at least one item lacks a protein value (their totals
    /// are lower bounds).
    public var incompleteProteinDays: Int
    /// Number of the ``calorieDays`` on which at least one item lacks a calorie value.
    public var incompleteCalorieDays: Int

    /// Number of calendar days in the span (`0` when it is empty).
    public var dayCount: Int { max(0, firstDay.days(to: lastDay) + 1) }

    /// Creates averages. Normally produced by ``Nutrition``.
    public init(
        firstDay: DayKey,
        lastDay: DayKey,
        proteinGrams: Double?,
        calories: Double?,
        steps: Double?,
        proteinDays: Int,
        calorieDays: Int,
        stepDays: Int,
        incompleteProteinDays: Int,
        incompleteCalorieDays: Int
    ) {
        self.firstDay = firstDay
        self.lastDay = lastDay
        self.proteinGrams = proteinGrams
        self.calories = calories
        self.steps = steps
        self.proteinDays = proteinDays
        self.calorieDays = calorieDays
        self.stepDays = stepDays
        self.incompleteProteinDays = incompleteProteinDays
        self.incompleteCalorieDays = incompleteCalorieDays
    }
}

// MARK: - Nutrition

/// Daily nutrition totals, targets and averages. All functions are pure. See the top of this file
/// for how missing values are treated.
public enum Nutrition {
    // MARK: One day

    /// The summary of one day.
    /// - Parameters:
    ///   - dayKey: The local day as `"yyyy-MM-dd"` (``DayKey/string``).
    ///   - records: All nutrition records; those whose `dayKey` equals `dayKey` are read as one day.
    ///     With none, every total is `nil` and the whole targets are left.
    ///   - goal: The goal with the daily targets, if one is set.
    public static func daySummary(
        dayKey: String,
        records: [DailyNutritionRecord],
        goal: GoalRecord?
    ) -> NutritionDaySummary {
        summary(dayKey: dayKey, day: combine(records.filter { $0.dayKey == dayKey }), goal: goal)
    }

    /// The summary of one stored day.
    /// - Parameters:
    ///   - record: The day's record.
    ///   - goal: The goal with the daily targets, if one is set.
    public static func daySummary(for record: DailyNutritionRecord, goal: GoalRecord?) -> NutritionDaySummary {
        summary(dayKey: record.dayKey, day: combine([record]), goal: goal)
    }

    /// The summary of today: the local day of `now` in the time zone of `calendar`.
    public static func today(
        records: [DailyNutritionRecord],
        goal: GoalRecord?,
        now: Date,
        calendar: Calendar
    ) -> NutritionDaySummary {
        daySummary(dayKey: DayKey.string(for: now, calendar: calendar), records: records, goal: goal)
    }

    // MARK: Averages

    /// Daily averages over the calendar days `firstDay … lastDay`.
    ///
    /// Each average is taken over the days of the span that have a value. Records whose `dayKey` is
    /// not a valid `"yyyy-MM-dd"` day cannot be placed and are ignored. A day that is still being
    /// logged counts like any other, so pass yesterday as `lastDay` to leave today out.
    /// - Parameters:
    ///   - records: All nutrition records, in any order.
    ///   - firstDay: The first day of the span.
    ///   - lastDay: The last day of the span; a day before `firstDay` gives an empty span.
    public static func averages(
        records: [DailyNutritionRecord],
        from firstDay: DayKey,
        through lastDay: DayKey
    ) -> NutritionAverages {
        var byDay: [DayKey: [DailyNutritionRecord]] = [:]
        for record in records {
            guard let day = DayKey(record.dayKey), firstDay <= day, day <= lastDay else { continue }
            byDay[day, default: []].append(record)
        }
        var protein = Accumulator()
        var calories = Accumulator()
        var steps = Accumulator()
        for day in byDay.keys.sorted() {
            let combined = combine(byDay[day] ?? [])
            protein.add(combined.protein, isIncomplete: combined.itemsWithoutProtein > 0)
            calories.add(combined.calories, isIncomplete: combined.itemsWithoutCalories > 0)
            steps.add(combined.steps.map(Double.init), isIncomplete: false)
        }
        return NutritionAverages(
            firstDay: firstDay,
            lastDay: lastDay,
            proteinGrams: protein.average,
            calories: calories.average,
            steps: steps.average,
            proteinDays: protein.days,
            calorieDays: calories.days,
            stepDays: steps.days,
            incompleteProteinDays: protein.incompleteDays,
            incompleteCalorieDays: calories.incompleteDays
        )
    }

    /// Daily averages over a calendar week.
    /// - Parameters:
    ///   - records: All nutrition records, in any order.
    ///   - week: The week.
    ///   - lastDay: Stop at this day when it is before the end of the week (for example yesterday,
    ///     to leave out a day that is still being logged). `nil` uses the whole week.
    public static func weekAverages(
        records: [DailyNutritionRecord],
        week: CalendarWeek,
        through lastDay: DayKey? = nil
    ) -> NutritionAverages {
        averages(records: records, from: week.firstDay, through: min(week.lastDay, lastDay ?? week.lastDay))
    }

    /// Daily averages over the 7 calendar days ending on `day`.
    public static func lastSevenDaysAverages(
        records: [DailyNutritionRecord],
        endingOn day: DayKey
    ) -> NutritionAverages {
        averages(records: records, from: day.adding(days: -6), through: day)
    }

    // MARK: Internals

    /// The known totals of one day.
    private struct CombinedDay {
        var protein: Double?
        var calories: Double?
        var steps: Int?
        var itemCount = 0
        var itemsWithoutProtein = 0
        var itemsWithoutCalories = 0
    }

    /// Sum and day count of one value over a span.
    private struct Accumulator {
        var sum = 0.0
        var days = 0
        var incompleteDays = 0

        var average: Double? { days == 0 ? nil : sum / Double(days) }

        mutating func add(_ value: Double?, isIncomplete: Bool) {
            guard let value else { return }
            sum += value
            days += 1
            incompleteDays += isIncomplete ? 1 : 0
        }
    }

    /// Reads the records of one day as a single day (see the top of this file).
    private static func combine(_ records: [DailyNutritionRecord]) -> CombinedDay {
        var day = CombinedDay()
        var items: [NutritionItemRecord] = []
        var indexByID: [UUID: Int] = [:]
        for record in records {
            if let steps = record.steps, steps >= 0 {
                day.steps = max(day.steps ?? steps, steps)
            }
            for item in record.items {
                if let index = indexByID[item.id] {
                    if isPreferred(item, over: items[index]) { items[index] = item }
                } else {
                    indexByID[item.id] = items.count
                    items.append(item)
                }
            }
        }
        day.itemCount = items.count
        // A fixed order: floating-point sums depend on it.
        items.sort { $0.loggedAt != $1.loggedAt ? $0.loggedAt < $1.loggedAt : $0.id.uuidString < $1.id.uuidString }
        for item in items {
            if let protein = known(item.proteinGrams) {
                day.protein = (day.protein ?? 0) + protein
            } else {
                day.itemsWithoutProtein += 1
            }
            if let calories = known(item.calories) {
                day.calories = (day.calories ?? 0) + calories
            } else {
                day.itemsWithoutCalories += 1
            }
        }
        return day
    }

    /// A value that can be counted: finite and not negative. Anything else is missing.
    private static func known(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    /// Whether `candidate` replaces `current`, another copy of the same item: the newer `updatedAt`
    /// wins. Copies with the same `updatedAt` that differ are ordered by their content, so that the
    /// choice never depends on which copy is read first.
    private static func isPreferred(_ candidate: NutritionItemRecord, over current: NutritionItemRecord) -> Bool {
        if candidate.updatedAt != current.updatedAt { return candidate.updatedAt > current.updatedAt }
        if candidate.loggedAt != current.loggedAt { return candidate.loggedAt > current.loggedAt }
        if candidate.name != current.name { return current.name.backupSortKey < candidate.name.backupSortKey }
        let protein = (known(candidate.proteinGrams) ?? -1, known(current.proteinGrams) ?? -1)
        if protein.0 != protein.1 { return protein.0 > protein.1 }
        let calories = (known(candidate.calories) ?? -1, known(current.calories) ?? -1)
        return calories.0 > calories.1
    }

    private static func summary(dayKey: String, day: CombinedDay, goal: GoalRecord?) -> NutritionDaySummary {
        NutritionDaySummary(
            dayKey: dayKey,
            protein: NutritionProgress(total: day.protein, target: goal?.dailyProteinGrams),
            calories: NutritionProgress(total: day.calories, target: goal?.dailyCalories),
            steps: NutritionProgress(total: day.steps.map(Double.init), target: goal?.dailySteps.map(Double.init)),
            itemCount: day.itemCount,
            itemsWithoutProtein: day.itemsWithoutProtein,
            itemsWithoutCalories: day.itemsWithoutCalories
        )
    }
}
