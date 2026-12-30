import Foundation
import LiftCore

/// The rules of the workout screen that need no view and no store: which set comes next, what the − and +
/// buttons of the set editor do, what typed text is accepted. Pure functions, unit-tested in
/// `WorkoutLogicTests`.
enum WorkoutLogic {
    // MARK: Sets

    /// A set of a workout together with the exercise entry that holds it.
    struct SetLocation: Equatable, Sendable {
        /// The exercise entry of the workout.
        var entry: WorkoutExerciseRecord
        /// The position of the entry in workout order, counted from 0.
        var entryIndex: Int
        /// The set.
        var set: SetRecord
        /// The position of the set in the entry, counted from 0.
        var setIndex: Int
        /// For a working set, its number among the working sets of the entry, counted from 1.
        var number: Int?
    }

    /// The number of every working set among the working sets of its exercise, counted from 1.
    /// Warm-up, drop and failure sets have no number: their badge is a letter.
    static func workingNumbers(of entry: WorkoutExerciseRecord) -> [UUID: Int] {
        var numbers: [UUID: Int] = [:]
        var next = 1
        for set in entry.orderedSets where set.type == .working {
            numbers[set.id] = next
            next += 1
        }
        return numbers
    }

    /// Where a set is in a workout; `nil` when the workout has no such set.
    static func location(ofSet setID: UUID, in workout: WorkoutRecord) -> SetLocation? {
        for (entryIndex, entry) in workout.orderedExercises.enumerated() {
            let sets = entry.orderedSets
            guard let setIndex = sets.firstIndex(where: { $0.id == setID }) else { continue }
            return SetLocation(
                entry: entry,
                entryIndex: entryIndex,
                set: sets[setIndex],
                setIndex: setIndex,
                number: workingNumbers(of: entry)[setID]
            )
        }
        return nil
    }

    /// `true` when one tap on the done button can log the set: weight and reps are filled in. A set
    /// with a blank value opens the set editor instead (docs/DESIGN.md 4.2).
    static func canLogWithOneTap(_ set: SetRecord) -> Bool {
        set.weightKg != nil && set.reps != nil
    }

    /// Done sets and all sets of an exercise entry: the "2/3" of its header.
    static func progress(of entry: WorkoutExerciseRecord) -> (done: Int, total: Int) {
        (entry.sets.count(where: \.isDone), entry.sets.count)
    }

    /// The set the bottom bar offers next: the first set that is not done, looking first at the
    /// exercise of the set that was completed last, then at the exercises after it, then from the top.
    /// Without a done set it is the first set of the workout that is not done.
    ///
    /// In a superset the round decides: after a set of an earlier member the next member comes next
    /// (LiftCore `RestTimerRules`), after the last member the member with the fewest done sets.
    static func nextUndoneSet(in workout: WorkoutRecord) -> SetLocation? {
        let entries = workout.orderedExercises
        // The set that was completed last; of two sets with the same time, the later one in the workout.
        var last: (entryIndex: Int, set: SetRecord, completedAt: Date)?
        for (index, entry) in entries.enumerated() {
            for set in entry.orderedSets {
                guard let completedAt = set.completedAt else { continue }
                if let current = last, current.completedAt > completedAt { continue }
                last = (index, set, completedAt)
            }
        }
        var order: [Int] = []
        if let last {
            order += supersetOrder(after: last.set, entryIndex: last.entryIndex, entries: entries, workout: workout)
            order += Array(last.entryIndex..<entries.count)
            order += Array(0..<last.entryIndex)
        } else {
            order = Array(entries.indices)
        }
        for index in order {
            let sets = entries[index].orderedSets
            guard let setIndex = sets.firstIndex(where: { !$0.isDone }) else { continue }
            return SetLocation(
                entry: entries[index],
                entryIndex: index,
                set: sets[setIndex],
                setIndex: setIndex,
                number: workingNumbers(of: entries[index])[sets[setIndex].id]
            )
        }
        return nil
    }

