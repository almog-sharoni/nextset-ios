import LiftCore
import LiftData
import SwiftUI

/// Fewest reps, most reps, rest and step of an exercise as stepper rows (drawings 54 and 55), for a ``FormCard``.
/// Fewest and most push each other, so they never cross. A tap on a number types it.
///
/// Identifiers for UI tests: `<prefix>.repMin`, `.repMax`, `.rest`, `.step` (adjustable rows).
struct ExerciseNumberRows: View {
    let draft: ExerciseDraft
    let identifierPrefix: String
    /// Applies a change to the draft.
    let change: ((inout ExerciseDraft) -> Void) -> Void
    let ask: (TextPrompt) -> Void

    @Environment(SharedSettings.self) private var settings

    var body: some View {
        let range = ExerciseDraft.Limits.reps
        StepperRow(
            "Fewest reps", value: String(draft.repMin),
            canDecrease: draft.repMin > range.lowerBound, canIncrease: draft.repMin < range.upperBound
        ) { steps in
            setFewest(draft.repMin + steps)
        } onType: {
            type(String(localized: "Fewest reps", bundle: .appLanguage, comment: "The bottom of the rep range"), draft.repMin) { setFewest($0) }
        }
        .cardRow()
        .accessibilityIdentifier("\(identifierPrefix).repMin")
        RowLine()
        StepperRow(
            "Most reps", value: String(draft.repMax),
            canDecrease: draft.repMax > range.lowerBound, canIncrease: draft.repMax < range.upperBound
        ) { steps in
            setMost(draft.repMax + steps)
        } onType: {
            type(String(localized: "Most reps", bundle: .appLanguage, comment: "The top of the rep range"), draft.repMax) { setMost($0) }
        }
        .cardRow()
        .accessibilityIdentifier("\(identifierPrefix).repMax")
        RowLine()
        restRow
        RowLine()
        stepRow
    }

    private var restRow: some View {
        let range = ExerciseDraft.Limits.restSeconds
        let rest = draft.restSeconds
        return StepperRow(
            "Rest", value: DurationText.clock(TimeInterval(rest)),
            spokenValue: LibraryText.spokenRest(seconds: rest),
            canDecrease: rest > range.lowerBound, canIncrease: rest < range.upperBound
        ) { steps in
            change { $0.restSeconds = PlanEditing.restSeconds(rest, steps: steps) }
        }
        .cardRow()
        .accessibilityIdentifier("\(identifierPrefix).rest")
    }

    private var stepRow: some View {
        let unit = settings.weightUnit
        let stepKg = draft.stepKg(unit: unit) ?? 2.5
        let larger = PlanEditing.stepKg(above: stepKg, in: unit)
        let smaller = PlanEditing.stepKg(below: stepKg, in: unit)
        return StepperRow(
            "Go up by", value: unit.measure(draft.stepText),
            spokenValue: WeightDisplay.spoken(stepKg, unit: unit),
            canDecrease: smaller != nil, canIncrease: larger != nil
        ) { steps in
            if let next = steps > 0 ? larger : smaller {
                change { $0.stepText = ExerciseDraft.stepText(kilograms: next, unit: unit) }
            }
        } onType: {
            ask(TextPrompt(
                title: String(localized: "Go up by", bundle: .appLanguage, comment: "Exercise: how much the weight goes up"),
                text: draft.stepText, keyboard: .decimalPad
            ) { text in
                change { $0.stepText = text }
            })
        }
        .cardRow()
        .accessibilityIdentifier("\(identifierPrefix).step")
    }

    private func setFewest(_ value: Int) {
        let range = ExerciseDraft.Limits.reps
        let fewest = min(max(value, range.lowerBound), range.upperBound)
        change {
            $0.repMin = fewest
            $0.repMax = max($0.repMax, fewest)
        }
    }

    private func setMost(_ value: Int) {
        let range = ExerciseDraft.Limits.reps
        let most = min(max(value, range.lowerBound), range.upperBound)
        change {
            $0.repMax = most
            $0.repMin = min($0.repMin, most)
        }
    }

    private func type(_ title: String, _ value: Int, save: @escaping (Int) -> Void) {
        ask(TextPrompt(title: title, text: String(value), keyboard: .numberPad) { text in
            if let number = NumberInput.decimal(text) {
                save(Int(number.rounded()))
            }
        })
    }
}
