import Foundation
import LiftCore

// The localized names of LiftCore's enums. One place, so that a muscle group is called the same on every
// screen. Call `displayName()` for the app's language; pass a `DisplayLanguage` in tests.

extension MuscleGroup {
    /// The name of the muscle group: "Chest", "Side delts".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .chest: return String(localized: "Chest", bundle: bundle)
        // Not "Back": that English text is the Back button, and one English text has one translation.
        case .back: return String(localized: "Back muscles", bundle: bundle)
        case .shoulders: return String(localized: "Shoulders", bundle: bundle)
        case .sideDelts: return String(localized: "Side delts", bundle: bundle)
        case .rearDelts: return String(localized: "Rear delts", bundle: bundle)
        case .biceps: return String(localized: "Biceps", bundle: bundle)
        case .triceps: return String(localized: "Triceps", bundle: bundle)
        case .forearms: return String(localized: "Forearms", bundle: bundle)
        case .quads: return String(localized: "Quads", bundle: bundle)
        case .hamstrings: return String(localized: "Hamstrings", bundle: bundle)
        case .glutes: return String(localized: "Glutes", bundle: bundle)
        case .calves: return String(localized: "Calves", bundle: bundle)
        case .abs: return String(localized: "Abs", bundle: bundle)
        case .other: return String(localized: "Other", bundle: bundle)
        }
    }
}

extension Equipment {
    /// The name of the equipment: "Machine", "Dumbbell".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .machine: return String(localized: "Machine", bundle: bundle)
        case .cable: return String(localized: "Cable", bundle: bundle)
        case .dumbbell: return String(localized: "Dumbbell", bundle: bundle)
        case .barbell: return String(localized: "Barbell", bundle: bundle)
        case .kettlebell: return String(localized: "Kettlebell", bundle: bundle)
        case .bodyweight: return String(localized: "Bodyweight", bundle: bundle)
        case .smithMachine: return String(localized: "Smith machine", bundle: bundle)
        case .band: return String(localized: "Band", bundle: bundle)
        case .other: return String(localized: "Other", bundle: bundle)
        }
    }
}

extension LoadType {
    /// The name of the load type for pickers: "Total weight", "Per hand".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .total: return String(localized: "Total weight", bundle: bundle)
        case .perHand: return String(localized: "Per hand", bundle: bundle)
        case .perLeg: return String(localized: "Per leg", bundle: bundle)
        case .platesOnly: return String(localized: "Plates only", bundle: bundle)
        case .assistance: return String(localized: "Assistance", bundle: bundle)
        }
    }

    /// The short caption shown next to a weight: "per hand", "per leg", "plates only", "assistance".
    /// `nil` for a total weight, which needs no caption.
    func shortCaption(in language: DisplayLanguage = .app) -> String? {
        let bundle = language.bundle
        switch self {
        case .total: return nil
        case .perHand: return String(localized: "per hand", bundle: bundle)
        case .perLeg: return String(localized: "per leg", bundle: bundle)
        case .platesOnly: return String(localized: "plates only", bundle: bundle)
        case .assistance: return String(localized: "assistance", bundle: bundle)
        }
    }
}

extension SetType {
    /// The name of the set type for pickers and menus: "Warm-up", "Working", "Drop", "Failure".
    /// The same texts as `SetTypeBadge.name(of:)`.
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .warmup: return String(localized: "Warm-up", bundle: bundle)
        case .working: return String(localized: "Working", bundle: bundle)
        case .drop: return String(localized: "Drop", bundle: bundle)
        case .failure: return String(localized: "Failure", bundle: bundle)
        }
    }

    /// The one-letter badge of the type: "W", "D", "F". `nil` for a working set, whose badge is its number.
    /// The same letters as `SetTypeBadge` shows.
    func badgeLetter(in language: DisplayLanguage = .app) -> String? {
        let bundle = language.bundle
        switch self {
        case .working: return nil
        case .warmup: return String(localized: "W", bundle: bundle)
        case .drop: return String(localized: "D", bundle: bundle)
        case .failure: return String(localized: "F", bundle: bundle)
        }
    }

    /// What VoiceOver calls a set of this type: "Set 2", "Working set", "Warm-up set", "Drop set",
    /// "Set to failure". The same texts as `SetTypeBadge` reads.
    /// - Parameter number: For a working set, its number among the working sets, counting from 1.
    func spokenName(number: Int? = nil, in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .working:
            if let number {
                return String(localized: "Set \(number)", bundle: bundle, locale: language.locale)
            }
            return String(localized: "Working set", bundle: bundle)
        case .warmup: return String(localized: "Warm-up set", bundle: bundle)
        case .drop: return String(localized: "Drop set", bundle: bundle)
        case .failure: return String(localized: "Set to failure", bundle: bundle)
        }
    }
}

extension CardioType {
    /// The name of the cardio type: "Walk", "Treadmill".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .walk: return String(localized: "Walk", bundle: bundle)
        case .run: return String(localized: "Run", bundle: bundle)
        case .treadmill: return String(localized: "Treadmill", bundle: bundle)
        case .bike: return String(localized: "Bike", bundle: bundle)
        case .elliptical: return String(localized: "Elliptical", bundle: bundle)
        case .stairs: return String(localized: "Stairs", bundle: bundle)
        case .rower: return String(localized: "Rower", bundle: bundle)
        case .swim: return String(localized: "Swim", bundle: bundle)
        case .other: return String(localized: "Other", bundle: bundle)
        }
    }

    /// The name to show for the `type` of a `CardioRecord`, which is either the raw value of a known type
    /// or a name the user typed. A typed name is data and is returned as it is; an empty one reads "Other".
    static func displayName(ofStoredType stored: String, in language: DisplayLanguage = .app) -> String {
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        if let known = CardioType(rawValue: trimmed) {
            return known.displayName(in: language)
        }
        return trimmed.isEmpty ? CardioType.other.displayName(in: language) : trimmed
    }
}

extension MeasurementKind {
    /// The name of the measurement: "Weight", "Waist".
    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .weight: return String(localized: "Weight", bundle: bundle)
        case .waist: return String(localized: "Waist", bundle: bundle)
        case .other: return String(localized: "Other", bundle: bundle)
        }
    }
}

extension PersonalRecordKind {
    /// The name of the record: "Heaviest weight", "Most reps at a weight", "Best estimated 1RM".
    /// - Parameter loadType: The exercise's load type. For an assistance exercise the heaviest-weight
    ///   record is the least assistance used, and is named so.
    func displayName(loadType: LoadType = .total, in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .heaviestWeight:
            if loadType.lessWeightIsProgress {
                return String(localized: "Least assistance", bundle: bundle)
            }
            return String(localized: "Heaviest weight", bundle: bundle)
        case .bestRepsAtWeight: return String(localized: "Most reps at a weight", bundle: bundle)
        case .bestE1RM: return String(localized: "Best estimated 1RM", bundle: bundle)
        }
    }
}
