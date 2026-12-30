import LiftCore
import LiftData
import SwiftUI

/// "Change a set" of a past workout: weight, repetitions, what was still possible, the kind of the set, delete. Every
/// change is stored at once.
///
/// Identifiers for UI tests: `pastSet.sheet`, the parts' own (`setNumbers.weight|reps`, `answer.0…4`),
/// `pastSet.half`, `pastSet.type`, `pastSet.delete`, `pastSet.save`.
struct PastSetSheet: View {
    let workoutID: UUID
    let setID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var record: SetRecord?
    @State private var stepKg = 2.5
    @State private var typing: SetNumbers.Field?
    @State private var typed = ""
    @State private var saveFailed = false

    private var unit: WeightUnit { settings.weightUnit }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.m) {
                SheetHeader("Change a set") { dismiss() }
                if let record {
                    editor(record)
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("pastSet.sheet")
        }
        .screenBackground()
        .presentationDetents([.large])
        .alert(Text(verbatim: typing == .reps
            ? String(localized: "Repetitions", comment: "Name of the number of repetitions")
            : String(localized: "Weight", comment: "Body weight, as a heading")), isPresented: Binding(
            get: { typing != nil }, set: { if !$0 { typing = nil } }
        )) {
            TextField(text: $typed) { Text(verbatim: "") }
                .keyboardType(typing == .reps ? .numberPad : .decimalPad)
                .accessibilityIdentifier("pastSet.field")
            Button { commit() } label: {
                Text("Done", comment: "Button: close a sheet or dismiss a message")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        }
        .saveFailedAlert("Not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $saveFailed) {
            load()
        }
        .onAppear { load() }
    }

    @ViewBuilder
    private func editor(_ set: SetRecord) -> some View {
        let weight = set.weightKg.map { Formatting.weight(kilograms: $0, in: unit) } ?? Formatting.blank
        SetNumbers(
            weight: .init(
                weight, unit: unit.symbol, name: String(localized: "Weight", comment: "Body weight, as a heading"),
                spoken: WeightDisplay.spoken(set.weightKg, unit: unit)
            ),
            reps: .init(
                RepsText.value(set.reps), unit: String(localized: "reps", comment: "Unit under the number of repetitions"),
                name: String(localized: "Repetitions", comment: "Name of the number of repetitions"),
                spoken: RepsText.spoken(set.reps)
            ),
            onStep: { field, steps in step(field, steps) },
            onType: { field in
                typed = field == .weight
                    ? set.weightKg.map { Formatting.weight(kilograms: $0, in: unit) } ?? ""
                    : set.reps.map(String.init) ?? ""
                typing = field
            }
        )
        Text("How many more reps could you do?", comment: "Question after a set")
            .typeStyle(.body)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
        AnswerRow(chosen: chosen(set.rir)) { answer in
            // A tap on the chosen one takes it back.
            update { $0.rir = chosen($0.rir) == answer...answer ? nil : Double(answer) }
        }
        if let rir = set.rir, rir < RIR.maximum {
            Toggle(isOn: Binding(
                get: { rir != rir.rounded(.down) },
                set: { isHalf in update { $0.rir = rir.rounded(.down) + (isHalf ? 0.5 : 0) } }
            )) {
                Text("Between \(Int(rir)) and \(Int(rir) + 1)", comment: "Change a set: half a repetition")
                    .typeStyle(.sentence)
            }
            .accessibilityIdentifier("pastSet.half")
        }
        Picker(selection: Binding(get: { set.type }, set: { type in update { $0.type = type } })) {
            ForEach(SetType.allCases, id: \.self) { type in
                Text(verbatim: type.displayName()).tag(type)
            }
        } label: {
            Text("Set type", comment: "Change a set: warm-up, drop set, to failure")
        }
        .accessibilityIdentifier("pastSet.type")
        QuietButton("Delete set", systemImage: "trash", role: .destructive, height: Theme.Size.quietButton) { delete() }
            .accessibilityIdentifier("pastSet.delete")
        MainButton("Save") {
            update { if !$0.isDone { $0.completedAt = services.now() } }
            dismiss()
        }
        .accessibilityIdentifier("pastSet.save")
    }

    private func chosen(_ rir: Double?) -> ClosedRange<Int>? {
        guard let rir = RIR.normalized(rir) else { return nil }
        let low = min(max(Int(rir.rounded(.down)), 0), 4)
        let high = min(max(Int(rir.rounded(.up)), 0), 4)
        return low...high
    }

    private func step(_ field: SetNumbers.Field, _ steps: Int) {
        update { set in
            switch field {
            case .weight:
                let step = WorkoutLogic.displayStep(stepKg: stepKg, unit: unit)
                let shown = set.weightKg.map { Units.convert($0, from: .kg, to: unit) } ?? 0
                let next = max(0, ((shown + Double(steps) * step) * 100).rounded() / 100)
                set.weightKg = Units.kilograms(fromDisplayValue: next, in: unit)
            case .reps:
                set.reps = max(0, (set.reps ?? 0) + steps)
            }
        }
    }

    private func commit() {
        let text = typed.trimmingCharacters(in: .whitespaces)
        let field = typing
        update { set in
            // An emptied field is an unknown value, never 0.
            if field == .weight {
                if text.isEmpty { set.weightKg = nil }
                else if let value = NumberInput.kilograms(text, unit: unit), value >= 0 { set.weightKg = value }
            } else {
                if text.isEmpty { set.reps = nil }
                else if let value = NumberInput.decimal(text), value >= 0, value < 10_000 { set.reps = Int(value) }
            }
        }
    }

    private func update(_ change: (inout SetRecord) -> Void) {
        do {
            _ = try services.workouts.updateSet(setID, in: workoutID, now: services.now(), change)
            load()
        } catch {
            saveFailed = true
        }
    }

    private func delete() {
        do {
            _ = try services.workouts.removeSet(setID, in: workoutID, now: services.now(), undo: services.undo)
            dismiss()
        } catch {
            saveFailed = true
        }
    }

    private func load() {
        do {
            let workout = try services.workouts.workout(id: workoutID)
            let entry = workout?.exercises.first { $0.sets.contains { $0.id == setID } }
            record = entry?.sets.first { $0.id == setID }
            if let entry { stepKg = entry.stepKg }
        } catch {
            saveFailed = true
        }
    }
}
