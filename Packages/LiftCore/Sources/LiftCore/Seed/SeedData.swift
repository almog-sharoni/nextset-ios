import Foundation

/// The data a fresh install can start from: the exercise library and the example plan of
/// `docs/SPEC.md`, the plate-colour palette, and helpers to find seeded records again.
///
/// Rules this type guarantees (all pinned by tests):
///
/// - ``exerciseLibrary(updatedAt:)`` holds exactly the exercises the spec lists: the 20 rows of the
///   exercise table and the 16 names under "Alternatives for swapping". Nothing else is seeded, so
///   there are no deadlifts and no hip abduction or adduction machines.
/// - Every seeded record has a **stable, hard-coded UUID** (see ``ExerciseID``, ``PlanID``). Seeding
///   twice, or restoring a backup over a seeded install, therefore never duplicates a record.
/// - Every seeded record carries one **fixed time stamp**, ``seedUpdatedAt``, far in the past. A
///   restore keeps the newer of two versions of a record (``MergePlan``), so an untouched seed
///   record must be older than every edit: only then does "delete the app, reinstall, restore"
///   bring back the edited library and the edited plan. **Do not seed with the current time.**
/// - Nothing here reads the clock.
/// - No history, weight or result is invented. The library holds only the plan defaults the spec
///   gives (rep range, weight step, rest time, load type).
///
/// The seeded plan is the owner's own training and is an **example**: the app offers it at first
/// launch next to "build my own" (``emptyPlan(id:name:isActive:sortOrder:updatedAt:)``), and
/// everything in it stays editable.
public enum SeedData {

    // MARK: - The time stamp of seeded records

    /// The `updatedAt` of every seeded record: 1 January 1970, 00:00 UTC.
    ///
    /// It is the default of every `updatedAt` parameter in this type, and callers should leave it
    /// at that. A seeded record that nobody edited then always loses against an edited version of
    /// itself, on this device or in a backup, whenever the app was installed. Seeding with "now"
    /// instead would make a fresh install newer than the backup it is about to restore, and the
    /// restore would skip every edit to a seeded exercise and to the example plan.
    public static let seedUpdatedAt = Date(timeIntervalSince1970: 0)

    // MARK: - Exercise library

    /// The seeded exercise library: the 20 exercises of the spec table followed by the 16 swap
    /// alternatives, in the order the spec lists them.
    ///
    /// Every record has `isCustom == false`, `isArchived == false` and `neverSuggest == false`.
    /// Only "Reverse Crunch" has `isFloorExercise == true`.
    ///
    /// - Parameter updatedAt: The `updatedAt` value given to every record. Leave it at the default,
    ///   ``seedUpdatedAt`` (see there for why).
    /// - Returns: 36 exercises with stable identifiers.
    public static func exerciseLibrary(updatedAt: Date = seedUpdatedAt) -> [ExerciseRecord] {
        SeedExerciseDefinition.all.map { $0.record(updatedAt: updatedAt) }
    }

    /// The seeded exercises that are not yet in a store, for seeding again without duplicates.
    ///
    /// - Parameters:
    ///   - existingIDs: The identifiers of the exercises already stored.
    ///   - updatedAt: The `updatedAt` value given to every returned record. Leave it at the default,
    ///     ``seedUpdatedAt``.
    /// - Returns: The seeded exercises whose identifier is not in `existingIDs`, in library order.
    public static func exercisesMissing(
        from existingIDs: Set<UUID>,
        updatedAt: Date = seedUpdatedAt
    ) -> [ExerciseRecord] {
        SeedExerciseDefinition.all
            .filter { !existingIDs.contains($0.id) }
            .map { $0.record(updatedAt: updatedAt) }
    }

    /// The identifiers of all seeded exercises, in library order.
    public static let exerciseIDs: [UUID] = SeedExerciseDefinition.all.map(\.id)

    /// The identifiers of the 20 exercises of the spec's exercise table, in table order.
    public static let planTableExerciseIDs: [UUID] =
        SeedExerciseDefinition.all.filter { !$0.isAlternative }.map(\.id)

    /// The identifiers of the 16 exercises the spec lists under "Alternatives for swapping", in the
    /// order of that list.
    public static let alternativeExerciseIDs: [UUID] =
        SeedExerciseDefinition.all.filter(\.isAlternative).map(\.id)

