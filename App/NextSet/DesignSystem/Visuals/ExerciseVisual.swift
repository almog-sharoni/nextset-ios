import BodyMapKit
import Foundation
import LiftCore
import MotionKit

/// Which picture an exercise gets: the figure of its movement, or the muscle badge when it has none.
///
/// ```swift
/// let visual = ExerciseVisual(exercise)              // an ExerciseRecord
/// ExerciseThumbnail(visual)                          // a list row
/// if let movement = visual.movement {                // the detail screen
///     ExerciseFigureView(movement: movement, name: exercise.name)
/// }
/// ```
///
/// A seeded exercise always shows its own movement. An own exercise shows the one the user picked
/// (`ExerciseRecord.movementID`); without a choice, or with an id this version does not know, it shows the badge.
/// A screen needs no `import MotionKit` for any of this.
struct ExerciseVisual: Sendable {
    /// The moving figure; `nil` for an exercise that has only a badge.
    let movement: Movement?
    /// The muscles the exercise is for, and the ones that help.
    let focus: MuscleFocus

    init(_ exercise: ExerciseRecord) {
        self.init(exerciseID: exercise.id, movementID: exercise.movementID, group: exercise.muscleGroup)
    }

    /// - Parameters:
    ///   - exerciseID: The exercise; `nil` when it is not saved yet.
    ///   - movementID: The figure the user picked (`ExerciseRecord.movementID`).
    ///   - group: The muscle group, for an exercise without a figure.
    init(exerciseID: UUID?, movementID: String?, group: MuscleGroup) {
        movement = exerciseID.flatMap { Self.byExercise[$0] } ?? movementID.flatMap { Self.byID[$0] }
        focus = movement.map { MuscleFocus($0.muscles) } ?? .of(exerciseID: exerciseID, group: group)
    }

    /// The badge of a muscle group.
    init(group: MuscleGroup) {
        self.init(exerciseID: nil, movementID: nil, group: group)
    }

    init(_ movement: Movement) {
        self.movement = movement
        focus = MuscleFocus(movement.muscles)
    }

    /// Every figure a user can pick for an own exercise, in catalogue order. Store `movement.id` in
    /// `ExerciseRecord.movementID`; show `movement.name`.
    static var choices: [Movement] { Movement.all }

    /// Builds the library of movements (some hundredths of a second). The app calls it once at launch, away from the main
    /// thread, so that the first list does not wait for it.
    static func warmUp() {
        _ = byExercise.count + byID.count
    }

    private static let byID = Dictionary(Movement.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    private static let byExercise = Dictionary(
        Movement.all.compactMap { movement in movement.exerciseID.map { ($0, movement) } },
        uniquingKeysWith: { first, _ in first }
    )
}

// MARK: - Muscle names

extension Muscle {
    /// The name of the muscle: "Lats", "Side delts".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .lats: return String(localized: "Lats", bundle: bundle)
        case .midBack: return String(localized: "Middle back", bundle: bundle)
        case .traps: return String(localized: "Traps", bundle: bundle)
        case .lowerBack: return String(localized: "Lower back", bundle: bundle)
        case .frontDelts: return String(localized: "Front delts", bundle: bundle)
        case .chest, .sideDelts, .rearDelts, .biceps, .triceps, .forearms, .abs, .glutes, .quads, .hamstrings, .calves:
            return group.displayName(in: language)
        }
    }
}

extension BodyMuscle {
    /// The name of the region on the muscle map: "Lats", "Upper back".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .lats: return String(localized: "Lats", bundle: bundle)
        case .upperBack: return String(localized: "Upper back", bundle: bundle)
        case .lowerBack: return String(localized: "Lower back", bundle: bundle)
        case .frontDelts: return String(localized: "Front delts", bundle: bundle)
        case .chest, .sideDelts, .rearDelts, .biceps, .triceps, .forearms, .abs, .glutes, .quads, .hamstrings, .calves:
            return group.displayName(in: language)
        }
    }
}

/// Sentences about muscles, for screens and for VoiceOver.
enum MuscleText {
    /// "Lats, upper back" as a list of the language.
    static func list(_ muscles: [BodyMuscle], language: DisplayLanguage = .app) -> String {
        muscles.map { $0.displayName(in: language) }.formatted(.list(type: .and, width: .narrow).locale(language.locale))
    }

    /// "Leg Press. Main muscles: Quads, Glutes. Also working: Hamstrings." `name` is data and stays as entered.
    static func description(of name: String, focus: MuscleFocus, language: DisplayLanguage = .app) -> String {
        guard !focus.main.isEmpty else { return name }
        let main = list(focus.main, language: language)
        guard !focus.helping.isEmpty else {
            return String(localized: "\(name). Main muscles: \(main).", bundle: language.bundle)
        }
        let helping = list(focus.helping, language: language)
        return String(localized: "\(name). Main muscles: \(main). Also working: \(helping).", bundle: language.bundle)
    }
}
