import LiftCore
import LiftData
import SwiftUI

/// The editor of one exercise of a workout of the plan (a plan item): planned sets, rep range, rest
/// time and weight step.
///
/// Rep range, rest and step come from the exercise unless this workout sets its own value. Every
/// section shows the exercise's value ("Exercise default: 8–12 reps"); a value set here is marked
/// "Custom for this workout" and has a **Use exercise default** button that removes it. Every change
/// is saved at once and applies from the next workout.
///
/// Identifiers: `screen.plan.item` (the list), `planItem.name`, and for each of `planItem.sets`,
/// `planItem.repMin`, `planItem.repMax`, `planItem.rest`, `planItem.step` the elements `.value`,
/// `.decrement` and `.increment`; `planItem.reps.custom` / `.reset` / `.default`, the same for
/// `planItem.rest` and `planItem.step`; `planItem.replace`, `planItem.remove`.
struct PlanItemEditorView: View {
    let dayID: UUID
    let itemID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var item: PlanItemRecord?
    @State private var exercise: ExerciseRecord?
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?
    @State private var isReplacing = false

    var body: some View {
        List {
            if let failure {
                Section {
                    ErrorState(failure) { load() }
                        .listRowBackground(Color.clear)
                }
            } else if let item {
                headerSection(exercise)
                setsSection(item)
                if let exercise {
                    repsSection(item, exercise)
                    restSection(item, exercise)
                    stepSection(item, exercise)
                }
                removeSection
            } else if hasLoaded {
                Section {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text("Exercise not found", comment: "Title shown when an exercise no longer exists")
                            .font(.headline)
                            .accessibilityIdentifier("planItem.notFound")
                        Text("It may have been deleted.", comment: "Shown under 'not found' titles")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityIdentifier("screen.plan.item")
        .navigationTitle(Text(verbatim: exercise?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Stamp(plans: services.changes.plans, exercises: services.changes.exercises)) {
            load()
        }
        .sheet(isPresented: $isReplacing) {
            ExercisePickerSheet(title: "Replace exercise", excluding: Set([item?.exerciseID].compactMap { $0 })) { picked in
                perform { try services.plans.replaceExercise(ofItem: itemID, with: picked.id, now: services.now()) }
            }
        }
        .planSaveErrorAlert($saveError)
    }

    // MARK: Sections

    private func headerSection(_ exercise: ExerciseRecord?) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                if let exercise {
                    // An exercise name is data: shown as typed, in any language.
                    Text(verbatim: exercise.name)
                        .font(.headline)
                        .accessibilityIdentifier("planItem.name")
                    Text(verbatim: ExercisePickerSheet.caption(of: exercise))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Exercise not found", comment: "Title shown when an exercise no longer exists")
                        .font(.headline)
                        .accessibilityIdentifier("planItem.name")
                    Text("It may have been deleted.", comment: "Shown under 'not found' titles")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        } footer: {
            Text("Changes apply from the next workout.", comment: "Plan editor: footer under the exercise of a workout")
        }
    }

    private func setsSection(_ item: PlanItemRecord) -> some View {
        let sets = item.plannedSets
        return Section {
            PlanStepperRow(
                title: String(localized: "Sets", comment: "Plan editor: the planned working sets of an exercise"),
                value: LTR.isolate(String(sets)),
                spokenValue: String(sets),
                identifier: "planItem.sets",
                canDecrement: sets > PlanEditing.plannedSetsRange.lowerBound,
                canIncrement: sets < PlanEditing.plannedSetsRange.upperBound,
                onDecrement: { setSets(sets - 1) },
                onIncrement: { setSets(sets + 1) }
            )
        }
    }

    private func repsSection(_ item: PlanItemRecord, _ exercise: ExerciseRecord) -> some View {
        let low = min(item.repMin(for: exercise), item.repMax(for: exercise))
        let high = max(item.repMin(for: exercise), item.repMax(for: exercise))
        let range = PlanEditing.repsRange
        let isCustom = item.repMinOverride != nil || item.repMaxOverride != nil
        return Section {
            PlanStepperRow(
                title: String(localized: "Lowest reps", comment: "Plan editor: the bottom of the rep range"),
                value: LTR.isolate(String(low)),
                spokenValue: String(low),
                identifier: "planItem.repMin",
                canDecrement: low > range.lowerBound,
                canIncrement: low < range.upperBound,
                onDecrement: { setReps(low: low - 1, high: high) },
                onIncrement: { setReps(low: low + 1, high: max(high, low + 1)) }
            )
            PlanStepperRow(
                title: String(localized: "Highest reps", comment: "Plan editor: the top of the rep range"),
                value: LTR.isolate(String(high)),
                spokenValue: String(high),
                identifier: "planItem.repMax",
                canDecrement: high > range.lowerBound,
                canIncrement: high < range.upperBound,
                onDecrement: { setReps(low: min(low, high - 1), high: high - 1) },
                onIncrement: { setReps(low: low, high: high + 1) }
            )
            customRows(isCustom: isCustom, identifier: "planItem.reps") {
                update { $0.repMinOverride = nil; $0.repMaxOverride = nil }
            }
        } header: {
            Text("Rep range", comment: "Plan editor and exercise editor: the range of reps to aim for")
        } footer: {
            defaultLine(RepsText.target(low: exercise.repMin, high: exercise.repMax), identifier: "planItem.reps")
        }
    }

    private func restSection(_ item: PlanItemRecord, _ exercise: ExerciseRecord) -> some View {
        let rest = max(0, item.restSeconds(for: exercise))
        let range = PlanEditing.restSecondsRange
        let step = PlanEditing.restSecondsStep
        return Section {
            PlanStepperRow(
                title: String(localized: "Rest", comment: "Rest between sets"),
                value: DurationText.clock(TimeInterval(rest)),
                spokenValue: DurationText.spokenCountdown(TimeInterval(rest)),
                identifier: "planItem.rest",
                canDecrement: rest > range.lowerBound,
                canIncrement: rest < range.upperBound,
                onDecrement: { setRest(max(range.lowerBound, ((rest - 1) / step) * step)) },
                onIncrement: { setRest(min(range.upperBound, (rest / step + 1) * step)) }
            )
            customRows(isCustom: item.restSecondsOverride != nil, identifier: "planItem.rest") {
                update { $0.restSecondsOverride = nil }
            }
        } header: {
            Text("Rest", comment: "Rest between sets")
        } footer: {
            defaultLine(DurationText.clock(TimeInterval(exercise.restSeconds)), identifier: "planItem.rest")
        }
    }

    private func stepSection(_ item: PlanItemRecord, _ exercise: ExerciseRecord) -> some View {
        let unit = settings.weightUnit
        let stepKg = item.stepKg(for: exercise)
        let larger = PlanEditing.stepKg(above: stepKg, in: unit)
        let smaller = PlanEditing.stepKg(below: stepKg, in: unit)
        return Section {
            PlanStepperRow(
                title: String(localized: "Weight step", comment: "Plan editor: by how much the weight goes up when a step is earned"),
                value: PlanText.step(stepKg, unit: unit),
                spokenValue: WeightDisplay.spoken(WeightSteps.stepKg(stepKg, unit: unit), unit: unit),
                identifier: "planItem.step",
                canDecrement: smaller != nil,
                canIncrement: larger != nil,
                onDecrement: { if let smaller { setStep(smaller) } },
                onIncrement: { if let larger { setStep(larger) } }
            )
            customRows(isCustom: item.stepKgOverride != nil, identifier: "planItem.step") {
                update { $0.stepKgOverride = nil }
            }
        } header: {
            Text("Weight step", comment: "Plan editor: by how much the weight goes up when a step is earned")
        } footer: {
            defaultLine(PlanText.step(exercise.stepKg, unit: unit), identifier: "planItem.step")
        }
    }

    private var removeSection: some View {
        Section {
            Button {
                isReplacing = true
            } label: {
                Label {
                    Text("Replace exercise", comment: "Plan editor: button and sheet title: put another exercise in this place of the workout")
                } icon: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("planItem.replace")

            Button(role: .destructive) {
                remove()
            } label: {
                Label {
                    Text("Remove from workout", comment: "Plan editor: button that removes an exercise from a workout of the plan; it can be undone")
                } icon: {
                    Image(systemName: "trash")
                        .accessibilityHidden(true)
                }
                .foregroundStyle(Theme.negative)
            }
            .accessibilityIdentifier("planItem.remove")
        } footer: {
            Text(
                "Replacing keeps the sets and the place in the workout. Rep range, rest and weight step become those of the new exercise.",
                comment: "Plan editor: footer under the replace and remove buttons of an exercise of a workout"
            )
        }
    }

    /// The rows of a value this workout set itself: the mark and the button that removes it.
    @ViewBuilder
    private func customRows(isCustom: Bool, identifier: String, reset: @escaping () -> Void) -> some View {
        if isCustom {
            Label {
                Text("Custom for this workout", comment: "Plan editor: marks a value that differs from the exercise's own")
            } icon: {
                Image(systemName: "slider.horizontal.3")
                    .accessibilityHidden(true)
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("\(identifier).custom")

            Button(action: reset) {
                Label {
                    Text("Use exercise default", comment: "Plan editor: button that removes a value set for this workout")
                } icon: {
                    Image(systemName: "arrow.uturn.backward")
                        .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("\(identifier).reset")
        }
    }

    /// "Exercise default: 8–12 reps": the exercise's own value, under the section.
    private func defaultLine(_ value: String, identifier: String) -> some View {
        Text("Exercise default: \(value)", comment: "Plan editor: the exercise's own value under a setting; the placeholder is the value, e.g. 8–12 reps")
            .accessibilityIdentifier("\(identifier).default")
    }

    // MARK: Reading

    private func load() {
        do {
            let day = try services.plans.planDay(id: dayID)
            let found = day?.items.first { $0.id == itemID }
            item = found
            if let found {
                exercise = try services.exercises.exercise(id: found.exerciseID)
            } else {
                exercise = nil
            }
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    /// What the screen depends on.
    private struct Stamp: Equatable {
        var plans: Int
        var exercises: Int
    }

    // MARK: Writing

    /// Runs a change, shows why it failed if it did, and reads the item again.
    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            saveError = String(describing: error)
        }
        load()
    }

    /// Changes the item in the store.
    private func update(_ edit: (inout PlanItemRecord) -> Void) {
        perform { try services.plans.updateItem(itemID, now: services.now(), edit) }
    }

    private func setSets(_ sets: Int) {
        let range = PlanEditing.plannedSetsRange
        let value = min(max(sets, range.lowerBound), range.upperBound)
        update { $0.plannedSets = value }
    }

    /// Sets both ends of the rep range for this workout.
    private func setReps(low: Int, high: Int) {
        let range = PlanEditing.repsRange
        let newLow = min(max(low, range.lowerBound), range.upperBound)
        let newHigh = min(max(high, newLow), range.upperBound)
        update { edited in
            edited.repMinOverride = newLow
            edited.repMaxOverride = newHigh
        }
    }

    private func setRest(_ seconds: Int) {
        update { $0.restSecondsOverride = seconds }
    }

    private func setStep(_ kilograms: Double) {
        update { $0.stepKgOverride = kilograms }
    }

    private func remove() {
        var isRemoved = false
        perform {
            try services.plans.deleteItem(itemID, now: services.now(), undo: services.undo)
            isRemoved = true
        }
        if isRemoved {
            dismiss()
        }
    }
}

#Preview("Exercise of a workout") {
    NavigationStack {
        PlanItemEditorView(dayID: SeedData.PlanID.upperA, itemID: SeedData.examplePlan().orderedDays[0].orderedItems[0].id)
    }
    .shellPreviewEnvironment()
}