    /// The names of all seeded exercises, in library order. Names are data and are never localized.
    public static let exerciseNames: [String] = SeedExerciseDefinition.all.map(\.name)

    /// Whether `id` identifies a seeded exercise (as opposed to one the user created).
    public static func isSeededExercise(id: UUID) -> Bool {
        SeedExerciseDefinition.byID[id] != nil
    }

    /// The seeded exercise with the given identifier, in its seeded (unedited) form.
    ///
    /// - Parameters:
    ///   - id: A seeded identifier, for example ``ExerciseID/chestPressMachine``.
    ///   - updatedAt: The `updatedAt` value given to the record. Defaults to ``seedUpdatedAt``.
    /// - Returns: The record, or `nil` when `id` is not a seeded exercise.
    public static func exercise(id: UUID, updatedAt: Date = seedUpdatedAt) -> ExerciseRecord? {
        SeedExerciseDefinition.byID[id]?.record(updatedAt: updatedAt)
    }

    /// The seeded exercise with the given name, in its seeded (unedited) form.
    ///
    /// The name is matched as described at ``exerciseID(named:)``.
    ///
    /// - Parameters:
    ///   - name: An exercise name or one of the spec's two short names.
    ///   - updatedAt: The `updatedAt` value given to the record. Defaults to ``seedUpdatedAt``.
    /// - Returns: The record, or `nil` when no seeded exercise has that name.
    public static func exercise(named name: String, updatedAt: Date = seedUpdatedAt) -> ExerciseRecord? {
        exerciseID(named: name).flatMap { exercise(id: $0, updatedAt: updatedAt) }
    }

    /// The seeded name of the exercise with the given identifier.
    ///
    /// - Returns: The name as the spec writes it, or `nil` when `id` is not a seeded exercise.
    public static func exerciseName(id: UUID) -> String? {
        SeedExerciseDefinition.byID[id]?.name
    }

    /// The identifier of the seeded exercise with the given name.
    ///
    /// Matching ignores letter case, leading and trailing white space, and runs of inner white
    /// space ("  chest press   machine " finds "Chest Press Machine"). The two short names the
    /// spec's plan table uses are understood as well: "Chest Press" is "Chest Press Machine" and
    /// "Incline Chest Press" is "Incline Chest Press Machine" (see ``exerciseNameAliases``).
    ///
    /// - Returns: The stable identifier, or `nil` when no seeded exercise has that name.
    public static func exerciseID(named name: String) -> UUID? {
        SeedExerciseDefinition.idByNormalizedName[normalizedName(name)]
    }

    /// The short names of the spec's plan table and the library names they stand for.
    ///
    /// The spec says: "Chest Press" in the plan table is "Chest Press Machine"; "Incline Chest
    /// Press" is "Incline Chest Press Machine".
    public static let exerciseNameAliases: [String: String] = [
        "Chest Press": "Chest Press Machine",
        "Incline Chest Press": "Incline Chest Press Machine",
    ]

    // MARK: - Exercises that are never suggested

    /// Name fragments of the exercises the spec forbids suggesting: deadlifts and the hip abduction
    /// and adduction machines, in English and in Hebrew. A name matches when it contains one of
    /// them after everything that is not a letter has been removed and case and accents are
    /// ignored (see ``isNeverSuggested(name:)``).
    ///
    /// - "deadlift", "abduct", "adduct": deadlifts, abduction/abductor and adduction/adductor
    ///   machines. ("abdominal" does not contain "abduct".)
    /// - "innerthigh", "outerthigh": the names many gyms print on the same two machines.
    /// - "דדליפט" (deadlift); "אבדוקציה" (abduction), "אדוקציה" (adduction); "מרחיקים" (abductors),
    ///   "מקרבים" (adductors); "הרחקתיר" and "קירוביר" (moving the thighs apart / together, with
    ///   either spelling of "thigh").
    public static let neverSuggestedNameFragments: [String] = [
        "deadlift", "abduct", "adduct", "innerthigh", "outerthigh",
        "דדליפט", "אבדוקציה", "אדוקציה", "מרחיקים", "מקרבים", "הרחקתיר", "קירוביר",
    ]

