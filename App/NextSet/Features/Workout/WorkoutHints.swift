import Foundation
import LiftCore
import LiftData

/// One line of help on the block (contract 9).
struct WorkoutHint: Equatable, Identifiable, Sendable {
    enum Place: Equatable, Sendable {
        /// At the foot of the block while lifting, with a cross.
        case foot
        /// Under the clock, with the first question; it goes by itself and has no cross.
        case clock
    }

    /// 1 to 3 as in the contract; 4 is the line of the question.
    let id: Int
    let text: String
    var place = Place.foot

    var identifier: String { place == .foot ? "hint.\(id)" : "workout.line" }
}

/// The hints of the first workout: three lines at the foot of the block and one with the first question, each once.
/// Nothing waits for them, and the cross of one ends all of them. What the lifter did before a hint came counts: it
/// never comes. Who has workouts already gets only the second one and the line of the question.
@MainActor
enum WorkoutHints {
    /// What the user did: a hint about it is over, or never comes.
    enum Event: Sendable { case setSaved, dialMoved, listOpened }

    static let firstSet = 1, slide = 2, list = 3, question = 4

    /// Tests of the app run without hints unless they ask for them.
    static var isSuppressed = isSuppressed(arguments: ProcessInfo.processInfo.arguments)

    nonisolated static func isSuppressed(arguments: [String]) -> Bool {
        arguments.contains("-uiTesting") && !arguments.contains("-uiTestingHints")
    }

    /// The hint to show now.
    static func current(for model: WorkoutModel) -> WorkoutHint? {
        let settings = model.services.settings
        guard !isSuppressed, !settings.workoutHintsOff, let workout = model.workout, !workout.isAllDone else { return nil }
        let seen = seen(for: model)
        switch model.printPhase {
        case .resting:
            // With the first question, and only as long as it stands.
            guard !seen.contains(question), model.question != nil else { return nil }
            return WorkoutHint(id: question, text: WorkoutText.hintQuestion(), place: .clock)
        case .lifting:
            guard model.currentSet != nil,
                  let id = next(
                      seen: seen, doneInWorkout: workout.exercises.flatMap(\.sets).count(where: \.isDone),
                      doneInExercise: model.currentEntry?.sets.count(where: \.isDone) ?? 0
                  )
            else { return nil }
            return WorkoutHint(id: id, text: text(id))
        case .full:
            return nil
        }
    }

    /// Which hint belongs to this place of the workout: the first set of all, the second set of an exercise, or the first
    /// set of a further exercise.
    nonisolated static func next(seen: Set<Int>, doneInWorkout: Int, doneInExercise: Int) -> Int? {
        let id = doneInWorkout == 0 ? 1 : doneInExercise == 0 ? 3 : 2
        return seen.contains(id) ? nil : id
    }

    /// The model tells what happened.
    static func note(_ event: Event, for model: WorkoutModel) {
        var seen = seen(for: model)
        switch event {
        case .dialMoved:
            seen.insert(slide)
        case .listOpened:
            // A page opened from the screen ("Change a set") is not the list.
            guard model.listPath.isEmpty else { return }
            seen.insert(list)
        case .setSaved:
            let entries = model.workout?.exercises ?? []
            let done = entries.flatMap(\.sets).filter(\.isDone)
            if !done.isEmpty { seen.insert(firstSet) }
            if done.count >= 2 { seen.insert(slide) }
            if entries.count(where: { $0.sets.contains(where: \.isDone) }) >= 2 { seen.insert(list) }
            // The question of the first set has had its time when a second one is asked about.
            if done.count(where: { $0.type != .warmup && $0.type != .failure && $0.reps != 0 }) >= 2 { seen.insert(question) }
        }
        let settings = model.services.settings
        if settings.workoutHintsSeen.map(Set.init) != seen { settings.workoutHintsSeen = Array(seen) }
    }

    /// The cross: no hint comes any more.
    static func close(for model: WorkoutModel) {
        model.services.settings.workoutHintsOff = true
    }

    /// "Show the hints again" of the page How it works.
    static func showAgain(_ settings: SharedSettings) {
        settings.workoutHintsSeen = []
        settings.workoutHintsOff = false
    }

    private static func text(_ id: Int) -> String {
        switch id {
        case firstSet: WorkoutText.hintFirstSet()
        case slide: WorkoutText.hintSlide()
        default: WorkoutText.hintList()
        }
    }

    /// What is over. Before anything was written down, somebody with finished workouts knows the first and the third.
    private static func seen(for model: WorkoutModel) -> Set<Int> {
        if let stored = model.services.settings.workoutHintsSeen { return Set(stored) }
        let hasWorkouts = !((try? model.services.workouts.history()) ?? []).isEmpty
        return hasWorkouts ? [firstSet, list] : []
    }
}
