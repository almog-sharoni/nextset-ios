import Foundation

// Reminders: which local notification belongs to which day (docs/DECISIONS.md D-547 to D-558).
//
// - A reminder is planned per calendar day, for today and the 13 days after it; only times after `now`.
// - Training: a day whose weekday has a workout day of the active plan. None on a day a workout was
//   already started, and none for a plan day already finished in the week of that day.
// - Weigh-in: a chosen weekday that has no weigh-in yet.
// - Nothing is moved or repeated when a day passes without a workout.
// - Times are wall-clock times of the day in the time zone of the caller's calendar.

/// What a reminder is about.
public enum ReminderKind: String, CaseIterable, Hashable, Sendable {
    case training
    case weighIn
}

/// What the person chose. Everything is off until they turn it on.
public struct ReminderChoices: Hashable, Sendable {
    public var trainingOn: Bool
    /// The time of the training reminder, in minutes after midnight.
    public var trainingMinutes: Int
    public var weighInOn: Bool
    /// The time of the weigh-in reminder, in minutes after midnight.
    public var weighInMinutes: Int
    /// The weekdays of the weigh-in reminder, 1 = Sunday … 7 = Saturday.
    public var weighInWeekdays: Set<Int>

    /// 17:00, the training time when there is too little history.
    public static let standardTrainingMinutes = 17 * 60
    /// 7:00.
    public static let standardWeighInMinutes = 7 * 60
    /// Tuesday and Friday.
    public static let standardWeighInWeekdays: Set<Int> = [3, 6]

    public init(
        trainingOn: Bool = false,
        trainingMinutes: Int = standardTrainingMinutes,
        weighInOn: Bool = false,
        weighInMinutes: Int = standardWeighInMinutes,
        weighInWeekdays: Set<Int> = standardWeighInWeekdays
    ) {
        self.trainingOn = trainingOn
        self.trainingMinutes = trainingMinutes
        self.weighInOn = weighInOn
        self.weighInMinutes = weighInMinutes
        self.weighInWeekdays = weighInWeekdays
    }

    /// The weigh-in weekdays after a tap on `weekday`. The last chosen day stays chosen.
    public static func toggling(_ weekday: Int, in weekdays: Set<Int>) -> Set<Int> {
        guard (1...7).contains(weekday) else { return weekdays }
        var result = weekdays
        if result.contains(weekday) {
            if result.count > 1 { result.remove(weekday) }
        } else {
            result.insert(weekday)
        }
        return result
    }
}

/// One reminder to hand to the system.
public struct PlannedReminder: Hashable, Sendable {
    public var kind: ReminderKind
    /// The day it belongs to.
    public var day: DayKey
    /// The wall-clock time it fires at.
    public var hour: Int
    public var minute: Int
    /// The instant of that time in the caller's time zone.
    public var date: Date
    /// The workout of a training reminder; `nil` for a weigh-in.
    public var planDay: PlanDayRecord?
    /// `true` when the day falls in a planned lighter week.
    public var isDeload: Bool

    public init(
        kind: ReminderKind, day: DayKey, hour: Int, minute: Int, date: Date,
        planDay: PlanDayRecord? = nil, isDeload: Bool = false
    ) {
        self.kind = kind
        self.day = day
        self.hour = hour
        self.minute = minute
        self.date = date
        self.planDay = planDay
        self.isDeload = isDeload
    }

    /// The identifier of the notification request: one per kind and day.
    public var identifier: String { Self.identifierPrefix + kind.rawValue + "." + day.string }

    /// Every reminder's identifier starts with this; nothing else of the app does.
    public static let identifierPrefix = "reminder."

    /// The kind a notification identifier belongs to; `nil` for a request that is not a reminder.
    public static func kind(ofIdentifier identifier: String) -> ReminderKind? {
        ReminderKind.allCases.first { identifier.hasPrefix(identifierPrefix + $0.rawValue + ".") }
    }

    /// The day in a reminder's identifier.
    public static func day(ofIdentifier identifier: String) -> DayKey? {
        guard kind(ofIdentifier: identifier) != nil else { return nil }
        return DayKey(String(identifier.suffix(10)))
    }
}

/// The reminders of the coming days. Pure: `now` and `calendar` come from the caller.
public enum ReminderSchedule {
    /// Days planned ahead, today included.
    public static let horizonDays = 14
    /// The most requests asked for at once: two kinds in 14 days. iOS keeps 64 per app, and the rest
    /// timer needs one of them.
    public static let limit = horizonDays * ReminderKind.allCases.count
    /// Workouts looked at for the usual start time.
    public static let usualStartWindow = 8
    /// With fewer workouts than this the standard time is used.
    public static let usualStartMinimum = 4

