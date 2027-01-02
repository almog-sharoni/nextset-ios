import LiftCore
import LiftData
import SwiftUI

/// What stands under the printed number while the rest runs: the question, its answer and "Start now" (contract 3.3, 4.4).
///
/// The number, its neighbours and the word below it belong to the ``PrintBlock``.
struct RestPage: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    /// The set that is printed.
    let setID: UUID
    let question: RestQuestion
    /// The print is over.
    let isSettled: Bool
    /// The name of the next exercise stands above the weight: "Start now" ends where its target begins.
    let nextZone: Double?
    let onAnswer: (Int) -> Void
    let onAskAgain: () -> Void

    @WordScale private var scale
    @Environment(\.workoutColors) private var colors

    /// The line with the answer comes up under the finger: the second tap of a double one must not ask again.
    @State private var answerWakes = -TimeInterval.infinity

    private var block: PrintGeometry { places.block }
    private var rir: Double? { model.location(ofSet: setID)?.set.rir }

    var body: some View {
        ZStack(alignment: .topLeading) {
            QuestionView(places: places, isAsking: question == .asking, chosen: rir.map { min(4, Int($0)) }, onAnswer: onAnswer)
            if question == .answered, let text = WorkoutText.answer(rir) { answer(text) }
            if question != .asking, isSettled, lacksWeight { whichWeight }
            startNow
        }
        .frame(width: places.width, height: places.height, alignment: .topLeading)
        .onChange(of: question) { old, new in
            if old == .asking, new == .answered { answerWakes = Uptime.now + 0.5 }
        }
    }

    // MARK: The answer

    private func answer(_ text: String) -> some View {
        Button {
            if Uptime.now >= answerWakes { onAskAgain() }
        } label: {
            HStack(spacing: 5) {
                Text(verbatim: text).font(.system(size: 17 * scale, weight: .medium, design: .rounded))
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).opacity(0.55).padding(.top, 2)
            }
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minWidth: 120)
            .frame(height: max(50, block.answerHeight - 2))
        }
        .buttonStyle(WordButtonStyle())
        .accessibilityHint(Text(verbatim: WorkoutText.question()))
        .accessibilityIdentifier("workout.answer")
        .accessibilitySortPriority(80)
        .frame(width: places.width)
        .onGlass(y: block.answerTop - 3)
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.13).delay(0.13)), removal: .opacity.animation(.easeOut(duration: 0.1))))
    }

    // MARK: "Which weight?"

    private var lacksWeight: Bool {
        guard let location = model.location(ofSet: setID) else { return false }
        return location.set.weightKg == nil && !model.isBodyweight(model.exercise(location.entry))
    }

    /// The word is the caption of the printed number; here is what a finger finds.
    private var whichWeight: some View {
        let height = 44.0
        return Button { model.typeWeight(ofDone: setID) } label: {
            Color.clear.frame(width: WordFit.width(WorkoutText.whichWeight(), size: 20 * scale, weight: .semibold) + 28, height: height)
        }
        .buttonStyle(WordButtonStyle())
        .accessibilityLabel(Text(verbatim: WorkoutText.whichWeight()))
        .accessibilityIdentifier("workout.whichWeight")
        .accessibilitySortPriority(81)
        .frame(width: places.width)
        .onGlass(y: block.answerTop - 6 - height)
    }

    // MARK: "Start now"

    private var startNow: some View {
        let height = min(block.isLargeText ? 52.0 : 47.0, nextZone.map { $0 - block.startTop } ?? .infinity)
        return Button { model.startNow() } label: {
            Text(verbatim: WorkoutText.startNow())
                .font(.system(size: 19 * scale, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(colors.text)
                .padding(.horizontal, 14)
                .frame(height: block.startHeight)
                .frame(height: max(height, 40), alignment: .top)
        }
        .buttonStyle(WordButtonStyle())
        .accessibilityShowsLargeContentViewer { Text(verbatim: WorkoutText.startNow()) }
        .accessibilityIdentifier("workout.startNow")
        .accessibilitySortPriority(78)
        .frame(width: places.width)
        .onGlass(y: block.startTop)
    }
}

/// What the page asks about the printed set.
enum RestQuestion: Equatable {
    /// Nothing: not asked, not yet, or closed without an answer.
    case none
    case asking
    case answered
}

/// "How many more could you do?" with its five keys. They come one after the other; the chosen one turns dark and glides to
/// the middle, where the answer then stands. Small is on the left in every language.
private struct QuestionView: View {
    let places: WorkoutPlaces
    let isAsking: Bool
    let chosen: Int?
    let onAnswer: (Int) -> Void

    @WordScale private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The key that was just tapped and now glides to the middle.
    @State private var picked: Int?
    @State private var wakes = TimeInterval.infinity
    /// The key under the finger.
    @State private var pressed: Int?

    private var block: PrintGeometry { places.block }
    private var keyWidth: Double { (places.width - 80) / 5 }
    private func middle(of key: Int) -> Double { WorkoutPlaces.margin + (keyWidth + 8) * Double(key) + keyWidth / 2 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // What is seen fades and glides after the answer; what a finger and VoiceOver find is gone at once.
            Group {
                text
                ForEach(0..<5) { key($0) }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            if isAsking {
                Group {
                    spokenText
                    ForEach(0..<5) { target($0) }
                }
                .transition(.identity)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(80)
        .onChange(of: isAsking, initial: true) { _, asks in
            // A finger that was on its way to something else must not answer.
            wakes = asks ? Uptime.now + (reduceMotion ? 0.15 : 0.3) : .infinity
            pressed = nil
            if asks { picked = nil }
        }
    }

    private var text: some View {
        let question = WorkoutText.question()
        return Text(verbatim: question)
            .font(.system(size: WordFit.size(question, 18 * scale, weight: .medium, in: places.room), weight: .medium, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(Theme.ink)
            .frame(width: places.width, height: block.questionHeight)
            .opacity(isAsking ? 1 : 0)
            .animation(.easeOut(duration: 0.13), value: isAsking)
            .onGlass(y: block.questionTop)
    }

    private var spokenText: some View {
        Color.clear
            .frame(width: places.width, height: block.questionHeight)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: WorkoutText.question()))
            .accessibilityAddTraits([.isHeader, .isStaticText])
            .accessibilityIdentifier("workout.question")
            .accessibilitySortPriority(6)
            .onGlass(y: block.questionTop)
    }

    /// The place of a key that takes the finger: wider and higher than the key, without a gap to the next one.
    private func target(_ number: Int) -> some View {
        Button {
            guard Uptime.now >= wakes else { return }
            picked = number
            onAnswer(number)
        } label: {
            Color.clear.frame(width: keyWidth + 8, height: zone).contentShape(.rect)
        }
        .buttonStyle(KeyStyle { isPressed in
            if isPressed { pressed = number } else if pressed == number { pressed = nil }
        })
        .accessibilityLabel(Text(verbatim: WorkoutText.spokenKey(number)))
        .accessibilityInputLabels([Text(verbatim: WorkoutText.key(number))])
        .accessibilityAddTraits(chosen == number ? .isSelected : [])
        .accessibilityIdentifier("answer.\(number)")
        .accessibilitySortPriority(Double(5 - number))
        .onGlass(x: middle(of: number) - keyWidth / 2 - 4, y: block.answerTop - 3)
    }

    private var zone: Double { block.startTop - block.answerTop + 3 }

    private func key(_ number: Int) -> some View {
        let glides = !isAsking && picked == number && !reduceMotion
        let isLate = !isAsking && picked == nil
        let height = block.answerHeight
        return AnswerKey(number: number, isChosen: chosen == number, height: height)
            .scaleEffect(pressed == number ? 0.94 : 1)
            .animation(.easeOut(duration: 0.1), value: pressed)
            .frame(width: keyWidth)
            .padding(.top, 3)
            .frame(width: keyWidth + 8, height: zone, alignment: .top)
        // The motion is that of the drawing: each from 0.7 to 1 and 8 up, 36 ms apart.
        .animation(reduceMotion ? .easeOut(duration: 0.15) : isAsking ? .easeOut(duration: 0.18).delay(0.036 * Double(number)) : .easeOut(duration: 0.26)) {
            $0.scaleEffect(reduceMotion || isAsking ? 1 : glides ? 0.75 : isLate ? 0.7 : 1, anchor: UnitPoint(x: 0.5, y: (3 + height / 2) / zone))
                .offset(x: glides ? places.width / 2 - middle(of: number) : 0, y: isLate && !reduceMotion ? 8 : 0)
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.15)
                : isAsking ? .easeOut(duration: 0.12).delay(0.036 * Double(number)) : .easeOut(duration: 0.13).delay(glides ? 0.12 : 0)
        ) { $0.opacity(isAsking ? 1 : 0) }
        .onGlass(x: middle(of: number) - keyWidth / 2 - 4, y: block.answerTop - 3)
    }

    private struct KeyStyle: ButtonStyle {
        let onPress: (Bool) -> Void

        func makeBody(configuration: Configuration) -> some View {
            configuration.label.onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
        }
    }
}

/// One key of the question, on the page or on the colour of the end.
struct AnswerKey: View {
    let number: Int
    var isChosen = false
    let height: Double
    /// The key and its digits on the colour of the end: the pair of "Finish", the one that can be read there. `nil` on the page.
    var onColor: (key: Color, digits: Color)?

    @WordScale private var scale
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(verbatim: WorkoutText.key(number))
            .font(.system(size: 23 * scale, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(onColor?.digits ?? (isChosen ? Theme.page : Theme.ink))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(onColor?.key ?? (isChosen ? Theme.ink : Theme.soft), in: Capsule())
            .overlay {
                if contrast == .increased { Capsule().strokeBorder(onColor?.digits ?? Theme.sub, lineWidth: 1.5) }
            }
            .contentShape(Capsule())
    }
}
