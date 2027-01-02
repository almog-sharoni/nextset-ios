import SwiftUI

/// The five answers to "How many more could you do?", and the cross that skips the question. The keys are those of the
/// question on the page of the workout: 0 to 4+, the chosen one dark.
///
/// ```swift
/// AnswerRow { reps in answer(reps) } onSkip: { skip() }          // 0…4; 4 means 4 or more
/// AnswerRow(chosen: 1...2) { … }                                // "change a set": no cross, 1 and 2 joined
/// ```
struct AnswerRow: View {
    private let chosen: ClosedRange<Int>?
    private let onAnswer: (Int) -> Void
    private let onSkip: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameters:
    ///   - chosen: The answer that is given; two neighbours for a half ("between 1 and 2").
    ///   - onSkip: The cross; leave it out where an answer is changed.
    init(chosen: ClosedRange<Int>? = nil, onAnswer: @escaping (Int) -> Void, onSkip: (() -> Void)? = nil) {
        self.chosen = chosen
        self.onAnswer = onAnswer
        self.onSkip = onSkip
    }

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        FlexRow(spacing: isLarge ? 5 : 8) {
            ForEach(0..<5) { answer in
                Button { onAnswer(answer) } label: { label(answer) }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityLabel(Text(verbatim: WorkoutText.spokenKey(answer)))
                    .accessibilityAddTraits(isChosen(answer) ? .isSelected : [])
                    .accessibilityIdentifier("answer.\(answer)")
            }
            if let onSkip {
                Button(action: onSkip) {
                    Image(systemName: "xmark")
                        .font(.system(size: isLarge ? 24 : 16, weight: .medium))
                        .foregroundStyle(Theme.sub)
                        .frame(maxWidth: .infinity, minHeight: height)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityLabel(Text("Skip the question", comment: "VoiceOver: the cross after the answers"))
                .accessibilityIdentifier("answer.skip")
                .flex(0.72)
            }
        }
        .frame(height: height)
        // Small is on the left in every language, as in the question on the page of the workout.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var height: CGFloat { isLarge ? 62 : 48 }

    private func isChosen(_ answer: Int) -> Bool { chosen?.contains(answer) ?? false }

    private func label(_ answer: Int) -> some View {
        // Two chosen neighbours become one shape: a small radius and a small gap where they meet.
        let isJoined = chosen.map { $0.count == 2 } ?? false
        let joinsNext = isJoined && answer == chosen?.lowerBound, joinsPrevious = isJoined && answer == chosen?.upperBound
        let round = height / 2
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: joinsPrevious ? 7 : round, bottomLeadingRadius: joinsPrevious ? 7 : round,
            bottomTrailingRadius: joinsNext ? 7 : round, topTrailingRadius: joinsNext ? 7 : round, style: .continuous
        )
        return text(answer)
            .foregroundStyle(isChosen(answer) ? Theme.page : Theme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                shape.fill(isChosen(answer) ? Theme.ink : Theme.soft)
                    .padding(.trailing, joinsNext ? -2 : 0)
                    .padding(.leading, joinsPrevious ? -2 : 0)
            }
    }

    private func text(_ answer: Int) -> some View {
        Text(verbatim: answer >= 4 ? LTR.isolate("4+") : "\(answer)")
            .font(.system(size: isLarge ? 34 : 23, design: .rounded))
    }
}
