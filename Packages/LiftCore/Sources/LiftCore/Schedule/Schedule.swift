import Foundation

// Schedule: which workout is due, what the week looks like, what comes next (ARCHITECTURE 3.2).
//
// Rules, in one place:
//
// - A day is a local calendar day in the time zone of the `calendar` the caller passes (`DayKey`).
// - A workout belongs to the local day of its `startedAt`, even when it ends after midnight.
// - A week is seven days starting on `firstWeekday` (an app setting; Sunday by default). The value
//   of `calendar.firstWeekday` is never read.
// - A plan day is "done" in a week when a finished workout started from it belongs to a day of that
//   week. On which weekday the workout was done does not matter: any plan day can be started on
//   any day.
// - A plan day is "due today" when its weekday is today's weekday and it is not done this week.
// - A plan day without a weekday (or with a weekday outside 1…7) is an "any day" workout: it is
//   never due on a particular day, but it is part of the week and can be the next workout.

// MARK: - Week status

/// Where a plan day stands in a week.
public enum PlanDayState: String, Codable, CaseIterable, Hashable, Sendable {
    /// Not done in the week and not being logged.
    case open
    /// An open (unfinished) workout started from this plan day exists.
    case inProgress
    /// A finished workout started from this plan day belongs to the week.
    case done
}

/// One plan day and where it stands in a week.
public struct PlanDayStatus: Hashable, Sendable, Identifiable {
    /// The plan day (name, colour, weekday, exercises).
    public var planDay: PlanDayRecord
    /// Done, open or in progress.
    ///
    /// ``PlanDayState/inProgress`` wins over ``PlanDayState/done``: when the plan day was finished
    /// this week and was then started again, the open workout is what needs attention.
    /// ``isDoneThisWeek`` still says that it was finished.
    public var state: PlanDayState
    /// The open workout started from this plan day, if there is one (the newest when several
    /// exist). An open workout counts as in progress until it is finished, whenever it was started.
    public var openWorkoutID: UUID?
    /// The finished workouts of the week that were started from this plan day, oldest first.
    public var doneWorkoutIDs: [UUID]
    /// The day of the week this plan day is planned for, or `nil` for an "any day" workout.
    public var scheduledDay: DayKey?
    /// `true` when ``scheduledDay`` is today.
    public var isScheduledToday: Bool
    /// `true` when the plan day is planned for today and has not been finished this week. A workout
    /// in progress is still due.
    public var isDueToday: Bool
    /// `true` when the planned day has passed, the plan day was not finished this week and no
    /// workout from it is in progress. It can still be started.
    public var isMissed: Bool

    /// The plan day's id.
    public var id: UUID { planDay.id }

    /// The workout behind ``state``: the open workout when one is in progress, else the latest
    /// finished workout of the week, else `nil`.
    public var workoutID: UUID? { openWorkoutID ?? doneWorkoutIDs.last }

    /// `true` when at least one finished workout from this plan day belongs to the week.
    public var isDoneThisWeek: Bool { !doneWorkoutIDs.isEmpty }

    /// Creates a status. Normally produced by ``Schedule/weekStatus(plan:workouts:now:calendar:firstWeekday:)``.
    public init(
        planDay: PlanDayRecord,
        state: PlanDayState,
        openWorkoutID: UUID? = nil,
        doneWorkoutIDs: [UUID] = [],
        scheduledDay: DayKey? = nil,
        isScheduledToday: Bool = false,
        isDueToday: Bool = false,
        isMissed: Bool = false
    ) {
        self.planDay = planDay
        self.state = state
        self.openWorkoutID = openWorkoutID
        self.doneWorkoutIDs = doneWorkoutIDs
        self.scheduledDay = scheduledDay
        self.isScheduledToday = isScheduledToday
        self.isDueToday = isDueToday
        self.isMissed = isMissed
    }
}

// MARK: - Today

/// What kind of day today is, according to the plan.
public enum TodayKind: String, Codable, CaseIterable, Hashable, Sendable {
    /// At least one plan day is planned for today and not finished this week.
    case workoutDue
    /// Plan days are planned for today and all of them are already finished this week.
    case workoutDone
    /// No plan day is planned for today (also when there is no plan, or the plan has only "any day"
    /// workouts).
    case restDay
}

