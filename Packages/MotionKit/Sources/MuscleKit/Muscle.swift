import LiftCore

/// The muscles the drawings can show. Finer than `MuscleGroup`: a pulldown works the lats, not the whole "back".
public enum Muscle: String, CaseIterable, Sendable, Hashable {
    case chest, lats, midBack, traps, lowerBack, frontDelts, sideDelts, rearDelts
    case biceps, triceps, forearms, abs, glutes, quads, hamstrings, calves

    /// The group of the exercise catalogue that counts this muscle.
    public var group: MuscleGroup {
        switch self {
        case .chest: .chest
        case .lats, .midBack, .traps, .lowerBack: .back
        case .frontDelts: .shoulders
        case .sideDelts: .sideDelts
        case .rearDelts: .rearDelts
        case .biceps: .biceps
        case .triceps: .triceps
        case .forearms: .forearms
        case .abs: .abs
        case .glutes: .glutes
        case .quads: .quads
        case .hamstrings: .hamstrings
        case .calves: .calves
        }
    }
}