    /// The members of the superset of the set that was just done, in the order they should be looked
    /// at for the next set. Empty for an exercise that is in no superset.
    private static func supersetOrder(
        after set: SetRecord,
        entryIndex: Int,
        entries: [WorkoutExerciseRecord],
        workout: WorkoutRecord
    ) -> [Int] {
        guard let group = entries[entryIndex].supersetGroup else { return [] }
        let members = entries.indices.filter { entries[$0].supersetGroup == group }
        guard members.count > 1 else { return [] }
        if case let .continueSuperset(nextID) = RestTimerRules.decision(afterCompletingSet: set.id, in: workout),
           let next = entries.firstIndex(where: { $0.id == nextID }) {
            return [next]
        }
        func doneRounds(_ index: Int) -> Int {
            entries[index].sets.count(where: { $0.isDone && $0.type != .warmup })
        }
        return members.sorted { lhs, rhs in
            let left = doneRounds(lhs)
            let right = doneRounds(rhs)
            return left != right ? left < right : lhs < rhs
        }
    }

    /// `true` when the exercise has a working set that is not done and does not hold `weightKg`: taking
    /// a suggested weight would change something. With no such set the prefill already matches and the
    /// button that applies the weight is not shown.
    static func hasOpenWorkingSet(in entry: WorkoutExerciseRecord, notAt weightKg: Double) -> Bool {
        entry.sets.contains { set in
            guard !set.isDone, set.type == .working else { return false }
            guard let current = set.weightKg else { return true }
            return !Units.isSameWeight(current, weightKg)
        }
    }

    // MARK: Weight and reps steps

    /// The step used when an exercise has none (0 or less): 2.5 kg.
    static let fallbackStepKg = 2.5

    /// The largest weight the editor accepts, in the display unit.
    static let maximumDisplayWeight = 9999.0

    /// The largest number of reps the editor accepts.
    static let maximumReps = 999

    /// What one tap on − or + changes, in the display unit.
    ///
    /// In kg it is the exercise's own step. In lb it is the plate pair that stands for that step in a
    /// gym with pound plates: twice the number, rounded to half a pound (2.5 kg → 5 lb, 1.25 kg → 2.5 lb,
    /// 5 kg → 10 lb, 1 kg → 2 lb), never less than 0.5 lb.
    static func displayStep(stepKg: Double, unit: WeightUnit) -> Double {
        let base = stepKg.isFinite && stepKg > 0 ? stepKg : fallbackStepKg
        switch unit {
        case .kg:
            return Units.removingNoise(base)
        case .lb:
            return max(0.5, Units.round(base * 2, toStep: 0.5))
        }
    }

    /// The weight in kg after one tap on − or +.
    ///
    /// The step is taken from the value as it is shown, in the display unit, and the result is stored
    /// in kg without rounding, so the number on screen moves by exactly one step. A blank weight
    /// becomes one step with +, and stays blank with −. The weight never goes below zero.
    static func steppedWeight(_ weightKg: Double?, up: Bool, stepKg: Double, unit: WeightUnit) -> Double? {
        let step = displayStep(stepKg: stepKg, unit: unit)
        guard let weightKg, weightKg.isFinite else {
            return up ? Units.kilograms(fromDisplayValue: step, in: unit) : nil
        }
        let shown = Units.displayValue(kilograms: weightKg, in: unit)
        let next = min(max(0, Units.removingNoise(shown + (up ? step : -step))), maximumDisplayWeight)
        return Units.kilograms(fromDisplayValue: next, in: unit)
    }

    /// The reps after one tap on − or +. A blank value becomes the bottom of the exercise's rep range
    /// with + (1 when the range is not known), and stays blank with −.
    static func steppedReps(_ reps: Int?, up: Bool, repMin: Int) -> Int? {
        guard let reps else {
            return up ? max(1, repMin) : nil
        }
        return min(max(0, reps + (up ? 1 : -1)), maximumReps)
    }

    // MARK: Typed values

