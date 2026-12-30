import LiftCore
import LiftData
import SwiftUI

/// [19]: both numbers large, the keypad of the system below. "Done" keeps them, the cross puts the old ones back.
/// It never logs a set.
struct WorkoutTypingView: View {
    let model: WorkoutModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var focus: SetNumbers.Field?

    var body: some View {
        GeometryReader { geometry in
            let isLow = geometry.size.height < 480 || dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        GlassButton(systemImage: "xmark", label: "Close", id: "typing.close") { model.cancelTyping() }
                        Spacer()
                    }
                    WorkoutHead(
                        exercise: exercise, title: exercise.map { LTR.isolate($0.name) } ?? "", titleStyle: .heading, second: second,
                        size: isLow ? 44 : 64
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, isLow ? 8 : 16)
                    HStack(alignment: .top, spacing: Theme.Spacing.s) {
                        TypedNumber(model: model, field: .weight, unit: weightUnit, focus: $focus, height: isLow ? 88 : 120)
                        TypedNumber(
                            model: model, field: .reps, unit: String(localized: "reps", comment: "Unit under the number of repetitions"),
                            focus: $focus, height: isLow ? 88 : 120
                        )
                    }
                    .padding(.top, isLow ? 12 : 48)
                    Text(verbatim: WorkoutWords.takers(model.typedTakers) ?? " ")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .accessibilityHidden(model.typedTakers.isEmpty)
                        .padding(.top, isLow ? 8 : 24)
                    buttons.padding(.top, isLow ? 8 : 40)
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.bottom, Theme.Spacing.s)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onAppear { focus = model.typing?.field }
        .onChange(of: model.typing?.field) { _, field in
            if let field { focus = field }
        }
        .onChange(of: focus) { _, field in
            if let field { model.focusTyped(field) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("typing")
    }

    private var otherField: LocalizedStringResource {
        model.typing?.field == .weight
            ? LocalizedStringResource("Reps", comment: "Keypad: goes to the field for the repetitions")
            : LocalizedStringResource("Weight", comment: "Body measurement: body weight")
    }

    private var buttons: some View {
        FlexRow(spacing: 10) {
            QuietButton(otherField, height: Theme.Size.quietButton) { model.switchTypedField() }
                .accessibilityIdentifier("typing.switch")
                .flex(1)
            MainButton("Done") { model.finishTyping() }
                .accessibilityIdentifier("typing.done")
                .flex(1.4)
        }
    }

    private var entry: WorkoutExerciseRecord? {
        guard let changing = model.changing else { return model.currentEntry }
        return model.workout?.exercises.first { $0.id == changing.entryID }
    }

    private var exercise: ExerciseRecord? { entry.flatMap { model.exercise($0) } }

    private var weightUnit: String { WorkoutWords.unitLine(model.unit, load: exercise?.loadType ?? .total) }

    private var second: String {
        guard let entry else { return "" }
        if let changing = model.changing {
            let result = WorkoutWords.result(of: changing.original, exercise: exercise, unit: model.unit)
            let name = WorkoutWords.setName(number: entry.number(ofSet: changing.original.id))
            return String(localized: "\(name), it was \(result)", comment: "Keypad of a set that is changed: Set 1, it was 45 kg × 11")
        }
        guard let set = model.currentSet, let number = entry.number(ofSet: set.id) else { return WorkoutWords.setName(number: nil) }
        let count = entry.countedSets.count
        if case .noHistory = entry.suggestion?.reason {
            return String(localized: "Set \(number) of \(count). Start light.", comment: "Keypad: the first time of an exercise")
        }
        return String(localized: "Set \(number) of \(count)", comment: "Workout: the set that is next, of all sets of the exercise")
    }
}

private struct TypedNumber: View {
    let model: WorkoutModel
    let field: SetNumbers.Field
    let unit: String
    @FocusState.Binding var focus: SetNumbers.Field?
    let height: CGFloat

    @Environment(\.workoutColors) private var colors
    @State private var text = ""

    private var stored: String { (field == .weight ? model.typing?.weight : model.typing?.reps) ?? "" }
    private var isActive: Bool { model.typing?.field == field }

    var body: some View {
        VStack(spacing: 6) {
            TextField(text: $text) { Text(verbatim: Formatting.blank) }
                .font(.system(size: size, design: .rounded).monospacedDigit())
                .foregroundStyle(isActive ? Theme.ink : Theme.sub)
                .multilineTextAlignment(.center)
                .keyboardType(field == .weight ? .decimalPad : .numberPad)
                .focused($focus, equals: field)
                .tint(colors.edge)
                .environment(\.layoutDirection, .leftToRight)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay {
                    if isActive {
                        RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(colors.edge, lineWidth: 2)
                    }
                }
                .contentShape(.rect)
                .onTapGesture { focus = field }
                .accessibilityLabel(field == .weight ? Text("Weight", comment: "Body weight, as a heading") : Text("Repetitions", comment: "Name of the number of repetitions"))
                .accessibilityIdentifier("typing.\(field.rawValue)")
            Text(verbatim: unit)
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .onAppear { text = stored }
        .onChange(of: text) { _, new in
            model.typed(new, in: field)
            // The first digit replaces the number, and only a number may stand here.
            if stored != text { text = stored }
        }
    }

    private var size: CGFloat {
        let count = text.count
        let full: CGFloat = count <= 2 ? 86 : count == 3 ? 72 : count == 4 ? 60 : count == 5 ? 48 : 38
        return min(full, height * 0.75)
    }
}
