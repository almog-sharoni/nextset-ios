import Foundation

// MARK: - SuggestionKind

/// What a ``Suggestion`` proposes for the next session of an exercise.
public enum SuggestionKind: String, LenientStringEnum {
    /// One progression step: one weight step up (one step **less** assistance for
    /// ``LoadType/assistance`` exercises). SPEC progression rule 2.
    case increase
    /// No progression step. Normally the weight used last time is kept (SPEC progression rules 4,
    /// 5, 6 and 9); in a planned lighter week (``SuggestionReason/deloadWeek``) the suggested
    /// weight is lighter than last time.
    case hold
    /// The exercise has no history: the weight is left blank. SPEC progression rule 8.
    case firstTime

    /// Unknown kinds decode to ``hold``, the option that never asks the lifter for more.
    public static let unknownFallback: SuggestionKind = .hold
}

// MARK: - SuggestionReason

/// Why a ``Suggestion`` was made, with the data the UI needs to render **one** short localized line
/// (SPEC: "Each suggestion shows its reason in one short line").
///
/// The engine never produces text: the app maps each case to a String Catalog entry and interpolates
/// the associated values.
///
/// ### JSON format
/// A flat object with a stable `code` plus the associated values, for example
/// `{"code":"missingSets","done":2,"planned":3}`. Decoding never throws: an unknown `code` (written
/// by a newer version) or a known `code` whose values are missing decodes to ``unspecified``.
public enum SuggestionReason: Hashable, Sendable {
    /// Rule 2: every planned working set reached the top of the rep range and the lowest RIR was 2
    /// or more, so one step up is suggested.
    ///
    /// Also used with ``SuggestionKind/hold`` in the two cases where the step was earned but cannot
    /// be taken: an assistance exercise that is already at 0 kg of assistance, and an exercise
    /// whose weight step is not a positive number.
    /// - Parameters:
    ///   - sets: Number of planned working sets, all of which were done at the reference weight.
    ///   - topReps: Top of the rep range that every one of those sets reached.
    ///   - lowestRIR: Lowest RIR among the sets at the reference weight (2 or more).
    case allSetsAtTop(sets: Int, topReps: Int, lowestRIR: Double)

    /// Not every planned working set reached the top of the rep range yet, so the weight is kept.
    /// - Parameters:
    ///   - setsAtTop: Number of done working sets at the reference weight that reached `topReps`
    ///     (always less than `sets`).
    ///   - sets: Number of planned working sets.
    ///   - topReps: Top of the rep range to reach.
    case repsBelowTop(setsAtTop: Int, sets: Int, topReps: Int)

    /// Rule 4: the lowest RIR was below 2, so the weight is kept.
    /// - Parameter lowestRIR: Lowest recorded RIR among the done working sets at the reference
    ///   weight (below 2).
    case lowRIR(lowestRIR: Double)

    /// Rule 5: RIR was not recorded on some working sets, so the weight is kept.
    /// - Parameters:
    ///   - missing: Number of done working sets without an RIR.
    ///   - sets: Number of done working sets.
    case missingRIR(missing: Int, sets: Int)

    /// Rule 5: fewer working sets were done than planned, so the weight is kept.
    /// - Parameters:
    ///   - done: Number of working sets that were done.
    ///   - planned: Number of working sets that were planned.
    case missingSets(done: Int, planned: Int)

    /// Rule 5: the weight was not recorded on some done working sets, so the weight is kept (and
    /// left blank when no set has one).
    /// - Parameters:
    ///   - missing: Number of done working sets without a weight.
    ///   - sets: Number of done working sets.
    case missingWeight(missing: Int, sets: Int)

    /// Rule 5: the reps were not recorded on some done working sets, so the weight is kept.
    /// - Parameters:
    ///   - missing: Number of done working sets without reps.
    ///   - sets: Number of done working sets.
    case missingReps(missing: Int, sets: Int)

    /// Rule 6: the last session was itself an increase and its RIR fell below 2. The weight is kept
    /// and the weight before that increase is offered in ``Suggestion/alternativeWeightKg``.
    /// - Parameter lowestRIR: Lowest recorded RIR among the done working sets of the last session
    ///   at its reference weight (below 2).
    case increaseTooHard(lowestRIR: Double)

    /// Rule 8: the exercise has never been done. The weight is left blank; advise starting light.
    case noHistory

    /// Rule 9: the "not feeling well" switch is on, so an increase that would have been suggested is
    /// hidden and the weight is kept.
    case notFeelingWell

    /// Release 3: this is a planned lighter (deload) week of the training block. The suggested
    /// weight is about 10 % lighter than last time (see ``ProgressionEngine/deloadWeight(from:stepKg:loadType:)``).
    case deloadWeek

    /// A reason this version of the app does not know (written by a newer version). The UI shows
    /// the suggestion without a reason line.
    case unspecified
}