/// The next workout after today.
public struct UpcomingWorkout: Hashable, Sendable {
    /// The plan day that comes next.
    public var planDay: PlanDayRecord
    /// The day it is planned for, or `nil` for an "any day" workout.
    public var day: DayKey?
    /// The first instant of ``day`` in the caller's time zone, for display; `nil` when ``day`` is.
    public var date: Date?
    /// Calendar days from today to ``day`` (1 = tomorrow … 7 = today's weekday next week); `nil`
    /// when ``day`` is.
    public var daysFromToday: Int?

    /// Creates an upcoming workout. Normally produced by ``Schedule``.
    public init(planDay: PlanDayRecord, day: DayKey? = nil, date: Date? = nil, daysFromToday: Int? = nil) {
        self.planDay = planDay
        self.day = day
        self.date = date
        self.daysFromToday = daysFromToday
    }
}

/// Everything the Today screen and the widgets need from the schedule.
public struct TodaySchedule: Hashable, Sendable {
    /// Today's local day.
    public var today: DayKey
    /// The week that contains today.
    public var week: CalendarWeek
    /// Whether a workout is due, today's workouts are done, or it is a rest day.
    public var kind: TodayKind
    /// Every plan day of the active plan with its status in ``week``, in plan order.
    public var days: [PlanDayStatus]
    /// The plan days due today: a workout in progress first, then plan order. Usually one or none;
    /// a plan may put several workouts on one weekday.
    public var dueToday: [PlanDayStatus]
    /// The next workout after today, or `nil` when the plan has nothing left to offer.
    public var next: UpcomingWorkout?
    /// The training block the week falls in, when the plan uses blocks (Release 3).
    public var block: BlockStatus?

    /// The workout to open the Today screen on: the first of ``dueToday``.
    public var due: PlanDayStatus? { dueToday.first }

    /// Number of plan days finished this week.
    public var doneCount: Int { days.filter(\.isDoneThisWeek).count }

    /// Creates a schedule. Normally produced by ``Schedule/today(plan:workouts:now:calendar:firstWeekday:)``.
    public init(
        today: DayKey,
        week: CalendarWeek,
        kind: TodayKind,
        days: [PlanDayStatus],
        dueToday: [PlanDayStatus],
        next: UpcomingWorkout?,
        block: BlockStatus?
    ) {
        self.today = today
        self.week = week
        self.kind = kind
        self.days = days
        self.dueToday = dueToday
        self.next = next
        self.block = block
    }
}

// MARK: - Schedule

/// Week math for the plan: the workout due today, the next workout, the status of the week and the
/// training block. All functions are pure: they take `now` and `calendar` and never read the clock.
public enum Schedule {
    /// Weeks start on Sunday unless the user chooses otherwise (1 = Sunday, `Calendar` convention).
    public static let defaultFirstWeekday = 1

    /// Returns `firstWeekday` when it is a weekday number (1 = Sunday … 7 = Saturday), otherwise
    /// ``defaultFirstWeekday``. Every function of this module reads its `firstWeekday` through this.
    public static func normalizedFirstWeekday(_ firstWeekday: Int) -> Int {
        (1...7).contains(firstWeekday) ? firstWeekday : defaultFirstWeekday
    }

    /// The weekday a plan day is planned for, or `nil` when it is an "any day" workout: no weekday,
    /// or a stored value outside 1…7.
    public static func scheduledWeekday(of planDay: PlanDayRecord) -> Int? {
        planDay.weekday.flatMap { (1...7).contains($0) ? $0 : nil }
    }

    // MARK: Days and weeks

    /// The day a workout belongs to: the local day of its `startedAt`, also when the workout ends
    /// after midnight.
    public static func day(of workout: WorkoutRecord, calendar: Calendar) -> DayKey {
        DayKey(workout.startedAt, calendar: calendar)
    }