    /// Whole words that name a forbidden exercise: "RDL" (Romanian deadlift) and "SLDL" (stiff-leg
    /// deadlift). Compared with each run of letters in the name, ignoring case.
    public static let neverSuggestedWords: [String] = ["rdl", "sldl"]

    /// Whether an exercise with this name falls under the spec's rule "Never suggest deadlifts or
    /// the hip abduction and adduction machines".
    ///
    /// None of these is seeded. The rule is applied wherever exercises are suggested
    /// (``SwapCandidates``), whatever the exercise's `neverSuggest` flag says, and it is the default
    /// of the flag for an exercise decoded without one. The screen that creates a custom exercise
    /// can use it to show the flag as on.
    ///
    /// Matching ignores letter case, accents and everything that is not a letter (spaces, hyphens,
    /// dashes, underscores, dots, digits), so "Romanian Dead-Lift", "dead_lift", "Hip Abductor",
    /// "hip adduction machine", "Inner Thigh Machine" and "RDL" all match. See
    /// ``neverSuggestedNameFragments`` and ``neverSuggestedWords`` for what is looked for. A name
    /// in another spelling or language is not recognised; for those the user sets the flag.
    public static func isNeverSuggested(name: String) -> Bool {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        let words = folded.split(whereSeparator: { !$0.isLetter }).map(String.init)
        if words.contains(where: { neverSuggestedWords.contains($0) }) { return true }
        let compact = words.joined()
        return neverSuggestedNameFragments.contains { compact.contains($0) }
    }

