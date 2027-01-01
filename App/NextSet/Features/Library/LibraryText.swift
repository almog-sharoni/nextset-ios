import Foundation
import LiftCore

/// The texts of the library that are put together from data.
enum LibraryText {
    /// The line under an exercise name: "Machine · per hand", with the muscle group in front when the
    /// list is not grouped by it ("Chest · Machine · per hand"). A load type of total adds nothing.
    static func caption(
        of exercise: ExerciseRecord,
        showsMuscleGroup: Bool,
        language: DisplayLanguage = .app
    ) -> String {
        var parts: [String] = []
        if showsMuscleGroup {
            parts.append(exercise.muscleGroup.displayName(in: language))
        }
        parts.append(exercise.equipment.displayName(in: language))
        if let loadType = exercise.loadType.shortCaption(in: language) {
            parts.append(loadType)
        }
        return parts.joined(separator: " · ")
    }

    /// What "Weight means" shows for a load type: "All of it", "In each hand".
    static func weightMeans(_ loadType: LoadType, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch loadType {
        case .total: return String(localized: "All of it", bundle: bundle)
        case .perHand: return String(localized: "In each hand", bundle: bundle)
        case .perLeg: return String(localized: "On each leg", bundle: bundle)
        case .platesOnly: return String(localized: "Plates only", bundle: bundle)
        case .assistance: return String(localized: "Help from the machine", bundle: bundle)
        }
    }

    /// "Last 40 kg × 12" for every exercise that has been done: the top weight of the last time and the reps of the
    /// first set at it.
    static func lastLines(
        of exercises: [ExerciseRecord], history: [WorkoutRecord], unit: WeightUnit, language: DisplayLanguage = .app
    ) -> [UUID: String] {
        let done = Set(history.flatMap { workout in workout.exercises.map(\.exerciseID) })
        var lines: [UUID: String] = [:]
        for exercise in exercises where done.contains(exercise.id) {
            guard let last = History.lastResult(
                of: exercise.id, planDayID: nil, loadType: exercise.loadType, in: history, before: .distantFuture
            ) else { continue }
            let value = WorkoutWords.result(
                weightKg: last.topWeightKg, reps: last.repsAtTopWeight.first ?? nil,
                isBodyweight: exercise.equipment == .bodyweight, isHelp: exercise.loadType == .assistance, unit: unit, language: language
            )
            lines[exercise.id] = String(localized: "Last \(value)", bundle: language.bundle)
        }
        return lines
    }

    /// One line that says how the weight of a load type is counted.
    static func explanation(of loadType: LoadType, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch loadType {
        case .total:
            return String(localized: "The whole weight you move, as the machine or the bar shows it.", bundle: bundle)
        case .perHand:
            return String(localized: "The weight in one hand, not in both together.", bundle: bundle)
        case .perLeg:
            return String(localized: "The weight for one leg, not for both together.", bundle: bundle)
        case .platesOnly:
            return String(localized: "Only the plates you load, without the machine or the bar.", bundle: bundle)
        case .assistance:
            return String(localized: "The weight that helps you. Less weight is progress.", bundle: bundle)
        }
    }

    /// A rest time as the editor shows it: `"2:00"`, or "No rest timer" for zero.
    static func rest(seconds: Int, language: DisplayLanguage = .app) -> String {
        guard seconds > 0 else {
            return String(localized: "No rest timer", bundle: language.bundle)
        }
        return DurationText.clock(TimeInterval(seconds))
    }

    /// A rest time for VoiceOver: "2 minutes, 0 seconds", or "No rest timer".
    static func spokenRest(seconds: Int, language: DisplayLanguage = .app) -> String {
        guard seconds > 0 else {
            return String(localized: "No rest timer", bundle: language.bundle)
        }
        return DurationText.spokenCountdown(TimeInterval(seconds), language: language)
    }

    /// A number of sets with its word: "3 sets", "1 set".
    static func sets(_ count: Int, language: DisplayLanguage = .app) -> String {
        if count == 1 {
            return String(localized: "1 set", bundle: language.bundle)
        }
        return String(localized: "\(count) sets", bundle: language.bundle, locale: language.locale)
    }

    /// The line under a workout day that uses an exercise: "Sunday · 3 sets", with the plan's name in
    /// front when the plan is not the active one.
    static func caption(of use: ExercisePlanUse, language: DisplayLanguage = .app) -> String {
        var parts: [String] = []
        if !use.isActivePlan, !use.planName.isEmpty {
            parts.append(use.planName)
        }
        if let weekday = use.weekday {
            let name = DateText.weekdayName(weekday, language: language)
            if !name.isEmpty {
                parts.append(name)
            }
        }
        parts.append(sets(use.plannedSets, language: language))
        return parts.joined(separator: " · ")
    }

    /// "Chest · Dumbbell": what an exercise without history says about itself; equipment that is not known and a
    /// muscle that belongs to no part of the body are left out.
    static func about(_ exercise: ExerciseRecord, language: DisplayLanguage = .app) -> String {
        var parts: [String] = []
        if let part = BodyPart.of(exercise.muscleGroup) {
            parts.append(part.displayName(in: language))
        }
        if exercise.equipment != .other {
            parts.append(exercise.equipment.displayName(in: language))
        }
        return parts.joined(separator: " · ")
    }

    /// What the editor says about a problem of the draft.
    static func message(for problem: ExerciseDraft.Problem, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch problem {
        case .nameMissing:
            return String(localized: "An exercise needs a name.", bundle: bundle)
        case .muscleMissing:
            return String(localized: "Choose", bundle: bundle, comment: "Own exercise: a choice that is not made yet")
        case .duplicate(isArchived: false):
            return String(localized: "You already have this one. Add a seat or pin to keep two apart.", bundle: bundle)
        case .duplicate(isArchived: true):
            return String(
                localized: "You already have this one, put away. Bring it back under All exercises.",
                bundle: bundle
            )
        case .repRange:
            return String(localized: "The minimum cannot be higher than the maximum.", bundle: bundle)
        case .step:
            return String(localized: "Enter a weight step above zero.", bundle: bundle)
        case .videoLink:
            return String(localized: "Enter a full web link, such as https://example.com.", bundle: bundle)
        }
    }

    /// The sentence shown when the store could not save an exercise; the technical reason follows it.
    static func saveFailure(_ error: any Error, language: DisplayLanguage = .app) -> String {
        let details = LTR.isolate(String(describing: error))
        return String(localized: "The exercise was not saved. \(details)", bundle: language.bundle)
    }
}

extension ExerciseDraft.Problem {
    /// The last part of the accessibility identifier of the problem's line in the editor.
    var identifierSuffix: String {
        switch self {
        case .nameMissing: "name"
        case .muscleMissing: "muscle"
        case .duplicate: "duplicate"
        case .repRange: "reps"
        case .step: "step"
        case .videoLink: "video"
        }
    }
}
