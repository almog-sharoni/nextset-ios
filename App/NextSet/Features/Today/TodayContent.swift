import Foundation
import LiftCore
import LiftData

/// Everything the Today screen shows, read from the stores in one go (docs/DESIGN.md 4.1).
///
/// The value is a snapshot: the screen reads it again whenever a store changes
/// (`services.changes`), a setting it depends on changes, or a new day starts. Nothing in here is
/// invented: the week comes from LiftCore `Schedule`, the exercises of a workout from
/// `WorkoutStore.previews`, which builds exactly the workout that **Start** would store.
///
/// ```swift
/// let content = try TodayController(services: services).load()
/// switch content.mode { … }
/// ```
struct TodayContent: Equatable, Sendable {
    /// What the screen is about.
    enum Mode: String, Equatable, Sendable, CaseIterable {
        /// The store has no plan at all.
        case noPlan
        /// There are plans, and none of them is active.
        case noActivePlan
        /// The active plan has no workout day.
        case emptyPlan
        /// A workout is open: the screen offers to go on with it.
        case resume
        /// A workout is planned for today and not done this week.
        case due
        /// Everything planned for today is already done this week.
        case doneToday
        /// Nothing is planned for today.
        case restDay
    }

    /// The moment the content was read at.
    var now: Date
    /// The active plan; `nil` when none is active.
    var plan: PlanRecord?
    /// How many plans the store holds.
    var planCount: Int
    /// The week and today, from LiftCore.
    var schedule: TodaySchedule
    /// The open workout, if there is one.
    var openWorkout: WorkoutRecord?
    /// What starting each day of the active plan would give, in plan order.
    var previews: [PlanDayPreview]
    /// `true` in a planned lighter week of the active plan.
    var isDeload: Bool
    /// The "not feeling well" switch the previews were computed with.
    var notFeelingWell: Bool
    /// `true` when a body weight was logged today.
    var hasWeighInToday: Bool
    /// The cardio entries of today that are not part of a workout, oldest first.
    var cardioToday: [CardioRecord]
    /// The finished workouts, for the minutes of a day, the news line and "done today".
    var history: [WorkoutRecord] = []
    /// The exercise library.
    var exercises: [ExerciseRecord] = []

    /// What the screen is about. An open workout wins over everything else: it is what needs attention.
    var mode: Mode {
        if openWorkout != nil {
            return .resume
        }
        guard let plan else {
            return planCount == 0 ? .noPlan : .noActivePlan
        }
        if plan.days.isEmpty {
            return .emptyPlan
        }
        switch schedule.kind {
        case .workoutDue: return dueStatus == nil ? .restDay : .due
        case .workoutDone: return .doneToday
        case .restDay: return .restDay
        }
    }

    /// The plan days of the week in week order: by the day they are planned for, "any day" workouts
    /// last, plan order within the same day.
    var weekDays: [PlanDayStatus] {
        schedule.days.enumerated()
            .sorted { lhs, rhs in
                switch (lhs.element.scheduledDay, rhs.element.scheduledDay) {
                case let (left?, right?):
                    return left != right ? left < right : lhs.offset < rhs.offset
                case (.some, nil):
                    return true
                case (nil, .some):
                    return false
                case (nil, nil):
                    return lhs.offset < rhs.offset
                }
            }
            .map(\.element)
    }

    /// The workout to start today: the first plan day that is planned for today, not done this week
    /// and not being logged.
    var dueStatus: PlanDayStatus? {
        schedule.dueToday.first { $0.state == .open }
    }

    /// The preview of ``dueStatus``.
    var duePreview: PlanDayPreview? {
        dueStatus.flatMap { preview(of: $0.id) }
    }

    /// The plan days that were not done this week and are not being logged, in week order: what a
    /// rest day offers to start instead.
    var startable: [PlanDayStatus] {
        weekDays.filter { $0.state == .open }
    }

    /// Where a plan day stands this week; `nil` when it is not part of the active plan.
    func status(of planDayID: UUID) -> PlanDayStatus? {
        schedule.days.first { $0.id == planDayID }
    }

    /// What starting a plan day would give; `nil` when it is not part of the active plan.
    func preview(of planDayID: UUID) -> PlanDayPreview? {
        previews.first { $0.id == planDayID }
    }

