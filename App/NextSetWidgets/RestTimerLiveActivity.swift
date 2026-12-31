import ActivityKit
import AppIntents
import LiftCore
import SwiftUI
import UIKit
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
                .activityBackgroundTint(Color(white: 0.13))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let isFinished = state.isFinished(isStale: context.isStale, at: .now)
            let tint = RestTimerStyle.tint(state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestTimerPicture(state: state, size: 56)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    // The time stands here and not in the trailing region: that one is too narrow and cuts
                    // it, and with a priority of its own the whole island stays empty.
                    HStack(spacing: 8) {
                        RestTimerTitle(state: state, isFinished: isFinished, isShort: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        RestTimerIslandTrailing(state: state, isFinished: isFinished)
                            .layoutPriority(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !isFinished {
                        HStack(spacing: 12) {
                            RestTimerExtendButton(fills: true)
                            RestTimerSkipButton(isLong: true, fills: true)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                    }
                }
            } compactLeading: {
                RestTimerRing(state: state, isFinished: isFinished)
                    .tint(tint)
            } compactTrailing: {
                RestTimerCountdown(state: state, isFinished: isFinished)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .foregroundStyle(tint)
            } minimal: {
                RestTimerRing(state: state, isFinished: isFinished)
                    .tint(tint)
            }
            .keylineTint(tint)
        }
    }
}

/// The colour of the workout, in its dark value: the activity is dark in both modes.
enum RestTimerStyle {
    static func tint(_ state: RestTimerAttributes.ContentState) -> Color {
        WorkoutColors(hex: state.next?.colorHex ?? "").edge
    }
}

