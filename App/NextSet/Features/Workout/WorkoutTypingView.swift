import LiftCore
import LiftData
import SwiftUI

/// The weight of a set, large, with the keypad of the system below (contract 4.10): on the page for the set that comes next
/// or that was saved without one, and in "Change a set". "Done" keeps it, the cross puts the old one back. It never saves a
/// set. The repetitions have the dial.
struct WorkoutTypingView: View {
    let model: WorkoutModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        GeometryReader { geometry in
            let isLow = geometry.size.height < 480 || dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: 0) {
                    HStack {
                        GlassButton(systemImage: "xmark", label: "Close", id: "typing.close") { model.dropTypedWeight() }
                        Spacer()
                    }
                    .padding(.horizontal, -4)
                    WorkoutHead(
                        exercise: exercise, title: exercise.map { LTR.isolate($0.name) } ?? "", titleStyle: .heading, second: second,
                        size: isLow ? 44 : 64
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, isLow ? 8 : 16)
                    TypedWeight(model: model, unit: weightUnit, height: isLow ? 88 : 120)
                        .frame(maxWidth: 260)
                        .padding(.top, isLow ? 12 : 48)
                    Text(verbatim: WorkoutWords.takers(model.typedTakers) ?? " ")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .accessibilityHidden(model.typedTakers.isEmpty)
                        .padding(.top, isLow ? 8 : 24)
                    MainButton("Done") { model.keepTypedWeight() }
                        .accessibilityIdentifier("typing.done")
                        .padding(.top, isLow ? 8 : 40)
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.bottom, Theme.Spacing.s)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("typing")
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

private struct TypedWeight: View {
    let model: WorkoutModel
    let unit: String
    let height: CGFloat

    @Environment(\.workoutColors) private var colors

    private var typed: String { model.typedNumber }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                number
                // The field takes the keys; what is typed is drawn below it, as large as it fits.
                KeypadField(
                    label: String(localized: "Weight of a set", bundle: .appLanguage, comment: "VoiceOver and keypad: the weight that is lifted in a set"),
                    value: typed
                ) { text in
                    model.typed(text)
                    return typed
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(height: height)
            .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(colors.edge, lineWidth: 2) }
            Text(verbatim: unit)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
    }

    private var number: some View {
        GeometryReader { geometry in
            let size = min(86, height * 0.72, (geometry.size.width - 22) / max(1, widthOfDigits))
            HStack(spacing: 3) {
                Text(verbatim: typed)
                    .font(.system(size: size, design: .rounded).monospacedDigit())
                    .tracking(-0.025 * size)
                    .foregroundStyle(Theme.ink)
                    .fixedSize()
                Caret(height: size * 0.78)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// In parts of the font size.
    private var widthOfDigits: CGFloat {
        typed.reduce(0) { $0 + ($1 == "." ? 0.28 : 0.62) }
    }
}

/// The unseen field that takes the keys of the number pad. Every key goes to the model in the moment it is pressed, and
/// nothing is written back into the field unless it holds more than a number: a text field of SwiftUI takes its text from a
/// binding, and digits that are typed while the keypad is still coming up can be lost on that way.
struct KeypadField: UIViewRepresentable {
    let label: String
    /// What VoiceOver reads: the number as it is drawn.
    let value: String
    /// Takes the text of the field and says which number that is.
    let onText: (String) -> String

    func makeUIView(context: Context) -> Field {
        let field = Field()
        field.text = WorkoutLogic.untouchedField
        field.keyboardType = .decimalPad
        field.textAlignment = .center
        field.textColor = .clear
        field.tintColor = .clear
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.accessibilityIdentifier = "typing.weight"
        field.addAction(UIAction { [weak field] _ in field?.report() }, for: .editingChanged)
        return field
    }

    func updateUIView(_ field: Field, context: Context) {
        field.onText = onText
        field.number = value
        field.accessibilityLabel = label
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Field, context: Context) -> CGSize? { proposal.replacingUnspecifiedDimensions() }

    class Field: UITextField {
        var onText: ((String) -> String)?
        var number = ""

        func report() {
            guard let onText, let text else { return }
            #if DEBUG
            DialTrace.shared.note("key")
            #endif
            number = onText(text)
            if WorkoutLogic.holdsMore(text, than: number) { self.text = number }
        }

        override var accessibilityValue: String? {
            get { number }
            set {}
        }

        private var asking: Task<Void, Never>?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            asking?.cancel()
            guard window != nil else { return }
            becomeFirstResponder()
            // The system may refuse while it is busy, or take the keypad back: the first one of a day can need seconds to
            // load. A field without a keypad would be a dead end, so it asks again for a while.
            asking = Task { [weak self] in
                for wait in [0.1, 0.2, 0.3, 0.4, 0.5, 0.5, 1, 1, 2, 2, 4] {
                    try? await Task.sleep(for: .seconds(wait))
                    guard !Task.isCancelled, let self, window != nil else { return }
                    guard !isFirstResponder else { continue }
                    #if DEBUG
                    DialTrace.shared.note("no keypad")
                    #endif
                    becomeFirstResponder()
                }
            }
        }

        /// The next key always goes behind the last one.
        override func closestPosition(to point: CGPoint) -> UITextPosition? { endOfDocument }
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
