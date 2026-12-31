import Foundation
import LiftCore

/// The decisions of the workout screen that need no store: where the workout goes on, steps of the numbers and what may
/// be typed.
enum WorkoutLogic {
    // MARK: Where the workout goes on

    /// A set with its exercise and its number. Warm-ups have no number.
    struct SetLocation: Equatable, Sendable {
        var entry: WorkoutExerciseRecord
        var set: SetRecord
        var number: Int?
    }

    static func location(ofSet setID: UUID, in workout: WorkoutRecord) -> SetLocation? {
        for entry in workout.orderedExercises {
            guard let set = entry.sets.first(where: { $0.id == setID }) else { continue }
            return SetLocation(entry: entry, set: set, number: entry.number(ofSet: setID))
        }
        return nil
    }

    /// The swap list: exercises for the same muscle, first the ones that were done before, the latest on top, then the
    /// others by name. When there is none, what the engine offers.
    static func swapList(_ candidates: [SwapCandidate]) -> [SwapCandidate] {
        let same = candidates.filter(\.isSameMuscleGroup)
        guard !same.isEmpty else { return Array(candidates.prefix(12)) }
        let known = same.filter { $0.lastResult != nil }
            .sorted { ($0.lastResult?.date ?? .distantPast) > ($1.lastResult?.date ?? .distantPast) }
        let new = same.filter { $0.lastResult == nil }
            .sorted { $0.exercise.name.localizedStandardCompare($1.exercise.name) == .orderedAscending }
        return Array((known + new).prefix(12))
    }

    /// The exercise to open a workout at: the first with a set to do, else the last.
    static func firstOpenEntry(in workout: WorkoutRecord) -> WorkoutExerciseRecord? {
        workout.orderedExercises.first { $0.hasOpenSets } ?? workout.orderedExercises.last
    }

    /// Where the workout goes on from `entryID`: the first other exercise with a set to do, from the top, so one that was
    /// skipped comes back. Inside a superset its other exercises come first. `nil`: nothing is left. An exercise that is
    /// logged early moves ahead of the skipped ones (`WorkoutEditor.logSet`).
    static func nextOpenEntry(after entryID: UUID, in workout: WorkoutRecord) -> WorkoutExerciseRecord? {
        (RestTimerRules.supersetMembers(of: entryID, in: workout) + workout.orderedExercises)
            .first { $0.id != entryID && $0.hasOpenSets }
    }

    /// Where to go after a set of `entryID` was logged; `nil`: stay. Exercises of a superset take turns, one set each.
    static func entryAfterLogging(in entryID: UUID, wasWarmup: Bool = false, decision: RestDecision, workout: WorkoutRecord) -> UUID? {
        guard let entry = workout.exercises.first(where: { $0.id == entryID }) else { return nil }
        if case .continueSuperset(let next) = decision, workout.exercises.first(where: { $0.id == next })?.hasOpenSets == true {
            return next
        }
        let members = RestTimerRules.supersetMembers(of: entryID, in: workout)
        if members.count > 1, !wasWarmup {
            // The member that is furthest behind, the first of them.
            let open = members.filter(\.hasOpenSets)
            let next = open.enumerated().min { left, right in
                let a = left.element.countedSets.count(where: \.isDone), b = right.element.countedSets.count(where: \.isDone)
                return (a, left.offset) < (b, right.offset)
            }?.element
            if let next { return next.id == entryID ? nil : next.id }
        }
        if entry.hasOpenSets { return nil }
        return nextOpenEntry(after: entryID, in: workout)?.id
    }

    // MARK: Steps

    static let maximumDisplayWeight = 9999.0
    static let maximumReps = 999

    /// One tap of plus or minus in the unit that is shown.
    static func displayStep(stepKg: Double, unit: WeightUnit) -> Double {
        WeightSteps.displayStep(stepKg: stepKg, unit: unit)
    }

    /// The weight after `steps` taps. A missing weight starts at one step; below zero there is nothing.
    static func steppedWeight(_ weightKg: Double?, steps: Int, stepKg: Double, unit: WeightUnit) -> Double? {
        let step = displayStep(stepKg: stepKg, unit: unit)
        guard let weightKg, weightKg.isFinite else {
            return steps > 0 ? Units.kilograms(fromDisplayValue: step * Double(steps), in: unit) : nil
        }
        let shown = Units.displayValue(kilograms: weightKg, in: unit)
        let next = min(max(0, Units.removingNoise(shown + Double(steps) * step)), maximumDisplayWeight)
        return Units.kilograms(fromDisplayValue: next, in: unit)
    }

    static func steppedReps(_ reps: Int?, steps: Int, repMin: Int) -> Int? {
        guard let reps else { return steps > 0 ? max(1, repMin) : nil }
        return min(max(0, reps + steps), maximumReps)
    }

    // MARK: Typing

    static func weightFieldText(_ weightKg: Double?, unit: WeightUnit) -> String {
        weightKg == nil ? "" : Formatting.weight(kilograms: weightKg, in: unit)
    }

    /// What is left of `text` when only a number may be typed: "4 2,5" is "42.5".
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

    static func sanitizedInteger(_ text: String, maxDigits: Int = 3) -> String {
        sanitizedDecimal(text, maxIntegerDigits: maxDigits, maxFractionDigits: 0)
    }

    /// What a field of the keypad holds until the first key: nothing that is seen, but something that "delete" takes away.
    /// The old number is drawn beside it, so the first digit replaces it without the text of the field being written
    /// again. Writing it back would lose the second of two quick keys.
    static let untouchedField = "\u{200B}"

    /// The number in a field of the keypad.
    static func typed(_ text: String, isWeight: Bool) -> String {
        isWeight ? sanitizedDecimal(text) : sanitizedInteger(text)
    }

    /// Whether a field holds more than its number: a letter that was pasted, a digit too many. Only then it is written again.
    static func holdsMore(_ text: String, than number: String) -> Bool {
        let shown = text.replacing(untouchedField, with: "").replacing(",", with: ".").replacing("\u{066B}", with: ".")
        return shown != number && "0" + shown != number
    }
}

extension WorkoutExerciseRecord {
    var hasOpenSets: Bool { sets.contains { !$0.isDone } }

    /// The number of a set as it is counted on screen: 1 is the first set that is no warm-up. `nil` for a warm-up.
    func number(ofSet setID: UUID) -> Int? {
        countedSets.firstIndex { $0.id == setID }.map { $0 + 1 }
    }
}

extension WorkoutRecord {
    /// Everything is ticked: nothing is left to do, and something was done.
    var isAllDone: Bool {
        exercises.contains { !$0.sets.isEmpty } && !exercises.contains(where: \.hasOpenSets)
    }
}