extension SuggestionReason {
    /// The stable identifier of the case, used as the `code` in JSON. Never localized, never shown.
    public var code: String {
        switch self {
        case .allSetsAtTop: return Code.allSetsAtTop.rawValue
        case .repsBelowTop: return Code.repsBelowTop.rawValue
        case .lowRIR: return Code.lowRIR.rawValue
        case .missingRIR: return Code.missingRIR.rawValue
        case .missingSets: return Code.missingSets.rawValue
        case .missingWeight: return Code.missingWeight.rawValue
        case .missingReps: return Code.missingReps.rawValue
        case .increaseTooHard: return Code.increaseTooHard.rawValue
        case .noHistory: return Code.noHistory.rawValue
        case .notFeelingWell: return Code.notFeelingWell.rawValue
        case .deloadWeek: return Code.deloadWeek.rawValue
        case .unspecified: return Code.unspecified.rawValue
        }
    }

    /// The stable `code` strings. Renaming one breaks existing backups.
    private enum Code: String {
        case allSetsAtTop
        case repsBelowTop
        case lowRIR
        case missingRIR
        case missingSets
        case missingWeight
        case missingReps
        case increaseTooHard
        case noHistory
        case notFeelingWell
        case deloadWeek
        case unspecified
    }

    private enum CodingKeys: String, CodingKey {
        case code
        case sets
        case topReps
        case setsAtTop
        case lowestRIR
        case missing
        case done
        case planned
    }
}

extension SuggestionReason: Codable {
    /// Decodes the flat `code` format leniently. Never throws: anything unreadable becomes
    /// ``unspecified``.
    public init(from decoder: any Decoder) throws {
        self = Self.decodeLeniently(from: decoder) ?? .unspecified
    }

    /// Returns the decoded reason, or `nil` when the code is unknown or a value is missing or has
    /// the wrong type.
    private static func decodeLeniently(from decoder: any Decoder) -> SuggestionReason? {
        guard
            let container = try? decoder.container(keyedBy: CodingKeys.self),
            let rawCode = try? container.decode(String.self, forKey: .code),
            let code = Code(rawValue: rawCode)
        else { return nil }

        func int(_ key: CodingKeys) -> Int? { try? container.decode(Int.self, forKey: key) }
        func double(_ key: CodingKeys) -> Double? { try? container.decode(Double.self, forKey: key) }

        switch code {
        case .allSetsAtTop:
            guard let sets = int(.sets), let topReps = int(.topReps), let lowestRIR = double(.lowestRIR)
            else { return nil }
            return .allSetsAtTop(sets: sets, topReps: topReps, lowestRIR: lowestRIR)
        case .repsBelowTop:
            guard let setsAtTop = int(.setsAtTop), let sets = int(.sets), let topReps = int(.topReps)
            else { return nil }
            return .repsBelowTop(setsAtTop: setsAtTop, sets: sets, topReps: topReps)
        case .lowRIR:
            guard let lowestRIR = double(.lowestRIR) else { return nil }
            return .lowRIR(lowestRIR: lowestRIR)
        case .missingRIR:
            guard let missing = int(.missing), let sets = int(.sets) else { return nil }
            return .missingRIR(missing: missing, sets: sets)
        case .missingSets:
            guard let done = int(.done), let planned = int(.planned) else { return nil }
            return .missingSets(done: done, planned: planned)
        case .missingWeight:
            guard let missing = int(.missing), let sets = int(.sets) else { return nil }
            return .missingWeight(missing: missing, sets: sets)
        case .missingReps:
            guard let missing = int(.missing), let sets = int(.sets) else { return nil }
            return .missingReps(missing: missing, sets: sets)
        case .increaseTooHard:
            guard let lowestRIR = double(.lowestRIR) else { return nil }
            return .increaseTooHard(lowestRIR: lowestRIR)
        case .noHistory:
            return .noHistory
        case .notFeelingWell:
            return .notFeelingWell
        case .deloadWeek:
            return .deloadWeek
        case .unspecified:
            return .unspecified
        }
    }

    /// Encodes the flat `code` format described on ``SuggestionReason``.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(code, forKey: .code)
        switch self {
        case let .allSetsAtTop(sets, topReps, lowestRIR):
            try container.encode(sets, forKey: .sets)
            try container.encode(topReps, forKey: .topReps)
            try container.encode(lowestRIR, forKey: .lowestRIR)
        case let .repsBelowTop(setsAtTop, sets, topReps):
            try container.encode(setsAtTop, forKey: .setsAtTop)
            try container.encode(sets, forKey: .sets)
            try container.encode(topReps, forKey: .topReps)
        case let .lowRIR(lowestRIR):
            try container.encode(lowestRIR, forKey: .lowestRIR)
        case let .missingRIR(missing, sets),
             let .missingWeight(missing, sets),
             let .missingReps(missing, sets):
            try container.encode(missing, forKey: .missing)
            try container.encode(sets, forKey: .sets)
        case let .missingSets(done, planned):
            try container.encode(done, forKey: .done)
            try container.encode(planned, forKey: .planned)
        case let .increaseTooHard(lowestRIR):
            try container.encode(lowestRIR, forKey: .lowestRIR)
        case .noHistory, .notFeelingWell, .deloadWeek, .unspecified:
            break
        }
    }
}

