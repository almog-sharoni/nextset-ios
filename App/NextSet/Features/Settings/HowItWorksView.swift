import LiftCore
import LiftData
import SwiftUI

/// Settings, "How it works" (contract 9): the workout screen in four drawings with one sentence each, and the way to see
/// the hints of the first workout again.
struct HowItWorksView: View {
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShownAgain = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                row(WorkoutText.hintFirstSet()) { HowItWorksDrawing.done }
                RowLine()
                row(WorkoutText.hintSlide()) { HowItWorksDrawing.slide }
                RowLine()
                row(WorkoutText.hintList()) { HowItWorksDrawing.name }
                RowLine()
                row(WorkoutText.hintClock()) { HowItWorksDrawing.clock }
                WideButton(title: WorkoutText.showHintsAgain()) {
                    WorkoutHints.showAgain(settings)
                    isShownAgain = true
                }
                .accessibilityIdentifier("howItWorks.showHints")
                .padding(.top, Theme.Spacing.xl)
                if isShownAgain {
                    Text(verbatim: WorkoutText.hintsAreBack())
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .padding(.top, Theme.Spacing.s)
                        .accessibilityIdentifier("howItWorks.shownAgain")
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.vertical, Theme.Spacing.m)
        }
        .screenBackground()
        .workoutColors(.plain)
        .navigationTitle(Text(verbatim: WorkoutText.howItWorks()))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.howItWorks")
    }

    private func row(_ sentence: String, @ViewBuilder drawing: () -> some View) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.m) {
            drawing()
                .frame(width: 104, height: 80)
                .accessibilityHidden(true)
            Text(verbatim: sentence)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Theme.Spacing.m)
    }
}

/// Small pictures of the workout screen, made of its own colours. The block and its numbers are not mirrored.
private enum HowItWorksDrawing {
    static var done: some View { Block { Number(text: "10", size: 34); Word(text: WorkoutText.done()) } }

    static var slide: some View {
        Block {
            HStack(spacing: 10) {
                Number(text: "9", size: 18).opacity(0.6)
                Number(text: "10", size: 34)
                Number(text: "11", size: 18).opacity(0.6)
            }
            Image(systemName: "arrow.left.and.right").font(.system(size: 15, weight: .semibold))
        }
    }

    static var name: some View {
        HStack(spacing: 5) {
            Capsule().fill(Theme.ink).frame(width: 54, height: 9)
            Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.sub)
        }
        .frame(width: 104, height: 44)
        .background(Theme.soft, in: Capsule())
    }

    static var clock: some View { Block { Number(text: "1:30", size: 30) } }

    private struct Number: View {
        let text: String
        let size: CGFloat

        var body: some View {
            Text(verbatim: text).font(.system(size: size, weight: .semibold, design: .rounded)).monospacedDigit()
        }
    }

    private struct Word: View {
        let text: String

        var body: some View {
            Text(verbatim: text).font(.system(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
        }
    }

    private struct Block<Content: View>: View {
        @ViewBuilder let content: Content
        @Environment(\.workoutColors) private var colors

        var body: some View {
            let palette = PrintColors(colors)
            VStack(spacing: 2) { content }
                .foregroundStyle(palette.onLift)
                .frame(width: 104, height: 80)
                .background(palette.lift, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

extension WorkoutText {
    /// Under "Show the hints again", once it was tapped.
    static func hintsAreBack(language: DisplayLanguage = .app) -> String {
        String(localized: "In your next workout, one at a time.", table: "Workout", bundle: language.bundle, comment: "Under the button that shows the hints again")
    }
}
