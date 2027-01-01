import BodyMapKit
import Combine
import MotionKit
import SwiftUI

/// The still picture of a movement: the person with the machine, and where they are in the picture.
struct PersonStill: Sendable {
    /// Pictures of a person are always made at this size and scaled when they are drawn, so that lines get thinner
    /// together with the person.
    static let canvas = CGSize(width: 400, height: 400)

    let frame: FigureFrame
    let bounds: CGRect

    /// The place on the path of the still picture: just past the middle, where the exercise is easiest to recognise. A
    /// few movements are clearer earlier or later (docs/DESIGN.md 4.2 "Person": step 6 of 0–11).
    static func progress(of id: String) -> Double {
        let step = switch id {
        case "leg-press", "db-bench-press", "one-arm-db-row": 5
        case "goblet-squat", "incline-chest-press-machine", "hammer-curl", "db-biceps-curl": 8
        case "standing-lateral-raises", "seated-lateral-raises", "cable-lateral-raises": 10
        default: 6
        }
        return Double(step) / 11
    }

    /// Computes the still picture, on any thread.
    static func make(id: String) -> PersonStill? {
        guard let movement = Movement.withID(id) else { return nil }
        let frame = FigureFrame(movement, progress: progress(of: id), size: canvas, personOnly: true)
        return PersonStill(frame: frame, bounds: frame.bounds)
    }
}

/// The still pictures that were made, so that a person who was on screen before is there at once.
@MainActor
private final class PersonStills {
    static let shared = PersonStills()
    private var made: [String: PersonStill] = [:]

    subscript(id: String) -> PersonStill? { made[id] }

    func make(_ id: String) async -> PersonStill? {
        if let still = made[id] { return still }
        let still = await Task.detached(priority: .userInitiated) { PersonStill.make(id: id) }.value
        made[id] = still
        return still
    }
}

/// A person doing the exercise, `height` points high, feet on the lower edge of the view. Without a movement: the body
/// with its muscles.
///
/// ``PlateStage`` puts the plate behind it; use this view alone only where the contract shows no plate. The person moves
/// (down, hold, back, pause) while it is on screen and the app in front; with Reduce Motion, in Low Power Mode and in UI
/// tests it stands still. It is never mirrored. Hidden from VoiceOver: the name of the exercise carries it.
struct PersonView: View {
    private let visual: ExerciseVisual
    private let height: CGFloat
    private let maxWidth: CGFloat
    private let isPaused: Bool
    #if DEBUG
    @Environment(\.bodyStage) private var bodyStage
    #endif

    /// - Parameters:
    ///   - visual: The exercise.
    ///   - height: How high the person with the machine is at most.
    ///   - maxWidth: How wide at most. Someone lying on a bench is wide and gets less high.
    ///   - isPaused: The user pressed pause.
    init(_ visual: ExerciseVisual, height: CGFloat, maxWidth: CGFloat, isPaused: Bool = false) {
        self.visual = visual
        self.height = height
        self.maxWidth = maxWidth
        self.isPaused = isPaused
    }

    var body: some View {
        Group {
            if let movement = visual.movement {
                person(movement)
            } else {
                StandingBody(focus: visual.focus)
                    .frame(width: height * BodyMap.width / BodyMap.height, height: height)
            }
        }
        .frame(width: maxWidth, height: height, alignment: .bottom)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func person(_ movement: Movement) -> some View {
        let today = MovingPerson(movement: movement, height: height, maxWidth: maxWidth, isPaused: isPaused).id(movement.id)
        #if DEBUG
        if let bodyStage {
            BodyOnStage(stage: bodyStage, movement: movement, height: height, maxWidth: maxWidth, isPaused: isPaused) { today }
        } else {
            today
        }
        #else
        today
        #endif
    }
}

/// The body with the muscles of an exercise that has no movement.
private struct StandingBody: View {
    let focus: MuscleFocus

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.workoutColors) private var workout

    var body: some View {
        let colors = VisualColors(colorScheme, contrast, workout: workout)
        let view = BodyMap.badgeFrame(for: focus.main)?.view ?? .front
        Canvas { context, size in
            let scale = size.height / BodyMap.height
            BodyPicture(view: view, colors: colors, fills: focus.fills(colors))
                .draw(in: context, transform: CGAffineTransform(scaleX: scale, y: scale), ink: Theme.ink)
        }
    }
}

