import LiftCore
import LiftData
import SwiftUI

/// One exercise of a workout, opened in its place (drawing 52): sets, fewest and most reps, rest and step, Swap and
/// Take out. A value that differs from the exercise says so and can be put back.
///
/// A tap on the picture opens the page of the exercise; the name with the arrow closes the card.
///
/// Identifiers for UI tests: `planItem.picture` (how to do it), `planItem.header` (closes), `planItem.name`, `planItem.sets`, `planItem.repMin`,
/// `planItem.repMax`, `planItem.rest`, `planItem.step` (adjustable rows), `planItem.reps.reset`,
/// `planItem.rest.reset`, `planItem.step.reset`, `planItem.replace`, `planItem.remove`, `planItem.footer`.
struct PlanItemCard: View {
    let item: PlanItemRecord
    let exercise: ExerciseRecord?
    let identifier: String
    let onCollapse: () -> Void
    let onChange: (@escaping (inout PlanItemRecord) -> Void) -> Void
    let onType: (TextPrompt) -> Void
    let onSwap: () -> Void
    let onTakeOut: () -> Void
    let onHowTo: () -> Void

    @Environment(SharedSettings.self) private var settings
    @Environment(\.workoutColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.vertical, Theme.Spacing.s)

            FormCard {
                setsRow
                if let exercise {
                    RowLine()
                    repRows(exercise)
                    RowLine()
                    restRow(exercise)
                    RowLine()
                    stepRow(exercise)
                }
            }

