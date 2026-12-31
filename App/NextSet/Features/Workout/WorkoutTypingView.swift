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
                    .padding(.horizontal, -4)
                    WorkoutHead(
                        exercise: exercise, title: exercise.map { LTR.isolate($0.name) } ?? "", titleStyle: .heading, second: second,
                        size: isLow ? 44 : 64
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, isLow ? 8 : 16)
                    FlexRow(spacing: 14) {
                        TypedNumber(model: model, field: .weight, unit: weightUnit, focus: $focus, height: isLow ? 88 : 120)
                            .flex(1.32)
                        TypedNumber(
                            model: model, field: .reps, unit: String(localized: "reps", bundle: .appLanguage, comment: "Unit under the number of repetitions"),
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
            : LocalizedStringResource("Weight of a set", comment: "VoiceOver and keypad: the weight that is lifted in a set")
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
            return String(localized: "\(name), it was \(result)", bundle: .appLanguage, comment: "Keypad of a set that is changed: Set 1, it was 45 kg × 11")
        }
        guard let set = model.currentSet, let number = entry.number(ofSet: set.id) else { return WorkoutWords.setName(number: nil) }
        let count = entry.countedSets.count
        if case .noHistory = entry.suggestion?.reason {
            return String(localized: "Set \(number) of \(count). Start light.", bundle: .appLanguage, comment: "Keypad: the first time of an exercise")
        }
        return String(localized: "Set \(number) of \(count)", bundle: .appLanguage, comment: "Workout: the set that is next, of all sets of the exercise")
    }
}

private struct TypedNumber: View {
    let model: WorkoutModel
    let field: SetNumbers.Field
    let unit: String
    @FocusState.Binding var focus: SetNumbers.Field?
    let height: CGFloat

    @Environment(\.workoutColors) private var colors
    @State private var text = WorkoutLogic.untouchedField

    private var stored: String { (field == .weight ? model.typing?.weight : model.typing?.reps) ?? "" }
    private var isActive: Bool { model.typing?.field == field }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                number
                // The field takes the keys; what is typed is drawn below it, as large as it fits.
                TextField(text: $text) { Text(verbatim: "") }
                    .font(.system(size: 40))
                    .foregroundStyle(.clear)
                    .tint(.clear)
                    .multilineTextAlignment(.center)
                    .keyboardType(field == .weight ? .decimalPad : .numberPad)
                    .focused($focus, equals: field)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
                    .accessibilityLabel(field == .weight ? Text("Weight of a set", comment: "VoiceOver and keypad: the weight that is lifted in a set") : Text("Repetitions", comment: "Name of the number of repetitions"))
                    .accessibilityValue(Text(verbatim: stored))
                    .accessibilityIdentifier("typing.\(field.rawValue)")
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(height: height)
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(colors.edge, lineWidth: 2)
                }
            }
            .contentShape(.rect)
            .onTapGesture { focus = field }
            Text(verbatim: unit)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .onChange(of: text) { _, new in
            model.typed(new, in: field)
            if WorkoutLogic.holdsMore(new, than: stored) { text = stored }
        }
    }

    private var number: some View {
        GeometryReader { geometry in
            let size = min(86, height * 0.72, (geometry.size.width - 22) / max(1, widthOfDigits))
            HStack(spacing: 3) {
                Text(verbatim: stored.isEmpty && !isActive ? Formatting.blank : stored)
                    .font(.system(size: size, design: .rounded).monospacedDigit())
                    .tracking(-0.025 * size)
                    .foregroundStyle(isActive ? Theme.ink : Theme.sub)
                    .fixedSize()
                if isActive { Caret(height: size * 0.78) }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// In parts of the font size.
    private var widthOfDigits: CGFloat {
        stored.reduce(0) { $0 + ($1 == "." ? 0.28 : 0.62) }
    }
}

/// The blinking line behind the last digit.
private struct Caret: View {
    let height: CGFloat

    @Environment(\.workoutColors) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: 0.5)) { context in
            let isOn = reduceMotion || LaunchEnvironment.isUITesting || Int(context.date.timeIntervalSinceReferenceDate * 2).isMultiple(of: 2)
            Capsule().fill(colors.edge).frame(width: 3, height: height).opacity(isOn ? 1 : 0)
        }
    }
}
