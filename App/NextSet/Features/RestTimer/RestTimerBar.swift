import LiftCore
import LiftData
import SwiftUI

/// The bar of the rest timer (docs/DESIGN.md 4.2, bottom bar of the logging screen): the time left, the
/// exercise the rest belongs to, **+30 s** and **Skip**. When the rest ran to its end the bar says so
/// until it is dismissed or the next rest starts.
///
/// The bar shows `services.restTimer` and draws nothing while there is no timer or the timer was
/// skipped, so it can be placed unconditionally:
///
/// ```swift
/// List { … }
///     .safeAreaInset(edge: .bottom) { RestTimerBar() }
/// ```
///
/// Identifiers for UI tests: `restTimer.bar` (the bar), `restTimer.remaining` (the time left: label
/// "Rest", value the time in words, "1 minute, 30 seconds"), `restTimer.over`, `restTimer.extend`,
/// `restTimer.skip`, `restTimer.dismiss`.
///
/// **Seam.** A small working bar. The rest-timer feature replaces the inside and keeps the type name,
/// `init()` and the identifier `restTimer.bar`.
struct RestTimerBar: View {
    /// The seconds the extend button adds.
    static let extensionSeconds = 30

    @Environment(AppServices.self) private var services

    /// Creates the bar of `services.restTimer`.
    init() {}

    /// A fixed start for the ticks, so the schedule is the same value every time the body is built.
    private static let tickAnchor = Date(timeIntervalSinceReferenceDate: 0)

    var body: some View {
        // Read here, not inside the timeline: without a timer there is no view and nothing ticks.
        if let state = services.restTimer.state, !state.wasSkipped {
            // The timer is defined by its end date: the bar only has to look at the clock often enough.
            TimelineView(.periodic(from: Self.tickAnchor, by: 0.5)) { _ in
                bar(state, now: services.now())
            }
        }
    }

    private func bar(_ state: RestTimerState, now: Date) -> some View {
        let isOver = state.isFinished(at: now)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Spacing.s) {
                status(state, now: now, isOver: isOver)
                Spacer(minLength: Theme.Spacing.xs)
                buttons(isOver: isOver)
            }
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                status(state, now: now, isOver: isOver)
                buttons(isOver: isOver)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.setRowMinHeight)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restTimer.bar")
    }

    // MARK: Parts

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
                .font(.headline)
                // One element that reads the words: VoiceOver would call the symbol "Notifications".
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityIdentifier("restTimer.over")
            } else {
                let seconds = state.secondsRemaining(at: now)
                Text(verbatim: DurationText.clock(TimeInterval(seconds)))
                    .font(.numberL)
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel(Text("Rest", comment: "VoiceOver label of the time left on the rest timer"))
                    .accessibilityValue(Text(verbatim: DurationText.spokenCountdown(TimeInterval(seconds))))
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("restTimer.remaining")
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

    private func buttons(isOver: Bool) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Button {
                services.restTimer.extend(by: Self.extensionSeconds)
            } label: {
                Text(verbatim: LTR.isolate("+" + Formatting.duration(TimeInterval(Self.extensionSeconds))))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .padding(.horizontal, Theme.Spacing.s)
                    .minimumHitTarget()
                    .background(Theme.fill, in: Capsule())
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
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Theme.Spacing.s)
                        .minimumHitTarget()
                        .background(Theme.fill, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("restTimer.dismiss")
            } else {
                Button {
                    services.restTimer.skip()
                } label: {
                    Text("Skip", comment: "Button of the rest timer: end the rest now")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, Theme.Spacing.s)
                        .minimumHitTarget()
                        .background(Theme.fill, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Skip rest", comment: "VoiceOver label of the Skip button of the rest timer"))
                .accessibilityIdentifier("restTimer.skip")
            }
        }
    }
}

#Preview("Rest timer bar") {
    VStack {
        Spacer()
        RestTimerBar()
    }
    .shellPreviewEnvironment()
}