    /// The text of a weight field for a stored weight: the number in the display unit, or nothing for a
    /// weight that is not recorded.
    static func weightFieldText(_ weightKg: Double?, unit: WeightUnit) -> String {
        guard weightKg != nil else { return "" }
        return Formatting.weight(kilograms: weightKg, in: unit)
    }

    /// The text of a reps field.
    static func repsFieldText(_ reps: Int?) -> String {
        reps.map(String.init) ?? ""
    }

    /// What is kept of text typed into a decimal field: Western digits and one decimal point, with at
    /// most `maxIntegerDigits` digits before it and `maxFractionDigits` after it. A comma is read as the
    /// decimal point, digits of other scripts are converted, everything else is dropped.
    static func sanitizedDecimal(_ text: String, maxIntegerDigits: Int = 4, maxFractionDigits: Int = 2) -> String {
        var integer = ""
        var fraction = ""
        var hasPoint = false
        for character in text {
            if character.isNumber, let digit = character.wholeNumberValue, digit < 10 {
                if hasPoint {
                    if fraction.count < maxFractionDigits { fraction.append(String(digit)) }
                } else if integer.count < maxIntegerDigits {
                    integer.append(String(digit))
                }
            } else if character == "." || character == "," || character == "\u{066B}" {
                guard !hasPoint, maxFractionDigits > 0 else { continue }
                hasPoint = true
            }
        }
        guard hasPoint else { return integer }
        return (integer.isEmpty ? "0" : integer) + "." + fraction
    }

    /// What is kept of text typed into a whole-number field: at most `maxDigits` Western digits.
    static func sanitizedInteger(_ text: String, maxDigits: Int = 3) -> String {
        sanitizedDecimal(text, maxIntegerDigits: maxDigits, maxFractionDigits: 0)
    }

    /// The weight in kg for the text of a weight field; `nil` for an empty field.
    static func weightKg(fromFieldText text: String, unit: WeightUnit) -> Double? {
        NumberInput.kilograms(sanitizedDecimal(text), unit: unit)
    }

    /// `true` when the text of a weight field shows the stored weight: nothing has to be written.
    /// A weight is never written back from its own display text (42.5 kg is shown as 93.5 lb, and
    /// 93.5 lb is 42.41 kg).
    static func fieldText(_ text: String, shows weightKg: Double?, unit: WeightUnit) -> Bool {
        let typed = NumberInput.decimal(sanitizedDecimal(text))
        let shown = weightKg.map { Units.displayValue(kilograms: $0, in: unit) }
        switch (typed, shown) {
        case (nil, nil): return true
        case let (typed?, shown?): return abs(typed - shown) < 0.000_001
        default: return false
        }
    }

    // MARK: RIR

    /// The whole RIR values of the quick row: 0, 1, 2, 3 and 4 ("4+").
    static let wholeRIRValues: [Double] = [0, 1, 2, 3, 4]

    /// The half steps of the quick row, shown as ranges: 0–1, 1–2, 2–3, 3–4.
    static let halfRIRValues: [Double] = [0.5, 1.5, 2.5, 3.5]

    /// A file-name-safe token for an RIR value, for accessibility identifiers: `none`, `0`, `0.5`, `4`.
    static func rirToken(_ rir: Double?) -> String {
        guard let rir else { return "none" }
        return Formatting.number(rir, maxDecimals: 1)
    }

    // MARK: Search

    /// `true` when every word of `search` occurs in `name`, ignoring case and accents. An empty search
    /// matches everything.
    static func matches(name: String, search: String) -> Bool {
        let words = search.split(whereSeparator: \.isWhitespace)
        return words.allSatisfy { word in
            name.range(of: String(word), options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    // MARK: Finish

    /// `true` when finishing saves something: at least one set is marked done, or the workout has a
    /// cardio entry. A workout with neither would be saved empty; the finish sheet offers to discard it.
    static func hasSomethingToSave(_ summary: FinishSummary, workout: WorkoutRecord) -> Bool {
        summary.hasDoneSets || !workout.cardio.isEmpty
    }
}
