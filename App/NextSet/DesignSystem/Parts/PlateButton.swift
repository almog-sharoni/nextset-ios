import SwiftUI

/// The round button that logs a set, with the rest ring around it (docs/DESIGN.md 4.2 PlateButton).
///
/// ```swift
/// PlateButton("Log set", ring: rest.map { .running(from: $0.start, to: $0.end) } ?? .empty) { log() }
///     .accessibilityLabel("Log set 2, 45 kilograms, 11 repetitions")
/// PlateButton("Weight?", symbol: .pencil) { editWeight() }
/// ```
///
/// It is never pale and never disabled. The lock of 0.8 s after a set belongs to the screen, not to the look. At
/// accessibility text sizes it is a full capsule with the rest as a bar below it.
struct PlateButton: View {
    enum Symbol: String, Sendable {
        case tick = "checkmark"
        case pencil
        case forward = "arrow.forward"
    }

    /// The ring around the button.
    enum Ring: Equatable, Sendable {
        /// Ready: no rest.
        case empty
        /// A rest: the ring runs down between the two dates.
        case running(from: Date, to: Date)
        /// Rest over.
        case full
        /// A fixed part (0…1) that is left; for pictures.
        case remaining(Double)
    }

    private let title: Text
    private let symbol: Symbol
    private let ring: Ring
    private let now: () -> Date
    private let action: () -> Void

    @Environment(\.workoutColors) private var colors
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - title: Two words at most: "Log set", "Next", "Finish", "Weight?".
    ///   - now: The clock of the app (`services.now`).
    init(
        _ title: LocalizedStringResource, symbol: Symbol = .tick, ring: Ring = .empty,
        now: @escaping () -> Date = { Date() }, action: @escaping () -> Void
    ) {
        self.title = Text(title)
        self.symbol = symbol
        self.ring = ring
        self.now = now
        self.action = action
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Theme.Spacing.s) {
                Button(action: action) {
                    HStack(spacing: Theme.Spacing.s) {
                        Image(systemName: symbol.rawValue)
                            .font(.system(size: 34, weight: .semibold))
                            .accessibilityHidden(true)
                        title
                            .font(.system(size: 40, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .frame(maxWidth: .infinity, minHeight: 92)
                }
                .buttonStyle(PlateButtonStyle(shape: AnyShape(Capsule())))
                ringed { left in
                    Capsule().fill(Theme.soft)
                        .overlay {
                            GeometryReader { geometry in
                                Capsule().fill(colors.edge).frame(width: geometry.size.width * left)
                            }
                        }
                        .clipShape(Capsule())
                        .frame(height: 8)
                }
            }
        } else {
            Button(action: action) {
                VStack(spacing: 1) {
                    Image(systemName: symbol.rawValue)
                        .font(.system(size: symbol == .tick ? 27 : 24, weight: .bold))
                        .frame(height: 31)
                        .accessibilityHidden(true)
                    title
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 6)
                }
                .frame(width: 98, height: 98)
            }
            .buttonStyle(PlateButtonStyle(shape: AnyShape(Circle())))
            .frame(width: 120, height: 120)
            .background {
                ringed { left in
                    ZStack {
                        Circle().inset(by: 3.5).stroke(Theme.soft, lineWidth: 6)
                        Circle().inset(by: 3.5)
                            .trim(from: 0, to: left)
                            .stroke(colors.edge, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .opacity(left > 0 ? 1 : 0)
                    }
                }
            }
        }
    }

    /// Draws the ring or the bar for the part of the rest that is left, again and again while a rest runs.
    @ViewBuilder
    private func ringed<Content: View>(@ViewBuilder content: @escaping (Double) -> Content) -> some View {
        Group {
            switch ring {
            case .empty: content(0)
            case .full: content(1)
            case .remaining(let part): content(min(max(part, 0), 1))
            case .running(let start, let end):
                // Smooth at 10 pictures a second; with Reduce Motion the ring jumps every 5 seconds.
                TimelineView(.periodic(from: start, by: reduceMotion ? 5 : 0.1)) { _ in
                    let whole = end.timeIntervalSince(start)
                    content(whole > 0 ? min(max(end.timeIntervalSince(now()) / whole, 0), 1) : 0)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PlateButtonStyle: ButtonStyle {
    let shape: AnyShape

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, shape: shape)
    }

    private struct Styled: View {
        let configuration: Configuration
        let shape: AnyShape
        @Environment(\.workoutColors) private var colors
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .foregroundStyle(colors.onButton)
                .background(colors.button, in: shape)
                .contentShape(shape)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
                .animation(Theme.Motion.setLogged(reduceMotion: reduceMotion), value: configuration.isPressed)
        }
    }
}