            if let exercise {
                if let rule = rule(exercise) {
                    Text(verbatim: rule)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Theme.Spacing.s)
                        .padding(.top, Theme.Spacing.xs)
                        .accessibilityIdentifier("planItem.rule")
                }
                resets(exercise)
            }

            AdaptiveStack(spacing: Theme.Spacing.xl) {
                TextButton("Swap", systemImage: "arrow.right.arrow.left", kind: .neutral, action: onSwap)
                    .accessibilityIdentifier("planItem.replace")
                TextButton("Take out", systemImage: "trash", kind: .neutral, action: onTakeOut)
                    .accessibilityIdentifier("planItem.remove")
            }
            .padding(.top, Theme.Spacing.s)
            .padding(.horizontal, Theme.Spacing.s)

            Text("Changes start with the next workout.", comment: "Plan: under the numbers of an exercise")
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
                .padding(.horizontal, Theme.Spacing.s)
                .padding(.top, Theme.Spacing.xxs)
                .accessibilityIdentifier("planItem.footer")

            RowLine()
                .padding(.vertical, Theme.Spacing.m)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: Header

    private var header: some View {
        AdaptiveStack(spacing: Theme.Spacing.m, rowAlignment: .top) {
            if exercise != nil {
                Button(action: onHowTo) {
                    picture
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 20, height: 20)
                                .background(Theme.soft, in: Circle())
                        }
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text("How to do it", comment: "Plan: the picture of an exercise opens its page"))
                .accessibilityIdentifier("planItem.picture")
            } else {
                picture
            }
            VStack(alignment: .leading, spacing: 2) {
                Button(action: onCollapse) {
                    HStack(spacing: Theme.Spacing.xs) {
                        Text(verbatim: PlanText.name(of: exercise))
                            .typeStyle(.sheetTitle)
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("planItem.name")
                        Image(systemName: "chevron.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.faint)
                            .frame(width: 44, height: 44)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(Text(verbatim: PlanText.name(of: exercise)))
                .accessibilityIdentifier("planItem.header")
                if let cue {
                    Text(cue)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("planItem.cue")
                }
            }
        }
    }

    private var picture: some View {
        PersonCircle(exercise.map(ExerciseVisual.init) ?? ExerciseVisual(group: .other), size: 84)
    }

    /// The one sentence that says how the exercise is done, for those that have one.
    private var cue: LocalizedStringResource? {
        exercise.flatMap { ExerciseVisual($0).movement }.flatMap { ExerciseCue.text(for: $0.id) }
    }

    // MARK: Rows

    private var setsRow: some View {
        let sets = item.plannedSets
        let range = PlanEditing.plannedSetsRange
        return StepperRow(
            "Sets", value: String(sets),
            canDecrease: sets > range.lowerBound, canIncrease: sets < range.upperBound
        ) { steps in
            setSets(sets + steps)
        } onType: {
            type(String(localized: "Sets", bundle: .appLanguage, comment: "Plan: number of sets"), String(sets)) { setSets($0) }
        }
        .cardRow()
        .accessibilityIdentifier("planItem.sets")
    }

    @ViewBuilder
    private func repRows(_ exercise: ExerciseRecord) -> some View {
        let low = min(item.repMin(for: exercise), item.repMax(for: exercise))
        let high = max(item.repMin(for: exercise), item.repMax(for: exercise))
        let range = PlanEditing.repsRange
        // Fewest and most push each other, so they never cross.
        StepperRow(
            "Fewest reps", value: String(low),
            canDecrease: low > range.lowerBound, canIncrease: low < range.upperBound
        ) { steps in
            setReps(low: low + steps, high: max(high, low + steps))
        } onType: {
            type(String(localized: "Fewest reps", bundle: .appLanguage, comment: "The bottom of the rep range"), String(low)) { setReps(low: $0, high: max(high, $0)) }
        }
        .cardRow()
        .accessibilityIdentifier("planItem.repMin")
        RowLine()
        StepperRow(
            "Most reps", value: String(high),
            canDecrease: high > range.lowerBound, canIncrease: high < range.upperBound
        ) { steps in
            setReps(low: min(low, high + steps), high: high + steps)
        } onType: {
            type(String(localized: "Most reps", bundle: .appLanguage, comment: "The top of the rep range"), String(high)) { setReps(low: min(low, $0), high: $0) }
        }
        .cardRow()
        .accessibilityIdentifier("planItem.repMax")
    }

    private func restRow(_ exercise: ExerciseRecord) -> some View {
        let rest = max(0, item.restSeconds(for: exercise))
        let range = PlanEditing.restSecondsRange
        return StepperRow(
            "Rest", value: DurationText.clock(TimeInterval(rest)),
            spokenValue: DurationText.spokenCountdown(TimeInterval(rest)),
            canDecrease: rest > range.lowerBound, canIncrease: rest < range.upperBound
        ) { steps in
            let next = PlanEditing.restSeconds(rest, steps: steps)
            onChange { $0.restSecondsOverride = next }
        }
        .cardRow()
        .accessibilityIdentifier("planItem.rest")
    }

    private func stepRow(_ exercise: ExerciseRecord) -> some View {
        let unit = settings.weightUnit
        let stepKg = item.stepKg(for: exercise)
        let larger = PlanEditing.stepKg(above: stepKg, in: unit)
        let smaller = PlanEditing.stepKg(below: stepKg, in: unit)
        return StepperRow(
            "Go up by", value: PlanText.step(stepKg, unit: unit),
            spokenValue: WeightDisplay.spoken(WeightSteps.stepKg(stepKg, unit: unit), unit: unit),
            canDecrease: smaller != nil, canIncrease: larger != nil
        ) { steps in
            if let next = steps > 0 ? larger : smaller {
                onChange { $0.stepKgOverride = next }
            }
        }
        .cardRow()
        .accessibilityIdentifier("planItem.step")
    }

    private func rule(_ exercise: ExerciseRecord) -> String? {
        let low = min(item.repMin(for: exercise), item.repMax(for: exercise))
        let high = max(item.repMin(for: exercise), item.repMax(for: exercise))
        return PlanText.weightRule(
            fewest: low, most: high, stepKg: item.stepKg(for: exercise), loadType: exercise.loadType,
            unit: settings.weightUnit
        )
    }

    // MARK: Back to the exercise's own values

    @ViewBuilder
    private func resets(_ exercise: ExerciseRecord) -> some View {
        if item.repMinOverride != nil && item.repMinOverride != exercise.repMin
            || item.repMaxOverride != nil && item.repMaxOverride != exercise.repMax {
            reset(LTR.isolate(Formatting.repRange(exercise.repMin, exercise.repMax)), identifier: "planItem.reps.reset") {
                onChange { $0.repMinOverride = nil; $0.repMaxOverride = nil }
            }
        }
        if let rest = item.restSecondsOverride, rest != exercise.restSeconds {
            reset(DurationText.clock(TimeInterval(exercise.restSeconds)), identifier: "planItem.rest.reset") {
                onChange { $0.restSecondsOverride = nil }
            }
        }
        if let step = item.stepKgOverride, abs(step - exercise.stepKg) > 0.0001 {
            reset(PlanText.step(exercise.stepKg, unit: settings.weightUnit), identifier: "planItem.step.reset") {
                onChange { $0.stepKgOverride = nil }
            }
        }
    }

    private func reset(_ value: String, identifier: String, action: @escaping () -> Void) -> some View {
        let note = String(localized: "Only in this workout.", bundle: .appLanguage, comment: "Plan: a number that differs from the exercise's own")
        let back = String(localized: "Back to \(value)", bundle: .appLanguage, comment: "Plan: button that takes the exercise's own number again")
        return Button(action: action) {
            AdaptiveStack(spacing: 4) {
                Text(verbatim: note)
                    .foregroundStyle(Theme.sub)
                Text(verbatim: back)
                    .fontWeight(.semibold)
                    .foregroundStyle(colors.text)
            }
            .typeStyle(.second)
            .frame(maxWidth: .infinity, alignment: .leading)
            .minimumHitTarget()
        }
        .buttonStyle(FadingButtonStyle())
        .padding(.horizontal, Theme.Spacing.s)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(verbatim: "\(note) \(back)"))
        .accessibilityIdentifier(identifier)
    }

    // MARK: Writing

    private func setSets(_ sets: Int) {
        let range = PlanEditing.plannedSetsRange
        let value = min(max(sets, range.lowerBound), range.upperBound)
        onChange { $0.plannedSets = value }
    }

    private func setReps(low: Int, high: Int) {
        let range = PlanEditing.repsRange
        let newLow = min(max(low, range.lowerBound), range.upperBound)
        let newHigh = min(max(high, newLow), range.upperBound)
        onChange {
            $0.repMinOverride = newLow
            $0.repMaxOverride = newHigh
        }
    }

    private func type(_ title: String, _ value: String, save: @escaping (Int) -> Void) {
        onType(TextPrompt(title: title, text: value, keyboard: .numberPad) { text in
            if let number = NumberInput.decimal(text) {
                save(Int(number.rounded()))
            }
        })
    }
}
