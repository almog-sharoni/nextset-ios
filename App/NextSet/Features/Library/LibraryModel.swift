import Foundation
import LiftCore

/// What the library list and the exercise picker are narrowed by.
struct LibraryFilter: Equatable, Sendable {
    /// The text in the search field.
    var search = ""
    /// Only this part of the body; `nil` for all.
    var part: BodyPart?
    /// Only this equipment; `nil` for all.
    var equipment: Equipment?
    /// Whether archived exercises are listed next to the others.
    var showsArchived = false

    /// `true` when the search field holds at least one word.
    var isSearching: Bool { !LibrarySearch.words(of: search).isEmpty }

    /// `true` when something other than the search text narrows or widens the list.
    var hasFilters: Bool { part != nil || equipment != nil || showsArchived }
}

/// One place where the plan uses an exercise: a workout day of a plan.
struct ExercisePlanUse: Identifiable, Equatable, Sendable {
    /// The plan item.
    let id: UUID
    let planName: String
    let isActivePlan: Bool
    let dayName: String
    let dayColorHex: String
    /// 1 (Sunday) … 7 (Saturday); `nil` when the day has no weekday.
    let weekday: Int?
    let plannedSets: Int
}

/// Search in exercise names, tolerant of letter case, accents and punctuation, in Hebrew or English.
///
/// A search text matches an exercise when every word of it occurs in the exercise's name, or is the
/// start of a word of its muscle group or equipment in English or Hebrew ("chest", "חזה", "cable").
/// Exercises found by their name come first.
enum LibrarySearch {
    /// The names of the muscle groups and of the equipment, folded, in every language searched.
    struct Vocabulary: Sendable {
        var muscleGroups: [MuscleGroup: [String]] = [:]
        var equipment: [Equipment: [String]] = [:]

        /// Collects the names in the given languages.
        init(languages: [DisplayLanguage] = [.app, .english, .hebrew]) {
            for group in MuscleGroup.allCases {
                muscleGroups[group] = languages.flatMap { language -> [String] in
                    // "Thighs" finds what "Quads" finds; "back" still finds the back only, not the back of the thighs.
                    let back = LibrarySearch.words(of: MuscleGroup.back.displayName(in: language))
                    let everyday = LibrarySearch.words(of: BodyPart.name(of: group, in: language))
                    return LibrarySearch.words(of: group.displayName(in: language)) + everyday.filter { group == .back || !back.contains($0) }
                }
            }
            for kind in Equipment.allCases {
                equipment[kind] = languages.flatMap { LibrarySearch.words(of: kind.displayName(in: $0)) }
            }
        }

        /// The names in the app's language, in English and in Hebrew.
        static let everyLanguage = Vocabulary()
    }

    /// Lower case, without accents or Hebrew points, punctuation turned into single spaces:
    /// `"45° Incline  Leg-Press"` reads `"45 incline leg press"`.
    static func folded(_ text: String) -> String {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        var result = ""
        var needsSpace = false
        for scalar in plain.unicodeScalars {
            let properties = scalar.properties
            if properties.generalCategory == .nonspacingMark || properties.generalCategory == .enclosingMark {
                continue
            }
            if properties.isAlphabetic || properties.numericType != nil {
                if needsSpace, !result.isEmpty {
                    result.append(" ")
                }
                needsSpace = false
                result.unicodeScalars.append(scalar)
            } else {
                needsSpace = true
            }
        }
        return result
    }

    /// The words of a text, folded.
    static func words(of text: String) -> [String] {
        folded(text).split(separator: " ").map(String.init)
    }

    /// How well an exercise matches the words of a search.
    /// - Returns: `0` when every word occurs in the name (or there are no words), `1` when the muscle
    ///   group or the equipment is needed for a match, `nil` when the exercise does not match.
    static func rank(of exercise: ExerciseRecord, words: [String], vocabulary: Vocabulary = .everyLanguage) -> Int? {
        guard !words.isEmpty else { return 0 }
        let name = folded(exercise.name)
        var needsVocabulary = false
        let extra = (vocabulary.muscleGroups[exercise.muscleGroup] ?? []) + (vocabulary.equipment[exercise.equipment] ?? [])
        for word in words {
            if name.contains(word) {
                continue
            }
            guard extra.contains(where: { $0.hasPrefix(word) }) else { return nil }
            needsVocabulary = true
        }
        return needsVocabulary ? 1 : 0
    }

