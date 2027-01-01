import SwiftUI

/// The line above the chips: what was done last or which set is next, and one action (docs/DESIGN.md 5.4).
///
/// ```swift
/// SetLine("Set 1 of 3") { Text("last time 40 kg × 12").foregroundStyle(Theme.sub) }
/// SetLine(verbatim: "Set 1: 45 kg × 11, 2 more possible", isDone: true) { SetLineUndo("Undo set 1") { undo() } }
/// SetLine("How many more reps could you do?", isQuestion: true) { SetLineUndo("Undo set 1") { undo() } }
/// ```
struct SetLine<Trailing: View>: View {
    private let text: Text
    private let isDone: Bool
    private let isQuestion: Bool
    private let trailing: Trailing

    @Environment(\.workoutColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameter isQuestion: Semibold, for the question above the answers.
    init(_ text: LocalizedStringResource, isDone: Bool = false, isQuestion: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.text = Text(text)
        self.isDone = isDone
        self.isQuestion = isQuestion
        self.trailing = trailing()
    }

    init(verbatim text: String, isDone: Bool = false, @ViewBuilder trailing: () -> Trailing) {
        self.text = Text(verbatim: text)
        self.isDone = isDone
        isQuestion = false
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 7) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(colors.text)
                        .frame(width: 19)
                        .accessibilityHidden(true)
                }
                text
                    .font(.system(size: size, weight: isQuestion ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
                .font(.system(size: size, design: .rounded))
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
        }
        .frame(minHeight: 44)
    }

    /// 16, and 32 at accessibility sizes: the line stands above controls that do not grow either.
    private var size: CGFloat { dynamicTypeSize.isAccessibilitySize ? 32 : 16 }
}

/// "Undo" at the end of a ``SetLine``.
struct SetLineUndo: View {
    let spoken: String
    let action: () -> Void

    /// - Parameter spoken: What VoiceOver reads: "Undo the answer", "Undo set 1".
    init(_ spoken: String, action: @escaping () -> Void) {
        self.spoken = spoken
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            // Grey in every workout: in the colour of a red one it would look like delete.
            HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.backward")
                    .imageScale(.small)
                    .accessibilityHidden(true)
                Text("Undo", comment: "Button: take the last step back")
            }
            .fontWeight(.semibold)
            .foregroundStyle(Theme.sub)
            .minimumHitTarget()
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityIdentifier("setLine.undo")
    }
}

/// One thin bar per exercise at the top of the workout: done grey, the current one filled as far as its sets.
///
/// ```swift
/// ExerciseBars(parts: workout.exercises.map { Double($0.done) / Double($0.count) }, current: index)
/// ```
///
/// Hidden from VoiceOver: "2 of 7" says it.
struct ExerciseBars: View {
    /// The done part (0…1) of every exercise.
    let parts: [Double]
    let current: Int

    @Environment(\.workoutColors) private var colors

    var body: some View {
        HStack(spacing: parts.count > 12 ? 3 : 5) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                Capsule().fill(Theme.soft2)
                    .overlay {
                        GeometryReader { geometry in
                            Capsule().fill(index == current ? colors.printed : Theme.faint)
                                .frame(width: geometry.size.width * min(max(part, 0), 1))
                        }
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// The 1 pt line between two rows.
struct RowLine: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
            .accessibilityHidden(true)
    }
}