/// The Lock Screen banner: picture and next set, the time with its two buttons, the bar.
struct RestTimerLockScreenView: View {
    /// What the activity shows.
    let state: RestTimerAttributes.ContentState
    /// `ActivityViewContext.isStale`: the end date has passed.
    let isStale: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // The heights add up to at most 160: the system cuts what is higher at the top and at the bottom.
    var body: some View {
        let isFinished = state.isFinished(isStale: isStale, at: .now)
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 14) {
                RestTimerPicture(state: state, size: 56)
                RestTimerTitle(state: state, isFinished: isFinished, isShort: dynamicTypeSize > .large)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 60)
            RestTimerControls(state: state, isFinished: isFinished)
                .frame(height: 46)
            RestTimerProgress(state: state, isFinished: isFinished)
                .frame(height: 4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

/// The picture of the exercise, rendered by the app. Nothing when there is none.
struct RestTimerPicture: View {
    let state: RestTimerAttributes.ContentState
    let size: CGFloat

    var body: some View {
        if let name = state.next?.picture,
           let folder = RestTimerAttributes.ContentState.pictureFolder,
           let image = UIImage(contentsOfFile: folder.appendingPathComponent(name).path) {
            Image(uiImage: image)
                .resizable()
                .frame(width: size, height: size)
                .background(WorkoutColors(hex: state.next?.colorHex ?? "").disc, in: Circle())
                .clipShape(Circle())
                .environment(\.colorScheme, .dark)
                .accessibilityHidden(true)
        }
    }
}

/// "Next: set 2", the exercise and its weight and reps; "Rest over" when the time is up. The short form
/// of the island says "Set 2: 45 kg × 11" in one line.
struct RestTimerTitle: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool
    let isShort: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if isFinished {
                Text("Rest over", comment: "Live Activity of the rest timer: the rest time has passed")
                    .font(.headline)
                    .foregroundStyle(RestTimerStyle.tint(state))
            } else if !isShort {
                Group {
                    if let next = state.next {
                        Text("Next: set \(next.number)", comment: "Live Activity: the number of the next set")
                    } else {
                        Text("Rest", comment: "Live Activity of the rest timer: title while the rest runs")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            // An exercise name is data: shown as typed, in any language.
            let name = state.next?.exerciseName ?? state.exerciseName
            if !name.isEmpty {
                Text(verbatim: name)
                    .font(.headline)
            }
            if let next = state.next {
                Group {
                    if isShort {
                        Text("Set \(next.number): \(next.values)", comment: "Dynamic Island: next set with weight and reps")
                    } else {
                        Text(verbatim: next.values)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

/// The time, the largest thing, with "+30 s" and "Skip"; only "OK" when the rest is over.
struct RestTimerControls: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool

    var body: some View {
        HStack(spacing: 12) {
            if isFinished {
                RestTimerOKButton(fills: true)
            } else {
                RestTimerCountdown(state: state, isFinished: isFinished)
                    .font(.system(size: 44, weight: .regular))
                Spacer(minLength: 0)
                RestTimerExtendButton(fills: false)
                RestTimerSkipButton(isLong: false, fills: false)
            }
        }
        .buttonStyle(.plain)
    }
}

/// The right end of the held island: the time, or "OK" when the rest is over.
struct RestTimerIslandTrailing: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool

    var body: some View {
        if isFinished {
            RestTimerOKButton(fills: false)
                .buttonStyle(.plain)
        } else {
            RestTimerCountdown(state: state, isFinished: isFinished)
                .font(.system(size: 34, weight: .regular))
        }
    }
}

/// Closes the message that the rest is over. It logs nothing.
struct RestTimerOKButton: View {
    let fills: Bool

    var body: some View {
        Button(intent: DismissRestTimerIntent()) {
            Text("OK", comment: "Live Activity of the rest timer: closes the message that the rest is over")
                .modifier(RestTimerButtonLabel(fills: fills))
        }
    }
}

struct RestTimerExtendButton: View {
    let fills: Bool

    var body: some View {
        Button(intent: ExtendRestTimerIntent()) {
            Text("+30 s", comment: "Button of the rest timer: thirty seconds more")
                .modifier(RestTimerButtonLabel(fills: fills))
        }
        .accessibilityLabel(Text(
            "Add \(RestTimerIntentAction.extensionSeconds) seconds",
            comment: "VoiceOver label of the +30 button of the rest timer"
        ))
    }
}

struct RestTimerSkipButton: View {
    let isLong: Bool
    let fills: Bool

    var body: some View {
        Button(intent: SkipRestTimerIntent()) {
            Group {
                if isLong {
                    Text("Skip rest", comment: "Button of the Dynamic Island: end the rest now")
                } else {
                    Text("Skip", comment: "Button of the rest timer: end the rest now")
                }
            }
            .modifier(RestTimerButtonLabel(fills: fills))
        }
        .accessibilityLabel(Text("Skip rest", comment: "VoiceOver label of the Skip button of the rest timer"))
    }
}

/// A ring that runs down with the rest; a bell when it is over.
struct RestTimerRing: View {
    let state: RestTimerAttributes.ContentState
    let isFinished: Bool

    var body: some View {
        if isFinished {
            Image(systemName: "bell.fill")
                .accessibilityLabel(Text("Rest over", comment: "Live Activity of the rest timer: the rest time has passed"))
        } else {
            ProgressView(timerInterval: state.countdownRange, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.circular)
            .accessibilityLabel(Text("Rest", comment: "Live Activity of the rest timer: title while the rest runs"))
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
            .overlay(alignment: .leading) {
                if isFinished {
                    Text(verbatim: Formatting.duration(0))
                } else {
                    Text(timerInterval: state.countdownRange, countsDown: true)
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
        .tint(RestTimerStyle.tint(state))
        // The countdown says the same in digits.
        .accessibilityHidden(true)
    }
}

/// The capsule of a button of the activity, 44 high.
private struct RestTimerButtonLabel: ViewModifier {
    let fills: Bool

    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 20)
            .frame(maxWidth: fills ? .infinity : nil, minHeight: 44)
            .background(Color.white.opacity(0.14), in: Capsule())
    }
}
