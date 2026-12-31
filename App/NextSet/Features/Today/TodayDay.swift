import Foundation
import LiftCore
import LiftData

/// Which of the states of Today a ``TodayContent`` is, and the things the screen shows in it.
struct TodayDay {
    enum State: Equatable, Sendable {
        /// No plan, none active, or an empty one.
        case noPlan(hasOtherPlans: Bool)
        case open
        case due
        case doneToday
        case rest
        case weekDone
    }

    let content: TodayContent

    init(_ content: TodayContent) {
        self.content = content
    }

    var state: State {
        switch content.mode {
        case .noPlan, .noActivePlan:
            return .noPlan(hasOtherPlans: content.planCount > 0)
        case .emptyPlan:
            return .noPlan(hasOtherPlans: content.planCount > 1)
        case .resume:
            return .open
        case .due:
            return .due
        case .doneToday, .restDay:
            if !content.schedule.days.isEmpty, content.schedule.days.allSatisfy(\.isDoneThisWeek) {
                return .weekDone
            }
            return content.mode == .doneToday ? .doneToday : .rest
        }
    }

    /// The colours of the screen: of the workout that is due or open, petrol otherwise.
    var colors: WorkoutColors {
        switch state {
        case .open: return WorkoutColors(hex: content.openWorkout?.colorHex ?? "")
        case .due: return WorkoutColors(hex: content.dueStatus?.planDay.colorHex ?? "")
        default: return .petrol
        }
    }

    var isWithoutPlan: Bool {
        if case .noPlan = state { true } else { false }
    }

    var exercisesByID: [UUID: ExerciseRecord] {
        Dictionary(content.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    // MARK: Plan days

    /// Exercises and usual minutes of a plan day; minutes are `nil` when nothing can be said.
    func size(of planDayID: UUID) -> (exercises: Int, sets: Int, minutes: Int?) {
        guard let preview = content.preview(of: planDayID) else { return (0, 0, nil) }
        let minutes = UsualDuration.of(
            planDay: preview.planDay,
            history: content.history,
            now: content.now
        )?.minutes
        return (preview.items.count, preview.items.reduce(0) { $0 + $1.entry.sets.count }, minutes)
    }

    /// The finished workout of today, the last one.
    var workoutOfToday: WorkoutRecord? {
        content.history
            .filter { DayKey($0.startedAt, calendar: .current) == content.schedule.today }
            .max { $0.startedAt < $1.startedAt }
    }

    // MARK: Open workout

    /// Working sets done and planned; warm-ups are not counted.
    var openSets: (done: Int, all: Int) {
        let sets = content.openWorkout?.exercises.flatMap(\.sets).filter { $0.type != .warmup } ?? []
        return (sets.filter { $0.completedAt != nil }.count, sets.count)
    }

    /// The exercise that goes on, and its first set that is not done.
    var nextOfOpenWorkout: (entry: WorkoutExerciseRecord, set: SetRecord?, number: Int)? {
        guard let workout = content.openWorkout else { return nil }
        let entries = workout.exercises.sorted { $0.order < $1.order }
        for entry in entries {
            let sets = entry.sets.sorted { $0.order < $1.order }
            if let index = sets.firstIndex(where: { $0.completedAt == nil }) {
                let number = sets[...index].filter { $0.type != .warmup }.count
                return (entry, sets[index], max(number, 1))
            }
        }
        return entries.last.map { ($0, nil, 0) }
    }

    // MARK: News

    /// The one line between the stage and the button of a workout that is due.
    enum News: Equatable {
        case easy
        case deload
        case firstWorkout
        case increase(name: String, weightKg: Double, suggestion: Suggestion)
        case same
    }

    var news: News? {
        guard let preview = content.duePreview, !preview.items.isEmpty else { return nil }
        if content.notFeelingWell { return .easy }
        if content.isDeload { return .deload }
        if content.history.isEmpty { return .firstWorkout }
        let highlight = DayHighlight.of(
            entries: preview.items.map(\.entry),
            planDayID: preview.planDay.id,
            exercises: content.exercises,
            history: content.history,
            now: content.now
        )
        if case let .increaseDue(exerciseID, weightKg, _)? = highlight,
           let item = preview.items.first(where: { $0.exercise.id == exerciseID }),
           let suggestion = item.suggestion {
            return .increase(name: item.exercise.name, weightKg: weightKg, suggestion: suggestion)
        }
        return .same
    }
}

extension TodayContent {
    /// `true` when the last backup is more than 30 days old, or there is none and the first workout is.
    func isBackupOverdue(lastExport: Date?, calendar: Calendar = .current) -> Bool {
        switch BackupReminder(lastExport: lastExport, now: now, calendar: calendar) {
        case .old: return true
        case .none: return false
        case .never:
            guard let first = history.map(\.startedAt).min() else { return false }
            return BackupReminder(lastExport: first, now: now, calendar: calendar) == .old
        }
    }
}