    /// The form of a name used for matching: lower-cased, trimmed, inner white space collapsed to
    /// single spaces. Locale-independent.
    public static func normalizedName(_ name: String) -> String {
        name.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    // MARK: - Example plan

    /// The name of the example plan.
    public static let examplePlanName = "Upper/Lower"

    /// The example plan of the spec: "Upper/Lower" with four days.
    ///
    /// | Day | Weekday | Colour |
    /// |---|---|---|
    /// | Upper A | Sunday (1) | `#C8202F` |
    /// | Lower A | Monday (2) | `#1550C0` |
    /// | Upper B | Wednesday (4) | `#F4B400` |
    /// | Lower B | Thursday (5) | `#0B7A3E` |
    ///
    /// Exercises and planned sets are exactly those of the spec's plan table, in its order. Items
    /// carry no overrides and no superset group, so each uses its exercise's own rep range, rest
    /// time and weight step. `sortOrder` and `order` count from 0. The plan has no training block.
    ///
    /// The plan, its days and its items have stable identifiers (see ``PlanID``), and every item
    /// refers to an exercise of ``exerciseLibrary(updatedAt:)``.
    ///
    /// - Parameters:
    ///   - isActive: Whether the plan is the active one. Defaults to `true`, the first-launch case.
    ///   - sortOrder: The plan's position among the saved plans. Defaults to `0`.
    ///   - updatedAt: The `updatedAt` value given to the plan, its days and its items. Leave it at
    ///     the default, ``seedUpdatedAt`` (see there for why).
    public static func examplePlan(
        isActive: Bool = true,
        sortOrder: Int = 0,
        updatedAt: Date = seedUpdatedAt
    ) -> PlanRecord {
        PlanRecord(
            id: PlanID.examplePlan,
            name: examplePlanName,
            isActive: isActive,
            sortOrder: sortOrder,
            days: SeedPlanDayDefinition.all.enumerated().map { index, day in
                day.record(sortOrder: index, updatedAt: updatedAt)
            },
            updatedAt: updatedAt
        )
    }

    /// Whether `id` identifies one of the seeded example plans (see ``ExampleChoice``).
    public static func isExamplePlan(id: UUID) -> Bool {
        ExampleChoice.allCases.contains { examplePlanID(for: $0) == id }
    }

    /// An empty plan for "build my own": no days, no training block.
    ///
    /// - Parameters:
    ///   - id: The plan's identifier. Defaults to a new random UUID.
    ///   - name: The plan's name. The app passes its localized default (LiftCore has no strings).
    ///   - isActive: Whether the plan is the active one. Defaults to `true`.
    ///   - sortOrder: The plan's position among the saved plans. Defaults to `0`.
    ///   - updatedAt: The plan's `updatedAt` value.
    public static func emptyPlan(
        id: UUID = UUID(),
        name: String,
        isActive: Bool = true,
        sortOrder: Int = 0,
        updatedAt: Date
    ) -> PlanRecord {
        PlanRecord(id: id, name: name, isActive: isActive, sortOrder: sortOrder, days: [], updatedAt: updatedAt)
    }

    /// A new, empty workout day to append to a plan, with the next free plate colour.
    ///
    /// The day gets `sortOrder` one above the highest in `existingDays` (0 for the first day) and
    /// the colour ``nextPlateColor(avoiding:)`` picks from the colours already in use.
    ///
    /// - Parameters:
    ///   - id: The day's identifier. Defaults to a new random UUID.
    ///   - name: The day's name, as typed by the user or the app's localized default.
    ///   - weekday: 1 = Sunday … 7 = Saturday, or `nil` for a day without a fixed weekday.
    ///   - existingDays: The days the plan already has.
    ///   - updatedAt: The day's `updatedAt` value.
    public static func newPlanDay(
        id: UUID = UUID(),
        name: String,
        weekday: Int? = nil,
        after existingDays: [PlanDayRecord],
        updatedAt: Date
    ) -> PlanDayRecord {
        PlanDayRecord(
            id: id,
            name: name,
            weekday: weekday,
            colorHex: nextPlateColor(avoiding: existingDays.map(\.colorHex)),
            sortOrder: (existingDays.map(\.sortOrder).max() ?? -1) + 1,
            items: [],
            updatedAt: updatedAt
        )
    }

    // MARK: - Plate colours

    /// The spec's four workout colours, named after the weight plates they come from.
    public enum PlateColorHex {
        /// Upper A: red `#C8202F`.
        public static let red = "#C8202F"
        /// Lower A: blue `#1550C0`.
        public static let blue = "#1550C0"
        /// Upper B: yellow `#F4B400`.
        public static let yellow = "#F4B400"
        /// Lower B: green `#0B7A3E`.
        public static let green = "#0B7A3E"
    }

    /// The colours of the example plan's four days, in day order: red, blue, yellow, green.
    public static let examplePlanColors: [String] = [
        PlateColorHex.red, PlateColorHex.blue, PlateColorHex.yellow, PlateColorHex.green,
    ]

    /// The palette offered for workout days, as `#RRGGBB` in upper case.
    ///
    /// It starts with the spec's four colours and continues with six more for workouts the user
    /// creates beyond the four: purple, orange, teal, pink, slate and brown. All ten are distinct.
    public static let defaultPlateColors: [String] = examplePlanColors + [
        "#6F42C1",  // purple
        "#E8590C",  // orange
        "#0E8C8C",  // teal
        "#D6336C",  // pink
        "#495057",  // slate
        "#8B5E34",  // brown
    ]

    /// The palette colour for the workout day at `index`, wrapping around after the last colour.
    ///
    /// - Parameter index: The day's position, counted from 0. A negative index is treated as 0.
    public static func plateColor(at index: Int) -> String {
        defaultPlateColors[max(0, index) % defaultPlateColors.count]
    }

    /// The colour for a new workout day: the first palette colour no existing day uses.
    ///
    /// When every palette colour is taken, the palette starts over:
    /// the result is ``plateColor(at:)`` for the number of colours in use.
    ///
    /// - Parameter usedHexes: The colours of the existing days. Letter case and white space are
    ///   ignored when comparing.
    public static func nextPlateColor(avoiding usedHexes: [String]) -> String {
        let used = Set(usedHexes.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() })
        return defaultPlateColors.first { !used.contains($0) } ?? plateColor(at: usedHexes.count)
    }

    // MARK: - Identifiers

    /// Builds a seeded identifier from its text form.
    ///
    /// All seeded identifiers are literals in this module and are checked by tests, so a malformed
    /// one is a programming error.
    static func uuid(_ string: String) -> UUID {
        guard let uuid = UUID(uuidString: string) else {
            preconditionFailure("Malformed seed UUID: \(string)")
        }
        return uuid
    }
}
