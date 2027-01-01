import LiftCore
import SwiftUI

/// The one line under the clock: done earlier, taking turns, or why the question is asked (contract 4.5, 9).
enum BlockLineContent: Equatable {
    /// "Did it earlier? **Keep 0:40**", with the time as it is now.
    case late(LateLog, guess: String)
    /// "Taking turns with Lat Pulldown. **Stop**"
    case turns(String)
    case reason(String)

    /// Seconds that the news about taking turns stays.
    private static let turnsShown: TimeInterval = 6

    /// - Parameters:
    ///   - asks: The question stands on the page.
    ///   - staysLong: With VoiceOver the line is there longer: it has to be found first.
    @MainActor
    static func current(_ model: WorkoutModel, asks: Bool, staysLong: Bool) -> BlockLineContent? {
        let now = model.services.now()
        if let late = model.lateLog(for: staysLong ? 30 : LateLog.shownFor) { return .late(late, guess: WorkoutText.lateLog(late.guess, now: now)) }
        // The other one of the two, seen from the exercise whose number stands on the page.
        if let turns = model.newTurns, let here = model.location(ofSet: turns.causedBy), let since = here.set.completedAt,
           let name = model.turnsPartnerName(of: here.entry.id),
           now.timeIntervalSince(since) < (staysLong ? 30 : turnsShown) {
            return .turns(name)
        }
        if asks, let hint = WorkoutHints.current(for: model), hint.place == .clock { return .reason(hint.text) }
        return nil
    }

    var first: String {
        switch self {
        case .late: WorkoutText.didItEarlier()
        case .turns(let name): WorkoutText.takingTurns(with: name)
        case .reason(let text): text
        }
    }

    /// The bold part.
    var second: String? {
        switch self {
        case .late(_, let guess): guess
        case .turns: WorkoutText.stopTurns()
        case .reason: nil
        }
    }
}

/// Draws that line in the colour it is told, or is the one a finger finds (``PrintLineStyle``).
struct BlockLine: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    let content: BlockLineContent?
    let style: PrintLineStyle

    @WordScale private var scale

    var body: some View {
        ZStack {
            if let content {
                line(content)
                    .id(content.first)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: content?.first)
    }

    private func line(_ content: BlockLineContent) -> some View {
        let gap = 5.0, second = content.second
        let width = WordFit.width(content.first, size: 16 * scale) + (second.map { WordFit.width($0, size: 16 * scale, weight: .semibold) + gap } ?? 0)
        let size = 16 * scale * min(1, places.room / width)
        // The two parts stand in the middle together, without the room around them.
        let parts = HStack(spacing: 0) {
            first(content, size: size)
            if let second {
                let label = word(second, size: size, weight: .semibold).padding(.leading, gap).padding(.trailing, 14).frame(height: 44)
                if style.isTouchable {
                    Button { take(content) } label: { label }
                        .buttonStyle(WordButtonStyle())
                        .accessibilityIdentifier(content.isLate ? "workout.line.keep" : "workout.line.stop")
                } else {
                    label.accessibilityHidden(true)
                }
            }
        }
        .padding(.leading, second == nil ? 0 : 14)
        return Group {
            if style.isTouchable {
                parts
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("workout.line")
            } else {
                // Only drawn: one line for the eye, one for a finger and for VoiceOver.
                parts.allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private func first(_ content: BlockLineContent, size: CGFloat) -> some View {
        let text = word(content.first, size: size, weight: .regular).frame(height: 44)
        if case .late(let late, _) = content, style.isTouchable {
            Menu {
                ForEach(late.options, id: \.self) { option in
                    Button { model.setEnded(option.choice) } label: {
                        Text(verbatim: WorkoutText.lateLog(option, now: model.services.now()))
                    }
                }
            } label: {
                text.contentShape(.rect)
            }
            .accessibilityIdentifier("workout.line.options")
        } else {
            text.accessibilityHidden(!style.isTouchable)
        }
    }

    private func word(_ text: String, size: CGFloat, weight: Font.Weight) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: weight, design: .rounded).monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(style.color)
    }

    private func take(_ content: BlockLineContent) {
        switch content {
        case .late(let late, _): model.setEnded(late.guess.choice)
        case .turns: model.stopTurns()
        case .reason: break
        }
        Haptics.play(.selection, settings: model.services.settings)
    }
}

private extension BlockLineContent {
    var isLate: Bool { if case .late = self { true } else { false } }
}

/// A hint of the first workout at the foot of the block, with its cross.
struct FootHint: View {
    let model: WorkoutModel
    let places: WorkoutPlaces
    let hint: WorkoutHint

    @WordScale private var scale
    @Environment(\.workoutColors) private var colors

    var body: some View {
        let room = places.width - 112
        return ZStack(alignment: .topLeading) {
            Text(verbatim: hint.text)
                .font(.system(size: WordFit.size(hint.text, 16 * scale, weight: .medium, in: room), weight: .medium, design: .rounded))
                .lineLimit(1)
                .fixedSize()
                .frame(width: places.width, height: 22)
                .offset(y: places.block.hintRow - 11)
                .accessibilityIdentifier(hint.identifier)
                .accessibilitySortPriority(20)
            Button { WorkoutHints.close(for: model) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .opacity(0.7)
                    .frame(width: 58, height: 46)
            }
            .buttonStyle(WordButtonStyle())
            .accessibilityLabel(Text(verbatim: WorkoutText.closeHints()))
            .accessibilityIdentifier("hint.close")
            .accessibilitySortPriority(19)
            .frame(width: places.width, alignment: .trailing)
            .offset(y: places.block.hintRow - 23)
        }
        .foregroundStyle(PrintColors(colors).onLift)
        .frame(width: places.width, height: places.height, alignment: .topLeading)
    }
}
