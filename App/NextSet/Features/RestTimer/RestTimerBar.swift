import LiftCore
import LiftData
import SwiftUI

/// The bar of the rest timer (docs/DESIGN.md 4.2, bottom bar of the logging screen): the time left in
/// large monospaced digits, a progress line, the exercise the rest belongs to, **+30 s** and **Skip**.
/// When the rest ran to its end the bar says "Rest over" for a few seconds
/// (`RestTimerController.overMessageDuration`), or until it is dismissed or the next rest starts.
///
/// The bar shows `services.restTimer` and draws nothing while there is no timer or the timer was
/// skipped, so it can be placed unconditionally, on any screen:
///
/// ```swift
/// List { … }
///     .safeAreaInset(edge: .bottom) { RestTimerBar() }
/// ```
///
/// The time is computed from the end date of the timer and `services.now()` on every tick; the bar
/// keeps no count of its own. Sound, haptic and the VoiceOver announcement at the end come from the
/// controller, not from the bar, so they happen once however many bars are on screen.
///
/// Identifiers for UI tests: `restTimer.bar` (the bar), `restTimer.remaining` (the time left: label
/// "Rest", value the time in words, "1 minute, 30 seconds"; adjustable with VoiceOver: a swipe up adds
/// 30 seconds, a swipe down takes 30 off), `restTimer.over`, `restTimer.extend`, `restTimer.skip`,
/// `restTimer.dismiss`.
struct RestTimerBar: View {
    /// The seconds the extend button adds.
    static let extensionSeconds = 30

    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Creates the bar of `services.restTimer`.
    init() {}

    var body: some View {
        // Read here, not inside the timeline: without a timer there is no view and nothing ticks.
        if let state = services.restTimer.state, !state.wasSkipped {
            // The timer is defined by its end date: the bar only has to look at the clock when the
            // number of whole seconds changes.
            TimelineView(.periodic(from: Self.tickAnchor(for: state.endDate), by: 1)) { _ in
                bar(state, now: services.now())
            }
        }
    }

    /// A date in the past from which one tick per second falls just after every whole second of
    /// remaining time, so the digits change on time and never show a second too many.
    static func tickAnchor(for endDate: Date) -> Date {
        let seconds = endDate.timeIntervalSinceReferenceDate
        guard seconds.isFinite else { return Date(timeIntervalSinceReferenceDate: 0) }
        return Date(timeIntervalSinceReferenceDate: seconds - seconds.rounded(.down) + 0.02)
    }

    private func bar(_ state: RestTimerState, now: Date) -> some View {
        let isOver = state.isFinished(at: now)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) {
                status(state, now: now, isOver: isOver)
                Spacer(minLength: Theme.Spacing.xs)
                buttons(isOver: isOver)
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                status(state, now: now, isOver: isOver)
                buttons(isOver: isOver)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.setRowMinHeight)
        .background(.bar)
        .overlay(alignment: .top) {
            progressLine(isOver ? 1 : state.progress(at: now))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restTimer.bar")
    }

    // MARK: Parts

    /// How much of the rest has passed, as a line along the top edge. The time next to it says the
    /// same in digits, so the line is decoration for VoiceOver.
    private func progressLine(_ progress: Double) -> some View {
        ProgressView(value: min(max(progress, 0), 1))
            .progressViewStyle(.linear)
            .tint(Theme.ink)
            .animation(reduceMotion ? nil : .linear(duration: 1), value: progress)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func status(_ state: RestTimerState, now: Date, isOver: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if isOver {
                let title = Text("Rest over", comment: "Rest timer bar: the rest time has passed")
                Label {
                    title
                } icon: {
                    Image(systemName: "bell.fill")
                }
                .font(.title3.weight(.semibold))
                // One element that reads the words: VoiceOver would call the symbol "Notifications".
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityIdentifier("restTimer.over")
            } else {
                remainingTime(state, now: now)
            }
            if !state.exerciseName.isEmpty {
                // An exercise name is data: shown as typed, in any language.
                Text(verbatim: state.exerciseName)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private func remainingTime(_ state: RestTimerState, now: Date) -> some View {
        let seconds = state.secondsRemaining(at: now)
        return Text(verbatim: DurationText.clock(TimeInterval(seconds)))
            .font(.numberXL)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
            .animation(reduceMotion ? nil : .default, value: seconds)
            .accessibilityLabel(Text("Rest", comment: "VoiceOver label of the time left on the rest timer"))
            .accessibilityValue(Text(verbatim: DurationText.spokenCountdown(TimeInterval(seconds))))
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    services.restTimer.extend(by: Self.extensionSeconds)
                case .decrement:
                    // Never below zero: taking the last seconds off is what Skip is for.
                    if services.restTimer.secondsRemaining(at: services.now()) > Self.extensionSeconds {
                        services.restTimer.extend(by: -Self.extensionSeconds)
                    }
                @unknown default:
                    break
                }
            }
            .accessibilityIdentifier("restTimer.remaining")
    }

    private func buttons(isOver: Bool) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Button {
                services.restTimer.extend(by: Self.extensionSeconds)
            } label: {
                Text(verbatim: LTR.isolate("+" + Formatting.duration(TimeInterval(Self.extensionSeconds))))
                    .monospacedDigit()
                    .modifier(BarButtonLabel())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(
                "Add \(Self.extensionSeconds) seconds",
                comment: "VoiceOver label of the +30 button of the rest timer"
            ))
            .accessibilityIdentifier("restTimer.extend")

            if isOver {
                Button {
                    services.restTimer.clear()
                } label: {
                    Text("Done", comment: "Button: close a sheet or dismiss a message")
                        .modifier(BarButtonLabel())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("restTimer.dismiss")
            } else {
                Button {
                    services.restTimer.skipFromBar()
                } label: {
                    Text("Skip", comment: "Button of the rest timer: end the rest now")
                        .modifier(BarButtonLabel())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Skip rest", comment: "VoiceOver label of the Skip button of the rest timer"))
                .accessibilityIdentifier("restTimer.skip")
            }
        }
    }
}

/// The look of a button of the bar: a filled capsule, at least 44 pt high and wide.
private struct BarButtonLabel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Theme.Spacing.m)
            .minimumHitTarget()
            .background(Theme.fill, in: Capsule())
    }
}

#Preview("Rest timer bar") {
    VStack {
        Spacer()
        RestTimerBar()
    }
    .shellPreviewEnvironment()
}