// MARK: - Suggestion

/// What the app suggests lifting next for one exercise, and why (SPEC "Progression rules" 1–9).
///
/// A suggestion is a snapshot: it is computed when a workout starts and stored with the workout
/// exercise (``WorkoutExerciseRecord/suggestion``), so history shows what was suggested even after
/// later sessions change the picture. The app suggests and the user decides.
///
/// Decoding is lenient: every key may be missing, and unknown enum values fall back
/// (``SuggestionKind/unknownFallback``, ``SuggestionReason/unspecified``).
public struct Suggestion: Codable, Hashable, Sendable {
    /// Whether to go up one step, keep the weight, or start from blank.
    public var kind: SuggestionKind

    /// The suggested weight in kg for the working sets. `nil` means "leave the weight blank"
    /// (rule 8: no history; also when the last session has no usable weight).
    public var weightKg: Double?

    /// Lower bound of the target reps. After an increase the aim is the bottom of the rep range
    /// (rule 3), so both bounds are that number; otherwise the bounds are the rep range and the
    /// aim is its top. `nil` when no target is known.
    public var repsLow: Int?

    /// Upper bound of the target reps. Equal to ``repsLow`` when the target is a single number.
    /// `nil` when no target is known.
    public var repsHigh: Int?

    /// Why this was suggested, with the data for one short localized line.
    public var reason: SuggestionReason

    /// Rule 6: a second weight offered next to ``weightKg``: the weight used before the last
    /// increase. `nil` when there is no alternative.
    public var alternativeWeightKg: Double?

    /// Rule 7: `true` when this is an increase beyond the two recommended per workout. The increase
    /// is still allowed; the UI shows a notice.
    public var exceedsRecommendedIncreases: Bool

    /// The workout whose sets this suggestion was computed from. `nil` when there is no history.
    public var basedOnWorkoutID: UUID?

    /// Rule 1: `true` when the comparison session was the same workout (plan day), `false` when the
    /// engine fell back to the last time the exercise was done anywhere, or when there is no history.
    public var comparedSameDay: Bool

    /// Creates a suggestion.
    /// - Parameters:
    ///   - kind: Increase, hold or first time.
    ///   - weightKg: Suggested weight in kg; `nil` leaves the weight blank.
    ///   - repsLow: Lower bound of the target reps.
    ///   - repsHigh: Upper bound of the target reps.
    ///   - reason: Why, with data for one localized line.
    ///   - alternativeWeightKg: Rule 6: the previous weight offered as well.
    ///   - exceedsRecommendedIncreases: Rule 7: increase beyond the recommended two per workout.
    ///   - basedOnWorkoutID: The workout the suggestion was computed from.
    ///   - comparedSameDay: Rule 1: whether that workout was the same plan day.
    public init(
        kind: SuggestionKind,
        weightKg: Double? = nil,
        repsLow: Int? = nil,
        repsHigh: Int? = nil,
        reason: SuggestionReason,
        alternativeWeightKg: Double? = nil,
        exceedsRecommendedIncreases: Bool = false,
        basedOnWorkoutID: UUID? = nil,
        comparedSameDay: Bool = false
    ) {
        self.kind = kind
        self.weightKg = weightKg
        self.repsLow = repsLow
        self.repsHigh = repsHigh
        self.reason = reason
        self.alternativeWeightKg = alternativeWeightKg
        self.exceedsRecommendedIncreases = exceedsRecommendedIncreases
        self.basedOnWorkoutID = basedOnWorkoutID
        self.comparedSameDay = comparedSameDay
    }

    /// `true` when the suggestion is a progression step (``SuggestionKind/increase``).
    public var isIncrease: Bool { kind == .increase }

    private enum CodingKeys: String, CodingKey {
        case kind
        case weightKg
        case repsLow
        case repsHigh
        case reason
        case alternativeWeightKg
        case exceedsRecommendedIncreases
        case basedOnWorkoutID
        case comparedSameDay
    }

    /// Decodes a suggestion, tolerating missing keys (see the type documentation).
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(.kind, or: SuggestionKind.unknownFallback)
        weightKg = try container.optional(.weightKg)
        repsLow = try container.optional(.repsLow)
        repsHigh = try container.optional(.repsHigh)
        reason = try container.decode(.reason, or: SuggestionReason.unspecified)
        alternativeWeightKg = try container.optional(.alternativeWeightKg)
        exceedsRecommendedIncreases = try container.decode(.exceedsRecommendedIncreases, or: false)
        basedOnWorkoutID = try container.optional(.basedOnWorkoutID)
        comparedSameDay = try container.decode(.comparedSameDay, or: false)
    }
}
