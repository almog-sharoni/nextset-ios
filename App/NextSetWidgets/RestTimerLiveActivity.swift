import ActivityKit
import AppIntents
import LiftCore
import SwiftUI
import WidgetKit

/// The Live Activity of the rest timer: the Lock Screen banner and the Dynamic Island (compact,
/// minimal, expanded). The app starts and updates it (`RestTimerLiveActivityDriver`); the content is
/// `RestTimerAttributes.ContentState`.
///
/// - The countdown is drawn by the system from the end date (`Text(timerInterval:)`), so it runs
///   without the app.
/// - "+0:30" and "Skip" are `LiveActivityIntent`s (`RestTimerIntents.swift`): the system runs them in
///   the app's process, also while the app is suspended.
/// - At the end date the content goes stale and the activity says "Rest over" with a "Done" button.
/// - Leading and trailing follow the language, so the layout mirrors in Hebrew; the digits stay left
///   to right. Text uses Dynamic Type styles up to the first accessibility size: the system gives a
///   Live Activity at most 160 pt of height, and larger text would be cut off.
struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            RestTimerLockScreenView(state: context.state, isStale: context.isStale)
        } dynamicIsland: { context in
            let state = context.state
            let isFinished = state.isFinished(isStale: context.isStale, at: .now)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestTimerTitle(state: state, isFinished: isFinished)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestTimerCountdown(state: state, isFinished: isFinished)
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        RestTimerProgress(state: state, isFinished: isFinished)
                        RestTimerButtons(isFinished: isFinished)
                    }
                }
            } compactLeading: {
                Image(systemName: isFinished ? "bell.fill" : "timer")
                    .accessibilityLabel(RestTimerTitle.title(isFinished: isFinished))
            } compactTrailing: {
                RestTimerCountdown(state: state, isFinished: isFinished)
                    .font(.system(.body, design: .rounded, weight: .semibold))
            } minimal: {
                if isFinished {
                    Image(systemName: "bell.fill")
                        .accessibilityLabel(RestTimerTitle.title(isFinished: true))
                } else {
                    ProgressView(timerInterval: state.countdownRange, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.circular)
                    .accessibilityLabel(RestTimerTitle.title(isFinished: false))
                }
            }
        }
    }
}

/// The Lock Screen banner: what the rest is for, the countdown, the progress and the two buttons.
struct RestTimerLockScreenView: View {
    /// What the activity shows.
    let state: RestTimerAttributes.ContentState
    /// `ActivityViewContext.isStale`: the end date has passed.
    let isStale: Bool

    var body: some View {
        let isFinished = state.isFinished(isStale: isStale, at: .now)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                RestTimerTitle(state: state, isFinished: isFinished)
                Spacer(minLength: 8)
                RestTimerCountdown(state: state, isFinished: isFinished)
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
            }
            RestTimerProgress(state: state, isFinished: isFinished)
            RestTimerButtons(isFinished: isFinished)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// "Rest" (or "Rest over") and the name of the exercise.
struct RestTimerTitle: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool

    /// The words that say what the activity is about.
    static func title(isFinished: Bool) -> Text {
        isFinished
            ? Text("Rest over", comment: "Live Activity of the rest timer: the rest time has passed")
            : Text("Rest", comment: "Live Activity of the rest timer: title while the rest runs")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Self.title(isFinished: isFinished)
            } icon: {
                Image(systemName: isFinished ? "bell.fill" : "timer")
            }
            .font(isFinished ? .headline : .subheadline)
            .foregroundStyle(isFinished ? .primary : .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            // One element that reads the words; the symbol alone would be read by its name.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.title(isFinished: isFinished))
            if !state.exerciseName.isEmpty {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: state.exerciseName)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }
}

/// The time left, counted down by the system; "0:00" when the rest is over.
struct RestTimerCountdown: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool

    var body: some View {
        // `Text(timerInterval:)` takes all the width it is offered. A hidden text of the widest value
        // gives the countdown its natural size.
        Text(verbatim: widestValue)
            .hidden()
            .overlay(alignment: .trailing) {
                if isFinished {
                    Text(verbatim: Formatting.duration(0))
                } else {
                    Text(timerInterval: state.countdownRange, countsDown: true)
                        .multilineTextAlignment(.trailing)
                }
            }
            .monospacedDigit()
            .lineLimit(1)
            // Digits read left to right in every language.
            .environment(\.layoutDirection, .leftToRight)
    }

    private var widestValue: String {
        let length = state.endDate.timeIntervalSince(state.startDate)
        return length >= 3600 ? "0:00:00" : (length >= 600 ? "00:00" : "0:00")
    }
}

/// How much of the rest has passed.
struct RestTimerProgress: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool

    var body: some View {
        Group {
            if isFinished {
                ProgressView(value: 1)
            } else {
                ProgressView(timerInterval: state.countdownRange, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
            }
        }
        .progressViewStyle(.linear)
        .tint(.primary)
        // The countdown says the same in digits.
        .accessibilityHidden(true)
    }
}

/// "+0:30" and "Skip" while the rest runs; "Done" when it is over.
struct RestTimerButtons: View {
    let isFinished: Bool

    var body: some View {
        HStack(spacing: 12) {
            if isFinished {
                Button(intent: DismissRestTimerIntent()) {
                    Text("Done", comment: "Live Activity of the rest timer: closes the message that the rest is over")
                        .modifier(RestTimerButtonLabel())
                }
            } else {
                Button(intent: ExtendRestTimerIntent()) {
                    // "+0:30", left to right in every language.
                    Text(verbatim: "\u{2066}+" + Formatting.duration(TimeInterval(RestTimerIntentAction.extensionSeconds)) + "\u{2069}")
                        .monospacedDigit()
                        .modifier(RestTimerButtonLabel())
                }
                .accessibilityLabel(Text(
                    "Add \(RestTimerIntentAction.extensionSeconds) seconds",
                    comment: "VoiceOver label of the +30 button of the rest timer"
                ))
                Button(intent: SkipRestTimerIntent()) {
                    Text("Skip", comment: "Button of the rest timer: end the rest now")
                        .modifier(RestTimerButtonLabel())
                }
                .accessibilityLabel(Text("Skip rest", comment: "VoiceOver label of the Skip button of the rest timer"))
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.primary)
    }
}

/// The label of a button of the activity: as wide as its half of the row and at least 44 pt high
/// together with the button's own padding.
private struct RestTimerButtonLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 30)
    }
}
