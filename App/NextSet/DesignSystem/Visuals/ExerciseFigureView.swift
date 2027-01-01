import BodyMapKit
import Combine
import MotionKit
import SwiftUI
import UIKit

/// Whether a figure moves by itself when it appears.
enum FigureMotion: String, Sendable {
    /// Moves, unless Reduce Motion or Low Power Mode is on. UI tests get still pictures.
    case automatic
    /// Starts still, with a play button.
    case still
    /// Starts moving.
    case moving

    /// The rule behind ``automatic``.
    func startsMoving(reduceMotion: Bool, lowPower: Bool, uiTesting: Bool) -> Bool {
        switch self {
        case .automatic: !reduceMotion && !lowPower && !uiTesting
        case .still: false
        case .moving: true
        }
    }
}

extension EnvironmentValues {
    /// How the ``ExerciseFigureView``s below behave when they appear.
    @Entry var figureMotion: FigureMotion = .automatic
}

/// The moving figure of an exercise. Drag sideways to turn it, tap to pause or play.
///
/// ```swift
/// Card {
///     ExerciseFigureView(movement: movement, name: exercise.name)
/// }
/// ```
///
/// It fills the width and is `height` points high (at least 90). Put it on a card: `background` must be the colour
/// behind it, because it separates limbs that cross. It rests while it is off screen or the app is not in front. With
/// Reduce Motion or Low Power Mode it is a still picture until the user presses play. It is never mirrored: the
/// lifter's left hand is the same hand in Hebrew.
struct ExerciseFigureView: View {
    private let movement: Movement
    private let name: String
    private let height: CGFloat
    private let background: Color

    /// - Parameters:
    ///   - movement: From ``ExerciseVisual/movement``.
    ///   - name: The name of the exercise as the user sees it, for VoiceOver; the name of the movement when left out.
    ///   - height: The height in points.
    ///   - background: The colour behind the figure.
    init(movement: Movement, name: String? = nil, height: CGFloat = 300, background: Color = Theme.surface) {
        self.movement = movement
        self.name = name ?? movement.name
        self.height = height
        self.background = background
    }

    var body: some View {
        FigureStage(movement: movement, name: name, height: height, background: background)
            .id(movement.id)
    }
}

