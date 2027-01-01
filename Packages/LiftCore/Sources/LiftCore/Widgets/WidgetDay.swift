import Foundation

/// What one day looks like on a widget, worked out from a ``WidgetSnapshot`` with the rules of the Today screen
/// (``Schedule``).
public struct WidgetDay: Hashable, Sendable {
    /// The state of Today. The order of the cases is the order of precedence of the app.
    public enum State: Hashable, Sendable {
        case noPlan
        case open(WidgetSnapshot.Open)
        case due(WidgetSnapshot.Day)
        /// The workouts of today are done; the last one finished today, and what comes next.
        case done(WidgetSnapshot.Finished?, next: Next?)
        case rest(next: Next?)
        case weekDone(next: Next?)
    }

    /// The next workout after this day.
    public struct Next: Hashable, Sendable {
        public var day: WidgetSnapshot.Day
        /// `nil` for a workout for any day.
        public var weekday: Int?
        public var isTomorrow: Bool

        public init(day: WidgetSnapshot.Day, weekday: Int?, isTomorrow: Bool) {
            self.day = day
            self.weekday = weekday
            self.isTomorrow = isTomorrow
        }
    }

    /// One workout of the week.
    public struct WeekItem: Hashable, Sendable, Identifiable {
        public var day: WidgetSnapshot.Day
        public var isDone: Bool
        /// The workout that is open, whatever day it is planned for and whether it was done before.
        public var isOpen: Bool
        /// Planned for this day and not done.
        public var isToday: Bool
        /// Planned for an earlier day of this week and not done, on or after the day of the first finished workout.
        public var isMissed: Bool

        public var id: UUID { day.id }

        public init(day: WidgetSnapshot.Day, isDone: Bool, isOpen: Bool, isToday: Bool, isMissed: Bool) {
            self.day = day
            self.isDone = isDone
            self.isOpen = isOpen
            self.isToday = isToday
            self.isMissed = isMissed
        }
    }

    public var state: State
    /// The workouts of the week in week order; empty without a plan.
    public var week: [WeekItem]

    public var doneCount: Int { week.count(where: \.isDone) }

    public init(state: State, week: [WeekItem]) {
        self.state = state
        self.week = week
    }

    public init(_ snapshot: WidgetSnapshot, at now: Date, calendar: Calendar) {
        let plan = snapshot.days.isEmpty ? nil : PlanRecord(
            name: "",
            isActive: true,
            days: snapshot.days.map {
                PlanDayRecord(
                    id: $0.id, name: $0.name, weekday: $0.weekday, colorHex: $0.colorHex, sortOrder: $0.sortOrder,
                    updatedAt: .distantPast
                )
            },
            updatedAt: .distantPast
        )
        var workouts = snapshot.finished
            // A workout that starts after this day says nothing about it.
            .filter { DayKey($0.startedAt, calendar: calendar) <= DayKey(now, calendar: calendar) }
            .map {
                WorkoutRecord(
                    planDayID: $0.planDayID, name: $0.name, colorHex: $0.colorHex, startedAt: $0.startedAt,
                    endedAt: $0.startedAt, status: .done, updatedAt: $0.startedAt
                )
            }
        if let open = snapshot.open {
            workouts.append(WorkoutRecord(
                planDayID: open.planDayID, name: open.name, colorHex: open.colorHex, startedAt: open.startedAt,
                updatedAt: open.startedAt
            ))
        }
        let schedule = Schedule.today(
            plan: plan, workouts: workouts, now: now, calendar: calendar, firstWeekday: snapshot.firstWeekday
        )
        let byID = Dictionary(snapshot.days.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        let neverTrained = snapshot.neverTrained == true
        // Before the first finished workout nothing was missed.
        let firstDay = snapshot.firstWorkoutAt.map { DayKey($0, calendar: calendar) }
        week = schedule.daysInWeekOrder
            .compactMap { status in
                byID[status.id].map {
                    let isOpen = status.state == .inProgress
                    let waits = !isOpen && !status.isDoneThisWeek
                    return WeekItem(
                        day: $0,
                        isDone: status.isDoneThisWeek,
                        isOpen: isOpen,
                        isToday: waits && status.isScheduledToday,
                        isMissed: waits && !status.isScheduledToday && !neverTrained
                            && status.scheduledDay.map { day in
                                day < schedule.today && firstDay.map { day >= $0 } ?? true
                            } == true
                    )
                }
            }

        let next: Next? = schedule.next.flatMap { upcoming in
            byID[upcoming.planDay.id].map {
                Next(day: $0, weekday: upcoming.day?.weekday, isTomorrow: upcoming.daysFromToday == 1)
            }
        }
        let due = schedule.dueToday.first { $0.state == .open }.flatMap { byID[$0.id] }

        if let open = snapshot.open {
            state = .open(open)
        } else if plan == nil {
            state = .noPlan
        } else if schedule.kind == .workoutDue, let due {
            state = .due(due)
        } else if neverTrained, let first = schedule.firstWorkout(hasExercises: { (byID[$0.id]?.exercises ?? 0) > 0 })
            .flatMap({ byID[$0.id] }) {
            // Nobody who has not trained yet is told to rest.
            state = .due(first)
        } else if !week.isEmpty, week.allSatisfy(\.isDone) {
            state = .weekDone(next: next)
        } else if schedule.kind == .workoutDone {
            let today = schedule.today
            let last = snapshot.finished
                .filter { DayKey($0.startedAt, calendar: calendar) == today }
                .max { $0.startedAt < $1.startedAt }
            state = .done(last, next: next)
        } else {
            state = .rest(next: next)
        }
    }

    /// The moments a timeline needs: now and the start of each of the following days.
    public static func timelineDates(from now: Date, calendar: Calendar, days: Int = 7) -> [Date] {
        let today = DayKey(now, calendar: calendar)
        let midnights = (1...max(days, 1)).map { today.adding(days: $0).startDate(in: calendar) }
        return [now] + midnights.filter { $0 > now }
    }
}
