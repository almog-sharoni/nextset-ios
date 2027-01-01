import Foundation
import LiftCore
import LiftData

/// What a workout trains, in everyday words, to stand beside its name: "Chest, back, shoulders and arms",
/// "Legs and abs", "Whole body". The names of the workouts stay as they are; these words say what they mean.
enum BodyPartWords {
    /// The parts of the body of `muscleGroups`, taken in that order (the order of the exercises), each once.
    /// - Returns: `nil` without a part: no exercises, or only ``MuscleGroup/other``.
    static func line(for muscleGroups: [MuscleGroup], language: DisplayLanguage = .app) -> String? {
        var parts: [BodyPart] = []
        for part in muscleGroups.compactMap(BodyPart.of) where !parts.contains(part) {
            parts.append(part)
        }
        guard !parts.isEmpty else { return nil }
        let legParts: Set<BodyPart> = [.thighs, .backThighs, .calves]
        let legs = parts.filter(legParts.contains)
        let bundle = language.bundle
        if !legs.isEmpty, parts.contains(.chest), parts.contains(.back) {
            return String(localized: "Whole body", bundle: bundle, comment: "What a workout trains: legs, chest and back")
        }
        var words: [String] = []
        var hasLegs = false
        for part in parts {
            if legs.count > 1, legParts.contains(part) {
                if !hasLegs {
                    hasLegs = true
                    words.append(String(localized: "Legs", bundle: bundle, comment: "What a workout trains: thighs and calves"))
                }
            } else {
                words.append(part.displayName(in: language))
            }
        }
        // English lists without a comma before "and", and only the first word with a capital. Hebrew has no capitals.
        let isEnglish = language.locale.language.languageCode == .english
        let locale = isEnglish ? Locale(identifier: "en_GB") : language.locale
        if isEnglish {
            words = words.enumerated().map { $0.offset == 0 ? $0.element : $0.element.lowercased(with: locale) }
        }
        return words.formatted(.list(type: .and).locale(locale))
    }

    /// The words for the exercises of a workout of the plan, in their order; exercises that no longer exist are
    /// left out.
    static func line(
        for day: PlanDayRecord, exercises: [UUID: ExerciseRecord], language: DisplayLanguage = .app
    ) -> String? {
        line(for: day.orderedItems.compactMap { exercises[$0.exerciseID]?.muscleGroup }, language: language)
    }
}