/// The figure with its clock and its angle; one per movement.
private struct FigureStage: View {
    private let movement: Movement
    private let name: String
    private let height: CGFloat
    private let background: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.figureMotion) private var motion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.scenePhase) private var scenePhase

    @State private var player: FigurePlayer
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var isVisible = true
    @State private var size = CGSize.zero
    /// What the user chose with the button; `nil` follows the settings.
    @State private var choice: Bool?
    @State private var yaw: Double
    @State private var yawBeforeDrag: Double?
    /// The phase of the repetition when the clock last started or stopped.
    @State private var phase: Double
    /// When the clock started; `nil` while the figure stands still.
    @State private var started: Date?

    init(movement: Movement, name: String, height: CGFloat, background: Color) {
        self.movement = movement
        self.name = name
        self.height = height
        self.background = background
        _player = State(initialValue: FigurePlayer(movement: movement))
        _yaw = State(initialValue: movement.view.yaw)
        _phase = State(initialValue: movement.tempo.phase(atProgress: movement.still))
    }

    private var isPlaying: Bool {
        choice ?? motion.startsMoving(reduceMotion: reduceMotion, lowPower: lowPower, uiTesting: LaunchEnvironment.isUITesting)
    }

    /// "moving" or "paused", for VoiceOver.
    private var state: String {
        isPlaying ? String(localized: "moving", bundle: .appLanguage) : String(localized: "paused", bundle: .appLanguage)
    }

    private var isRunning: Bool {
        isPlaying && isVisible && scenePhase == .active
    }

    var body: some View {
        figure
            .frame(maxWidth: .infinity)
            .frame(height: max(height, Projector.smallSize))
            .overlay(alignment: .bottomTrailing) { playButton }
            .overlay(alignment: .bottomLeading) { turnHint }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: MuscleText.description(of: name, focus: MuscleFocus(movement.muscles))))
            .accessibilityValue(Text(verbatim: "\(FigureAngle(yaw: yaw).displayName()), \(state)"))
            .accessibilityHint(Text("Swipe up or down to turn the figure."))
            .accessibilityAddTraits(.isImage)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: turn(to: yaw + 15)
                case .decrement: turn(to: yaw - 15)
                @unknown default: break
                }
            }
            .accessibilityAction { toggle() }
            .accessibilityAction(named: isPlaying ? Text("Pause") : Text("Play")) { toggle() }
            .accessibilityIdentifier("exerciseFigure.\(movement.id)")
            .onChange(of: isRunning, initial: true) { _, runs in
                setClock(running: runs)
            }
            .onScrollVisibilityChange(threshold: 0.1) { isVisible = $0 }
            .onDisappear {
                isVisible = false
                player.rest()
            }
            .onAppear { isVisible = true }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }

    private var figure: some View {
        // Read here, so that a picture that arrives redraws a figure that stands still.
        let revision = player.revision
        return TimelineView(.animation(minimumInterval: 1 / 60, paused: started == nil)) { timeline in
            let _ = revision
            let picture = player.frame(
                progress: movement.tempo.progress(at: currentPhase(at: timeline.date)),
                yaw: Int(yaw.rounded()),
                size: size,
                fillsLoop: started != nil && yawBeforeDrag == nil
            )
            Canvas { context, _ in
                picture?.draw(in: context, colors: VisualColors(colorScheme, contrast, onDisc: false), background: background)
            }
        }
        .onGeometryChange(for: CGSize.self, of: { CGSize(width: $0.size.width.rounded(), height: $0.size.height.rounded()) }) { size = $0 }
        .contentShape(.rect)
        .onTapGesture { toggle() }
        .gesture(HorizontalPan { state, translation in
            switch state {
            case .began: yawBeforeDrag = yaw
            case .changed: turn(to: (yawBeforeDrag ?? yaw) - translation * 0.5)
            default: yawBeforeDrag = nil
            }
        })
        // The figure and the finger stay where they are in a right-to-left layout.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var playButton: some View {
        Button(action: toggle) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.body)
                .foregroundStyle(Theme.ink)
                .roundButtonSymbol()
                .frame(width: Theme.Size.minHitTarget, height: Theme.Size.minHitTarget)
                .background(Theme.soft, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var turnHint: some View {
        Image(systemName: "arrow.left.and.right")
            .font(.body)
            .foregroundStyle(.secondary)
            .roundButtonSymbol()
            .frame(width: Theme.Size.minHitTarget, height: Theme.Size.minHitTarget)
            .allowsHitTesting(false)
    }

    // MARK: Clock and angle

    private func currentPhase(at date: Date) -> Double {
        guard let started else { return phase }
        return phase + max(0, date.timeIntervalSince(started)) / movement.tempo.duration
    }

    private func setClock(running: Bool) {
        if running, started == nil {
            started = Date()
        } else if !running, started != nil {
            phase = currentPhase(at: Date()).truncatingRemainder(dividingBy: 1)
            started = nil
        }
    }

    private func toggle() {
        choice = !isPlaying
    }

    private func turn(to angle: Double) {
        yaw = movement.camera(yaw: angle).yaw
    }
}

/// From where the figure is seen, in words.
enum FigureAngle: CaseIterable {
    case front, frontLeft, left, backLeft, back, backRight, right, frontRight

    /// - Parameter yaw: Degrees around the lifter: 0 = from the front, 90 = the lifter's left side.
    init(yaw: Double) {
        let turned = yaw.truncatingRemainder(dividingBy: 360)
        let sector = Int(((turned < 0 ? turned + 360 : turned) / 45).rounded()) % 8
        self = Self.allCases[sector]
    }

    func displayName(in language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch self {
        case .front: return String(localized: "Seen from the front", bundle: bundle)
        case .frontLeft: return String(localized: "Seen from the front left", bundle: bundle)
        case .left: return String(localized: "Seen from the left", bundle: bundle)
        case .backLeft: return String(localized: "Seen from the back left", bundle: bundle)
        case .back: return String(localized: "Seen from the back", bundle: bundle)
        case .backRight: return String(localized: "Seen from the back right", bundle: bundle)
        case .right: return String(localized: "Seen from the right", bundle: bundle)
        case .frontRight: return String(localized: "Seen from the front right", bundle: bundle)
        }
    }
}

/// A sideways drag that leaves vertical scrolling alone: it begins only when the finger moves more to the side than up or
/// down. The translation is physical: positive is to the right in every language.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let onChange: @MainActor (UIGestureRecognizer.State, Double) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        onChange(recognizer.state, recognizer.translation(in: recognizer.view).x)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        /// Scrolling and the swipe back wait until it is clear that this is no turn. The swipe from the edge does not.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && !(other is UIScreenEdgePanGestureRecognizer)
        }
    }
}

#Preview("Figure") {
    ScrollView {
        ExerciseFigureView(movement: ExerciseVisual.choices[0])
            .padding()
    }
    .screenBackground()
}
