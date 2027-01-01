import Foundation

// The first workout of somebody who has not finished one: Today and the widgets show it on any weekday instead of a
// rest day. Both ask here, so that they always name the same workout.

extension TodaySchedule {
    /// The plan days in week order: by the day they are planned for, "any day" workouts last, plan order within the
    /// same day.
    public var daysInWeekOrder: [PlanDayStatus] {
        days.enumerated()
            .sorted { lhs, rhs in
                switch (lhs.element.scheduledDay, rhs.element.scheduledDay) {
                case let (left?, right?): left != right ? left < right : lhs.offset < rhs.offset
                case (.some, nil): true
                case (nil, .some): false
                case (nil, nil): lhs.offset < rhs.offset
                }
            }
            .map(\.element)
    }

    /// The workout a person who never finished one starts with: the next workout, else the first of the week that has
    /// exercises; `nil` when no workout of the plan has exercises.
    ///
    /// Only meant for "never trained, nothing open"; a workout that is due today is the caller's first choice.
    public func firstWorkout(hasExercises: (PlanDayStatus) -> Bool) -> PlanDayStatus? {
        if let next, let status = days.first(where: { $0.id == next.planDay.id }), hasExercises(status) {
            return status
        }
        return daysInWeekOrder.first(where: hasExercises)
    }
}