private struct MovingPerson: View {
    let movement: Movement
    let height: CGFloat
    let maxWidth: CGFloat
    let isPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.figureMotion) private var motion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.workoutColors) private var workout
    @Environment(\.scenePhase) private var scenePhase

    @State private var player: FigurePlayer
    @State private var still: PersonStill?
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var isVisible = true
    /// The phase of the repetition when the clock last started or stopped.
    @State private var phase: Double
    /// When the clock started; `nil` while the person stands still.
    @State private var started: Date?

    init(movement: Movement, height: CGFloat, maxWidth: CGFloat, isPaused: Bool) {
        self.movement = movement
        self.height = height
        self.maxWidth = maxWidth
        self.isPaused = isPaused
        _player = State(initialValue: FigurePlayer(movement: movement, personOnly: true))
        _still = State(initialValue: PersonStills.shared[movement.id])
        _phase = State(initialValue: movement.tempo.phase(atProgress: PersonStill.progress(of: movement.id)))
    }

    private var isRunning: Bool {
        !isPaused && isVisible && scenePhase == .active && still != nil
            && motion.startsMoving(reduceMotion: reduceMotion, lowPower: lowPower, uiTesting: LaunchEnvironment.isUITesting)
    }

    var body: some View {
        picture
            .frame(width: maxWidth, height: height)
            .task(id: movement.id) {
                if still == nil { still = await PersonStills.shared.make(movement.id) }
            }
            .onChange(of: isRunning, initial: true) { _, runs in
                if runs, started == nil {
                    started = Date()
                } else if !runs, started != nil {
                    phase = phase(at: Date()).truncatingRemainder(dividingBy: 1)
                    started = nil
                }
            }
            .onAppear { isVisible = true }
            .onDisappear {
                isVisible = false
                player.rest()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
    }

    @ViewBuilder
    private var picture: some View {
        let colors = VisualColors(colorScheme, contrast, workout: workout)
        // Arms and handles go beyond the still picture: the canvas is larger than the view.
        let margin = height * 0.6
        if let still {
            let revision = player.revision
            TimelineView(.animation(minimumInterval: 1 / 60, paused: started == nil)) { timeline in
                let _ = revision
                let frame = started == nil && phase == movement.tempo.phase(atProgress: PersonStill.progress(of: movement.id))
                    ? still.frame
                    : player.frame(
                        progress: movement.tempo.progress(at: phase(at: timeline.date)),
                        yaw: Int(movement.view.yaw.rounded()), size: PersonStill.canvas, fillsLoop: started != nil
                    ) ?? still.frame
                Canvas { context, size in
                    let scale = min(height / still.bounds.height, maxWidth / still.bounds.width)
                    // Someone lying is less high: the machine then stands a little above the lower edge.
                    let lift = (height - still.bounds.height * scale) * 0.3
                    var place = context
                    place.translateBy(x: size.width / 2, y: size.height - margin - lift)
                    place.scaleBy(x: scale, y: scale)
                    place.translateBy(x: -still.bounds.midX, y: -still.bounds.maxY)
                    frame.draw(in: place, colors: colors, background: Color(rgb: colors.rgb(.gap)))
                }
                .padding(-margin)
            }
        } else {
            Color.clear
        }
    }

    private func phase(at date: Date) -> Double {
        guard let started else { return phase }
        return phase + max(0, date.timeIntervalSince(started)) / movement.tempo.duration
    }
}

/// The round picture of an exercise in a list: the person on a small plate in the colour of the workout.
///
/// ```swift
/// PersonCircle(ExerciseVisual(exercise))                          // 54 pt, a row
/// PersonCircle(visual, size: 42)                                  // the bar above the tabs
/// PersonCircle(visual, isCurrent: true)                           // on a row with `tint`
/// PersonCircle(visual, size: 148, rim: 5)                         // a workout of the plan: with the ring of the plate
/// ```
///
/// Hidden from VoiceOver: the name stands next to it.
struct PersonCircle: View {
    private let subject: ThumbnailSubject
    private let size: CGFloat
    private let isCurrent: Bool
    private let rim: CGFloat
    private let cornerRadius: CGFloat?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale
    @Environment(\.workoutColors) private var workout
    @State private var made: (key: ThumbnailKey, image: UIImage)?

    /// - Parameters:
    ///   - visual: The exercise.
    ///   - size: 54 in rows, 42 in the bar above the tabs, 62 in lists of plans, 80 in the swap list.
    ///   - isCurrent: Draws the plate a step stronger, for a row that lies on `tint`.
    ///   - rim: The width of the ring of the plate; 0 for none.
    ///   - cornerRadius: Rounded square instead of a circle: the large pictures of the library.
    init(_ visual: ExerciseVisual, size: CGFloat = 54, isCurrent: Bool = false, rim: CGFloat = 0, cornerRadius: CGFloat? = nil) {
        let room = cornerRadius != nil ? 1.24 : rim > 0 ? 1.32 : 1.18
        subject = visual.movement.map { .person($0.id, room: room) } ?? .badge(visual.focus)
        self.size = size
        self.isCurrent = isCurrent
        self.rim = rim
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        let colors = VisualColors(colorScheme, contrast, workout: workout)
        let key = ThumbnailKey(subject: subject, side: size, colors: colors, scale: displayScale)
        let image = ThumbnailCache.shared.image(key) ?? (made?.key == key ? made?.image : nil)
        ZStack {
            isCurrent ? workout.currentDisc : workout.disc
            if let image {
                Image(uiImage: image)
            } else if case .badge(let focus) = subject, focus.main.isEmpty {
                // "Other": no muscle to show.
                Image(systemName: "dumbbell")
                    .font(.system(size: size * 0.34, weight: .medium))
                    .foregroundStyle(workout.text)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? size / 2, style: cornerRadius == nil ? .circular : .continuous))
        .overlay {
            if rim > 0 { Circle().strokeBorder(workout.rim, lineWidth: rim) }
        }
        .accessibilityHidden(true)
        .task(id: key) {
            guard ThumbnailCache.shared.image(key) == nil, let image = await ThumbnailCache.shared.make(key) else { return }
            made = (key, image)
        }
    }
}