    /// `true` when the plan has a workout day with a weekday and at least one exercise.
    public static func hasFixedDays(_ plan: PlanRecord?) -> Bool {
        plan?.orderedDays.contains { Schedule.scheduledWeekday(of: $0) != nil && !$0.items.isEmpty } ?? false
    }

    /// The reminders after `now`, soonest first.
    /// - Parameters:
    ///   - choices: What the person turned on, and when.
    ///   - plan: The active plan.
    ///   - workouts: All workouts, open and done.
    ///   - weighIns: Body measurements; only weights count.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday.
    public static func reminders(
        choices: ReminderChoices,
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        weighIns: [BodyMeasurementRecord],
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = Schedule.defaultFirstWeekday,
        limit: Int = ReminderSchedule.limit
    ) -> [PlannedReminder] {
        let gregorian = DayKey.gregorian(matching: calendar)
        let today = DayKey(now, gregorian: gregorian)
        let first = Schedule.normalizedFirstWeekday(firstWeekday)
        let startedDays = Set(workouts.map { DayKey($0.startedAt, gregorian: gregorian) })
        let finished: [(planDayID: UUID, day: DayKey)] = workouts.compactMap { workout in
            guard workout.isDone, let id = workout.planDayID else { return nil }
            return (planDayID: id, day: DayKey(workout.startedAt, gregorian: gregorian))
        }
        let weighedDays = Set(
            weighIns.filter { $0.kind == .weight }.map { DayKey($0.date, gregorian: gregorian) }
        )

        var result: [PlannedReminder] = []
        for offset in 0..<horizonDays {
            let day = today.adding(days: offset)

            if choices.trainingOn, !startedDays.contains(day), let plan {
                let week = CalendarWeek(containing: day, firstWeekday: first)
                let planDay = plan.orderedDays.first { planDay in
                    Schedule.scheduledWeekday(of: planDay) == day.weekday
                        && !planDay.items.isEmpty
                        && !finished.contains { $0.planDayID == planDay.id && week.contains($0.day) }
                }
                if let planDay,
                   var reminder = reminder(.training, on: day, minutes: choices.trainingMinutes, calendar: gregorian),
                   reminder.date > now {
                    reminder.planDay = planDay
                    reminder.isDeload = Schedule.isDeloadWeek(
                        plan: plan, now: reminder.date, calendar: gregorian, firstWeekday: first
                    )
                    result.append(reminder)
                }
            }

            if choices.weighInOn, choices.weighInWeekdays.contains(day.weekday), !weighedDays.contains(day),
               let reminder = reminder(.weighIn, on: day, minutes: choices.weighInMinutes, calendar: gregorian),
               reminder.date > now {
                result.append(reminder)
            }
        }
        let sorted = result.sorted {
            $0.date != $1.date ? $0.date < $1.date : $0.kind.rawValue < $1.kind.rawValue
        }
        return Array(sorted.prefix(max(0, limit)))
    }

    /// The first time offered for the training reminder: one hour before the usual start (the middle
    /// value of the last 8 workouts' start times), rounded to 15 minutes. With fewer than 4 workouts, 17:00.
    public static func suggestedTrainingMinutes(history: [WorkoutRecord], calendar: Calendar) -> Int {
        let gregorian = DayKey.gregorian(matching: calendar)
        let starts = history
            .filter(\.isDone)
            .sorted { $0.startedAt > $1.startedAt }
            .prefix(usualStartWindow)
            .map { workout -> Int in
                let parts = gregorian.dateComponents([.hour, .minute], from: workout.startedAt)
                return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
            .sorted()
        guard starts.count >= usualStartMinimum else { return ReminderChoices.standardTrainingMinutes }
        let middle = starts.count / 2
        let median = starts.count % 2 == 1
            ? Double(starts[middle])
            : Double(starts[middle - 1] + starts[middle]) / 2
        let rounded = Int(((median - 60) / 15).rounded()) * 15
        return min(max(rounded, 0), 24 * 60 - 15)
    }

    /// The reminder of a day at a wall-clock time. A time the clocks skip moves to the time that
    /// exists, so that the system can fire it.
    private static func reminder(
        _ kind: ReminderKind, on day: DayKey, minutes: Int, calendar: Calendar
    ) -> PlannedReminder? {
        let clamped = min(max(minutes, 0), 24 * 60 - 1)
        var components = DateComponents()
        components.year = day.year
        components.month = day.month
        components.day = day.day
        components.hour = clamped / 60
        components.minute = clamped % 60
        guard let date = calendar.date(from: components) else { return nil }
        let actual = calendar.dateComponents([.hour, .minute], from: date)
        return PlannedReminder(
            kind: kind, day: day,
            hour: actual.hour ?? clamped / 60, minute: actual.minute ?? clamped % 60,
            date: date
        )
    }
}