    /// The week that contains `now`.
    /// - Parameters:
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day `now` is.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday.
    public static func week(
        containing now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> CalendarWeek {
        CalendarWeek(containing: now, calendar: calendar, firstWeekday: firstWeekday)
    }

    /// The workouts (open or done) that belong to a day of `week`, oldest first.
    public static func workouts(
        _ workouts: [WorkoutRecord],
        in week: CalendarWeek,
        calendar: Calendar
    ) -> [WorkoutRecord] {
        let gregorian = DayKey.gregorian(matching: calendar)
        return workouts
            .filter { week.contains(DayKey($0.startedAt, gregorian: gregorian)) }
            .sorted(by: isOrderedBefore)
    }

    /// The workouts (open or done) that belong to `day`, oldest first.
    public static func workouts(
        _ workouts: [WorkoutRecord],
        on day: DayKey,
        calendar: Calendar
    ) -> [WorkoutRecord] {
        let gregorian = DayKey.gregorian(matching: calendar)
        return workouts
            .filter { DayKey($0.startedAt, gregorian: gregorian) == day }
            .sorted(by: isOrderedBefore)
    }

    // MARK: Week status

    /// The status of every plan day of `plan` in the week that contains `now`, in plan order.
    ///
    /// - A plan day is ``PlanDayState/inProgress`` when an open workout started from it exists,
    ///   whenever that workout was started (it stays open until it is finished).
    /// - Otherwise it is ``PlanDayState/done`` when a finished workout started from it belongs to a
    ///   day of the week (the local day of the workout's `startedAt`), on whatever weekday.
    /// - Otherwise it is ``PlanDayState/open``.
    ///
    /// Workouts that were not started from a plan day of `plan` are ignored. Every plan day is
    /// listed whatever today's weekday is, because any of them can be started on any day.
    /// - Parameters:
    ///   - plan: The active plan; `nil` gives an empty list.
    ///   - workouts: All workouts, open and done, in any order.
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday.
    public static func weekStatus(
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> [PlanDayStatus] {
        let context = Context(workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday)
        return context.statuses(for: plan)
    }

    // MARK: Today

    /// The schedule for today: what kind of day it is, the workouts due, the week and what is next.
    ///
    /// **Due today** means: the plan day's weekday is today's weekday and no finished workout from
    /// it belongs to the current week. So a workout finished today is no longer due, and neither is
    /// one that was done ahead of time earlier in the week. A workout in progress stays due.
    /// - Parameters:
    ///   - plan: The active plan; `nil` gives a rest day with nothing next.
    ///   - workouts: All workouts, open and done, in any order.
    ///   - now: The current time.
    ///   - calendar: The calendar whose time zone decides which day an instant belongs to.
    ///   - firstWeekday: The weekday weeks start on, 1 = Sunday … 7 = Saturday.
    public static func today(
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> TodaySchedule {
        let context = Context(workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday)
        let statuses = context.statuses(for: plan)
        let scheduledToday = statuses.filter(\.isScheduledToday)
        let due = scheduledToday.filter(\.isDueToday).stableSorted { $0.state == .inProgress ? 0 : 1 }
        let kind: TodayKind
        if scheduledToday.isEmpty {
            kind = .restDay
        } else if due.isEmpty {
            kind = .workoutDone
        } else {
            kind = .workoutDue
        }
        return TodaySchedule(
            today: context.today,
            week: context.week,
            kind: kind,
            days: statuses,
            dueToday: due,
            next: context.nextWorkout(for: plan, statuses: statuses),
            block: blockStatus(plan: plan, now: now, calendar: calendar, firstWeekday: firstWeekday)
        )
    }

    /// The workout due today: the first plan day planned for today's weekday that is not finished
    /// this week (a workout in progress first, then plan order), or `nil` when nothing is due.
    /// See ``today(plan:workouts:now:calendar:firstWeekday:)`` for the definition of "due".
    public static func dueToday(
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> PlanDayStatus? {
        today(plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday).due
    }

    /// The next workout after today, for the rest-day view ("Next: Upper B on Wednesday").
    ///
    /// It is the plan day whose planned day comes first among the next seven days (tomorrow up to
    /// today's weekday next week). An occurrence is skipped when the plan day is already finished
    /// in the week of that occurrence, for example because it was done ahead of time. Plan order
    /// breaks ties between plan days on the same weekday.
    ///
    /// Plan days with a weekday come first. Only when none of them has an occurrence left in the
    /// next seven days (normally: the plan has no plan day with a weekday) is the next workout the
    /// first "any day" plan day that is not finished this week; it has no date. The result is `nil`
    /// when the plan is empty, or has only "any day" workouts and all of them are finished this week.
    ///
    /// Workouts that were missed earlier in the week are not "next": they are shown as open (and
    /// ``PlanDayStatus/isMissed``) in the week status and can still be started.
    public static func nextWorkout(
        plan: PlanRecord?,
        workouts: [WorkoutRecord],
        now: Date,
        calendar: Calendar,
        firstWeekday: Int = defaultFirstWeekday
    ) -> UpcomingWorkout? {
        let context = Context(workouts: workouts, now: now, calendar: calendar, firstWeekday: firstWeekday)
        return context.nextWorkout(for: plan, statuses: context.statuses(for: plan))
    }

    // MARK: Internals

    /// Oldest first; workouts that started at the same instant are ordered by id so that results
    /// never depend on the order of the input.
    private static func isOrderedBefore(_ lhs: WorkoutRecord, _ rhs: WorkoutRecord) -> Bool {
        lhs.startedAt == rhs.startedAt ? lhs.id.uuidString < rhs.id.uuidString : lhs.startedAt < rhs.startedAt
    }

    /// The workouts indexed once per call, so that every plan day is answered without rescanning.
    private struct Context {
        let today: DayKey
        let week: CalendarWeek
        let firstWeekday: Int
        let calendar: Calendar
        /// Newest open workout per plan day.
        private var openByPlanDay: [UUID: UUID] = [:]
        /// Finished workouts per plan day, oldest first, with the day each belongs to.
        private var doneByPlanDay: [UUID: [(day: DayKey, id: UUID)]] = [:]

        init(workouts: [WorkoutRecord], now: Date, calendar: Calendar, firstWeekday: Int) {
            let gregorian = DayKey.gregorian(matching: calendar)
            self.calendar = gregorian
            self.firstWeekday = Schedule.normalizedFirstWeekday(firstWeekday)
            today = DayKey(now, gregorian: gregorian)
            week = CalendarWeek(containing: today, firstWeekday: self.firstWeekday)
            for workout in workouts.sorted(by: Schedule.isOrderedBefore) {
                guard let planDayID = workout.planDayID else { continue }
                if workout.isDone {
                    let day = DayKey(workout.startedAt, gregorian: gregorian)
                    doneByPlanDay[planDayID, default: []].append((day, workout.id))
                } else {
                    // Sorted oldest first, so the last one written is the newest.
                    openByPlanDay[planDayID] = workout.id
                }
            }
        }

        func doneWorkoutIDs(planDayID: UUID, in week: CalendarWeek) -> [UUID] {
            (doneByPlanDay[planDayID] ?? []).filter { week.contains($0.day) }.map(\.id)
        }

        func statuses(for plan: PlanRecord?) -> [PlanDayStatus] {
            (plan?.orderedDays ?? []).map(status(for:))
        }

        func status(for planDay: PlanDayRecord) -> PlanDayStatus {
            let openID = openByPlanDay[planDay.id]
            let doneIDs = doneWorkoutIDs(planDayID: planDay.id, in: week)
            let scheduledDay = Schedule.scheduledWeekday(of: planDay).flatMap(week.day(forWeekday:))
            let state: PlanDayState = openID != nil ? .inProgress : (doneIDs.isEmpty ? .open : .done)
            let isScheduledToday = scheduledDay == today
            return PlanDayStatus(
                planDay: planDay,
                state: state,
                openWorkoutID: openID,
                doneWorkoutIDs: doneIDs,
                scheduledDay: scheduledDay,
                isScheduledToday: isScheduledToday,
                isDueToday: isScheduledToday && doneIDs.isEmpty,
                isMissed: state == .open && scheduledDay.map { $0 < today } == true
            )
        }

        func nextWorkout(for plan: PlanRecord?, statuses: [PlanDayStatus]) -> UpcomingWorkout? {
            let datedPlanDays = (plan?.orderedDays ?? []).filter { Schedule.scheduledWeekday(of: $0) != nil }
            if !datedPlanDays.isEmpty {
                for offset in 1...7 {
                    let day = today.adding(days: offset)
                    let weekOfDay = CalendarWeek(containing: day, firstWeekday: firstWeekday)
                    for planDay in datedPlanDays where Schedule.scheduledWeekday(of: planDay) == day.weekday {
                        guard doneWorkoutIDs(planDayID: planDay.id, in: weekOfDay).isEmpty else { continue }
                        return UpcomingWorkout(
                            planDay: planDay,
                            day: day,
                            date: day.startDate(in: calendar),
                            daysFromToday: offset
                        )
                    }
                }
            }
            // No dated occurrence: offer the first "any day" workout that is still to do this week.
            return statuses
                .first { $0.scheduledDay == nil && !$0.isDoneThisWeek }
                .map { UpcomingWorkout(planDay: $0.planDay) }
        }
    }
}
