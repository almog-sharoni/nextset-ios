import Foundation

/// The one most useful fact about today's workout, with its reason.
///
/// In this order:
/// 1. an increase that is due (the first in workout order within the recommended number);
/// 2. else the exercise closest to going up: the smallest share of reps still missing from the top of
///    the range, counted on the session the suggestion comes from;
/// 3. else the first exercise that was never done.
///
/// Nothing on a "not feeling well" day or in a lighter week can be "closest": those holds are not
/// about the lifter's performance.
public enum DayHighlight: Hashable, Sendable {
    /// The suggestion is one step up. `previousWeightKg` is what was lifted last time.
    case increaseDue(exerciseID: UUID, weightKg: Double, previousWeightKg: Double?)
    /// Not yet. `repsMissing` reps over all planned sets are still needed; 0 means every rep was
    /// there and only the effort was in the way (`reason` says which: low or missing RIR).
    case closeToIncrease(exerciseID: UUID, weightKg: Double, repsMissing: Int, reason: SuggestionReason)
    /// No history yet.
    case firstTime(exerciseID: UUID)

    /// - Parameters:
    ///   - entries: The exercises of the day with their suggestions: the entries of a preview, or of
    ///     the open workout.
    ///   - planDayID: The plan day, to find the session each suggestion comes from.
    ///   - history: All workouts.
    ///   - now: Only workouts started before this are read.
    public static func of(
        entries: [WorkoutExerciseRecord],
        planDayID: UUID?,
        exercises: [ExerciseRecord],
        history: [WorkoutRecord],
        now: Date
    ) -> DayHighlight? {
        let loadTypes = LoadType.table(for: exercises)
        let ordered = entries.stableSorted(by: \.order)

        func lastSession(_ exerciseID: UUID) -> ExerciseSession? {
            History.lastSession(
                of: exerciseID, planDayID: planDayID, in: history, before: now, includeDeloads: false
            )?.session
        }

        for entry in ordered {
            guard let suggestion = entry.suggestion, suggestion.isIncrease,
                  !suggestion.exceedsRecommendedIncreases, let weightKg = suggestion.weightKg
            else { continue }
            let loadType = loadTypes[entry.exerciseID] ?? .unknownFallback
            return .increaseDue(
                exerciseID: entry.exerciseID,
                weightKg: weightKg,
                previousWeightKg: lastSession(entry.exerciseID)?.referenceWeightKg(loadType: loadType)
            )
        }

        var best: (share: Double, highlight: DayHighlight)?
        for entry in ordered {
            guard let suggestion = entry.suggestion, suggestion.kind == .hold else { continue }
            switch suggestion.reason {
            case .repsBelowTop, .missingSets, .lowRIR, .missingRIR: break
            default: continue
            }
            let loadType = loadTypes[entry.exerciseID] ?? .unknownFallback
            let planned = max(1, entry.plannedSets)
            let top = max(entry.repMin, entry.repMax)
            guard top > 0, let session = lastSession(entry.exerciseID),
                  let weightKg = session.referenceWeightKg(loadType: loadType)
            else { continue }
            let atTop = session.workingSets.filter { set in
                set.weightKg.map { Units.isSameWeight($0, weightKg) } ?? false
            }
            guard atTop.allSatisfy({ $0.reps != nil }) else { continue }
            let reps = atTop.compactMap(\.reps).sorted(by: >).prefix(planned)
            let missing = reps.reduce(0) { $0 + max(0, top - $1) } + (planned - reps.count) * top
            let share = Double(missing) / Double(planned * top)
            if best.map({ share < $0.share }) ?? true {
                best = (share, .closeToIncrease(
                    exerciseID: entry.exerciseID, weightKg: weightKg, repsMissing: missing, reason: suggestion.reason
                ))
            }
        }
        if let best { return best.highlight }

        return ordered.first { $0.suggestion?.kind == .firstTime }.map { .firstTime(exerciseID: $0.exerciseID) }
    }
}
