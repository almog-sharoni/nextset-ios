import Foundation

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

/// The hints of the first workout. Empty for now: none ever comes.
@MainActor
enum WorkoutHints {
    /// What the user did: a hint about it is over, or never comes.
    enum Event: Sendable { case setSaved, dialMoved, listOpened }

    /// The hint to show now.
    static func current(for model: WorkoutModel) -> WorkoutHint? { nil }

    /// The model tells what happened.
    static func note(_ event: Event, for model: WorkoutModel) {}

    /// The cross: no hint comes any more.
    static func close(for model: WorkoutModel) {}
}