    /// Rule 7: the first suggestion of a workout that goes beyond the recommended number of increases;
    /// `nil` when the workout stays within it.
    static func increaseBeyondRecommendation(in preview: PlanDayPreview) -> Suggestion? {
        preview.items.compactMap(\.suggestion).first(where: \.exceedsRecommendedIncreases)
    }

    /// The number of sets of a workout, of every type.
    static func setCount(of workout: WorkoutRecord) -> Int {
        workout.exercises.reduce(0) { $0 + $1.sets.count }
    }
}

/// Reads and changes what the Today screen is about. The view calls it; the unit tests call it with
/// an in-memory store and a fixed clock.
@MainActor
struct TodayController {
    /// What happened to "start today's workout" (the deep link, the widget, Siri).
    enum StartOutcome: Equatable, Sendable {
        /// A workout was open already: it is brought to the front.
        case resumed(UUID)
        /// The workout due today was started.
        case started(UUID)
        /// Nothing is due today: nothing was started.
        case nothingDue
    }

    /// The stores, the settings and the clock.
    let services: AppServices
    /// Decides where a day starts and which weekday it is.
    var calendar: Calendar = .current

    /// Reads the content for the current moment (`services.now()`).
    /// - Throws: The error of the store that could not be read.
    func load() throws(StoreError) -> TodayContent {
        let now = services.now()
        let firstWeekday = services.settings.firstWeekday
        let notFeelingWell = services.settings.notFeelingWell
        let workouts = services.workouts

        let plan = try services.plans.activePlan()
        let planCount = try services.plans.plans().count

        let open = try workouts.openWorkout()
        let history = try workouts.history()
        var all = history
        if let open {
            all.append(open)
        }
        let schedule = Schedule.today(
            plan: plan,
            workouts: all,
            now: now,
            calendar: calendar,
            firstWeekday: firstWeekday
        )
        let isDeload = Schedule.isDeloadWeek(plan: plan, now: now, calendar: calendar, firstWeekday: firstWeekday)

        var previews: [PlanDayPreview] = []
        if let plan {
            previews = try workouts.previews(
                plan: plan.id,
                notFeelingWell: notFeelingWell,
                isDeload: isDeload,
                now: now
            )
        }

        let today = DayKey(now, calendar: calendar)
        let weights = try services.body.measurements(kind: .weight)
        let hasWeighInToday = weights.contains { DayKey($0.date, calendar: calendar) == today }
        let cardio = try workouts.standaloneCardio()
        let cardioToday = cardio.filter { DayKey($0.date, calendar: calendar) == today }

        return TodayContent(
            now: now,
            plan: plan,
            planCount: planCount,
            schedule: schedule,
            openWorkout: open,
            previews: previews,
            isDeload: isDeload,
            notFeelingWell: notFeelingWell,
            hasWeighInToday: hasWeighInToday,
            cardioToday: cardioToday,
            history: history,
            exercises: try services.exercises.exercises(archived: .all)
        )
    }

    /// Starts the workout of a plan day now, with the "not feeling well" switch of the settings and
    /// the lighter week of the active plan. The shell presents the new workout by itself.
    /// - Returns: The new open workout.
    /// - Throws: `StoreError.openWorkoutExists` when a workout is open, `StoreError.notFound` when the
    ///   plan day is gone.
    @discardableResult
    func start(planDay planDayID: UUID) throws(StoreError) -> WorkoutRecord {
        let now = services.now()
        let plan = try services.plans.activePlan()
        let isDeload = Schedule.isDeloadWeek(
            plan: plan,
            now: now,
            calendar: calendar,
            firstWeekday: services.settings.firstWeekday
        )
        return try services.workouts.start(
            planDay: planDayID,
            notFeelingWell: services.settings.notFeelingWell,
            isDeload: isDeload,
            now: now
        )
    }

    /// "Start today's workout": goes on with the open workout when there is one, otherwise starts the
    /// workout that is due today. On a rest day nothing is started.
    func startTodaysWorkout() throws(StoreError) -> StartOutcome {
        let content = try load()
        if let open = content.openWorkout {
            return .resumed(open.id)
        }
        guard let due = content.dueStatus else {
            return .nothingDue
        }
        return .started(try start(planDay: due.id).id)
    }
}