    /// The exercises that match a search text: first those found by name, then those found by muscle
    /// group or equipment; inside each group the order of `exercises` is kept.
    static func results(
        in exercises: [ExerciseRecord],
        search: String,
        vocabulary: Vocabulary = .everyLanguage
    ) -> [ExerciseRecord] {
        let searchWords = Self.words(of: search)
        guard !searchWords.isEmpty else { return exercises }
        var byName: [ExerciseRecord] = []
        var byVocabulary: [ExerciseRecord] = []
        for exercise in exercises {
            switch rank(of: exercise, words: searchWords, vocabulary: vocabulary) {
            case 0?: byName.append(exercise)
            case .some: byVocabulary.append(exercise)
            case nil: break
            }
        }
        return byName + byVocabulary
    }
}

/// How the lists of the library and of the picker are put together.
enum LibraryList {
    /// `exercises` with those of `group` first, each half in the order it had; as it is without a group.
    static func preferring(_ group: MuscleGroup?, in exercises: [ExerciseRecord]) -> [ExerciseRecord] {
        guard let group else { return exercises }
        return exercises.filter { $0.muscleGroup == group } + exercises.filter { $0.muscleGroup != group }
    }

    /// The muscle group of a new exercise while `part` is chosen: only when the part has exactly one.
    static func onlyGroup(of part: BodyPart?) -> MuscleGroup? {
        guard let groups = part?.groups, groups.count == 1 else { return nil }
        return groups[0]
    }

    /// The exercises a filter leaves, in search order (see ``LibrarySearch/results(in:search:vocabulary:)``).
    /// - Parameter exercises: Every exercise of the library, archived ones included, sorted by name.
    static func exercises(
        _ exercises: [ExerciseRecord],
        matching filter: LibraryFilter,
        vocabulary: LibrarySearch.Vocabulary = .everyLanguage
    ) -> [ExerciseRecord] {
        let kept = exercises.filter { exercise in
            if exercise.isArchived, !filter.showsArchived { return false }
            if let part = filter.part, BodyPart.of(exercise.muscleGroup) != part { return false }
            if let equipment = filter.equipment, exercise.equipment != equipment { return false }
            return true
        }
        return LibrarySearch.results(in: kept, search: filter.search, vocabulary: vocabulary)
    }

    /// The parts of the body to offer as filters: those that have an exercise, and the selected one.
    static func parts(in exercises: [ExerciseRecord], keeping selected: BodyPart? = nil) -> [BodyPart] {
        let present = Set(exercises.compactMap { BodyPart.of($0.muscleGroup) })
        return BodyPart.filterOrder.filter { present.contains($0) || $0 == selected }
    }

    /// The equipment to offer as filters: the kinds that an exercise uses, and the selected one.
    static func equipment(in exercises: [ExerciseRecord], keeping selected: Equipment? = nil) -> [Equipment] {
        let present = Set(exercises.map(\.equipment))
        return Equipment.allCases.filter { present.contains($0) || $0 == selected }
    }

    /// The name a new exercise starts with: the text that was searched for when the search found
    /// nothing (the user then creates what is missing), otherwise none.
    static func newExerciseName(search: String, hasMatches: Bool) -> String {
        hasMatches ? "" : search.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The exercises trained most recently, newest workout first, each once.
    /// - Parameters:
    ///   - history: The finished workouts, oldest first (as `WorkoutStore.history()` returns them).
    ///   - limit: The most exercises to return.
    static func recentExerciseIDs(in history: [WorkoutRecord], limit: Int = 6) -> [UUID] {
        var seen: Set<UUID> = []
        var result: [UUID] = []
        for workout in history.reversed() {
            for exercise in workout.orderedExercises where seen.insert(exercise.exerciseID).inserted {
                result.append(exercise.exerciseID)
                if result.count >= limit { return result }
            }
        }
        return result
    }

    /// Where the plans use an exercise: one entry per plan item, the active plan first, then in the
    /// order of the plans, their days and the items of a day.
    static func planUses(of exerciseID: UUID, in plans: [PlanRecord]) -> [ExercisePlanUse] {
        let ordered = plans.enumerated().sorted { lhs, rhs in
            if lhs.element.isActive != rhs.element.isActive { return lhs.element.isActive }
            return lhs.offset < rhs.offset
        }
        var result: [ExercisePlanUse] = []
        for (_, plan) in ordered {
            for day in plan.orderedDays {
                for item in day.orderedItems where item.exerciseID == exerciseID {
                    result.append(
                        ExercisePlanUse(
                            id: item.id,
                            planName: plan.name,
                            isActivePlan: plan.isActive,
                            dayName: day.name,
                            dayColorHex: day.colorHex,
                            weekday: day.weekday,
                            plannedSets: item.plannedSets
                        )
                    )
                }
            }
        }
        return result
    }
}
