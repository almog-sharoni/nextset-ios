import BodyKit
import BodyMapKit
import Metal
import MotionKit
import SwiftUI
import UIKit

/// What a ``Body3DView`` shows over time.
enum BodyTime: Equatable, Sendable {
    /// Lives: lifts, holds, lowers calmly, breathes (``AnatomyLife``).
    case runs
    /// Stands where it is: the user pressed pause.
    case paused
    /// A place on the path, 0 = start, 1 = end.
    case still(Double)
    /// A phase of the repetition in time, 0...1, for a caller with its own clock.
    case phase(Double)
}

/// A 3D person doing an exercise, drawn with Metal. Nothing in the normal app shows it yet (docs/BODY_LAYOUT.md).
///
/// ```swift
/// Body3DView(movement, person: .woman)                                  // moves in its tempo, turns with a finger
///     .frame(height: 320)
/// Body3DView(movement, person: .man, time: .still(0.6), touch: .none)   // one moment (0...1 on the path)
/// Body3DView(movement, person: .man) { OtherPicture() }                 // what to show when Metal is not there
/// ```
///
/// It fills its frame. 30 pictures a second, 60 while a finger turns it, fewer in Low Power Mode; none while it is off
/// screen or the app is not in front, and only single ones while it stands still. On a phone that is far too hot it stands still
/// where it is. With Reduce Motion it stands still at the telling moment of the exercise (``TellingMoment``). Up to 92 points
/// wide it shows the working muscle from near. The colours are those of `workoutColors`. It is never mirrored: the lifter's left hand is
/// the same hand in Hebrew.
struct Body3DView<Fallback: View>: View {
    private let movement: Movement
    private let person: BodyMesh.Kind
    private let time: BodyTime
    private let name: String
    private let touch: BodyTouch
    private let start: BodyCamera
    private let page: Color?
    private let onDisc: Bool
    private let look: any BodyLook
    private let skin: BodySkin
    private let measures: Bool
    private let isBroken: Bool
    private let fallback: () -> Fallback
    private var swipeDown: (@MainActor () -> Void)?
    private var reads: (@MainActor (BodyReading) -> Void)?

    @Environment(\.self) private var environment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.figureMotion) private var motion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.workoutColors) private var workout
    @Environment(\.scenePhase) private var scenePhase

    private enum Stage { case loading, ready(Body3DFigure), failed }
    @State private var stage = Stage.loading
    /// What ``stage`` shows.
    @State private var loaded: Key?
    @State private var isVisible = true
    /// What the user chose; `nil` follows the settings.
    @State private var choice: Bool?
    @State private var camera: BodyCamera?
    /// Counts up when VoiceOver turns the body.
    @State private var wishes = 0
    @State private var reading: BodyReading?

    /// - Parameters:
    ///   - name: The name of the exercise as the user sees it, for VoiceOver.
    ///   - yaw: Degrees around the lifter, 0 = from the front; the angle of the look for this exercise when left out.
    ///   - page: The colour behind it, if it is one colour; then the picture needs no transparency. Transparent when left out.
    ///   - onDisc: It stands on the disc of the workout: the machine then has the colours of that disc.
    ///   - measures: Shows a line with times and memory.
    ///   - isBroken: For tests of the fallback.
    init(
        _ movement: Movement, person: BodyMesh.Kind, time: BodyTime = .runs, name: String? = nil, touch: BodyTouch = .sideways, yaw: Double? = nil, pitch: Double? = nil,
        zoom: Double = 1, page: Color? = nil, onDisc: Bool = false, look: any BodyLook = AnatomyLook(), skin: BodySkin = .gpu, measures: Bool = false, isBroken: Bool = false,
        @ViewBuilder fallback: @escaping () -> Fallback
    ) {
        self.movement = movement; self.person = person; self.time = time; self.name = name ?? movement.name; self.touch = touch
        let view = look.view(of: movement)
        start = BodyCamera(yaw: yaw ?? view.yaw, pitch: pitch ?? view.pitch, zoom: zoom)
        self.page = page; self.onDisc = onDisc; self.look = look; self.skin = skin; self.measures = measures; self.isBroken = isBroken; self.fallback = fallback
    }

    /// A swipe down that starts on the person, 80 points: for a screen that is put away with it. Without it such a swipe is left to
    /// the views around.
    func onSwipeDown(_ action: (@MainActor () -> Void)?) -> Self {
        var copy = self
        copy.swipeDown = action
        return copy
    }

    /// Takes the times and the memory twice a second while it moves, in place of the line that `measures` shows.
    func onReading(_ action: (@MainActor (BodyReading) -> Void)?) -> Self {
        var copy = self
        copy.reads = action
        return copy
    }

    private struct Key: Hashable { let movement: String, person: UInt32, look: String, skin: BodySkin, isBroken: Bool }
    private var key: Key { Key(movement: movement.id, person: person.rawValue, look: look.name, skin: skin, isBroken: isBroken) }

    private var isPlaying: Bool {
        guard time == .runs else { return false }
        // Low Power Mode slows it down, it does not stop it.
        return choice ?? motion.startsMoving(reduceMotion: reduceMotion, lowPower: false, uiTesting: LaunchEnvironment.isUITesting)
    }
    /// Where it stands while it does not run. `nil`: where it is.
    private var place: Double? {
        switch time {
        case .runs: choice == nil ? TellingMoment.progress(of: movement) : nil
        case .paused: nil
        case .still(let u): min(max(u, 0), 1)
        case .phase(let p): movement.tempo.progress(at: p)
        }
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: key) { await load() }
            .onChange(of: start) { camera = nil }
            .onScrollVisibilityChange(threshold: 0.05) { isVisible = $0 }
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
    }

    private func load() async {
        // Back from another tab or page: the task starts again, the body is still there, with its angle and its moment.
        if case .ready = stage, loaded == key { return }
        stage = .loading
        // The new body begins at its own angle; what VoiceOver says has to begin there too.
        camera = nil
        let key = key
        do {
            if isBroken { throw Body3DError("asked to fail") }
            let figure = try await BodyWorkshop.shared.figure(movement, person, look: look, skin: skin)
            if !Task.isCancelled { loaded = key; stage = .ready(figure) }
        } catch is CancellationError {
            // Another exercise or person is on its way already.
        } catch let error as MTLCommandBufferError where error.code == .notPermitted {
            // iOS lets nobody draw while the app leaves the screen. That is no fault of the phone: once more when it is back.
            while !Task.isCancelled, UIApplication.shared.applicationState != .active { try? await Task.sleep(for: .seconds(0.3)) }
            if !Task.isCancelled { await load() }
        } catch {
            Body3DLog.log.error("3D body: \(String(describing: error), privacy: .public)")
            if !Task.isCancelled { stage = .failed }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch stage {
        case .loading:
            ZStack {
                Color.clear
                // The page of the trial says that it works; a screen with a person on it waits quietly.
                if reads != nil { ProgressView() }
            }
            .accessibilityIdentifier("body3D.loading")
        case .failed: fallback()
        case .ready(let figure): surface(figure)
        }
    }

    private func surface(_ figure: Body3DFigure) -> some View {
        let camera = camera ?? start
        return BodySurfaceView(
            figure: figure,
            state: BodySurfaceState(
                runs: isPlaying, place: place, home: start, wish: self.camera, wishes: wishes, touch: touch, colours: VisualColors(colorScheme, contrast, workout: workout, onDisc: onDisc),
                page: page.map(number), reduceMotion: reduceMotion, isShown: isVisible && scenePhase == .active, measures: measures || reads != nil
            ),
            onCamera: { self.camera = $0 }, onSwipeDown: swipeDown, onFailure: { _ in stage = .failed }, onReading: { if let reads { reads($0) } else { reading = $0 } }
        )
        .id(ObjectIdentifier(figure))
        .overlay(alignment: .top) { readout }
        // The person and the finger stay where they are in a right-to-left layout.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: MuscleText.description(of: name, focus: MuscleFocus(movement.muscles))))
        .accessibilityValue(Text(verbatim: "\(FigureAngle(yaw: camera.yaw).displayName()), \(state)"))
        .accessibilityHint(Text("Swipe up or down to turn the figure."))
        .accessibilityAddTraits(.isImage)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: turn(15)
            case .decrement: turn(-15)
            @unknown default: break
            }
        }
        .accessibilityAction { if time == .runs { choice = !isPlaying } }
        .accessibilityIdentifier("body3D.\(movement.id)")
    }

    @ViewBuilder
    private var readout: some View {
        if measures, reads == nil, let reading {
            Text(verbatim: LTR.isolate(reading.text))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Theme.ink)
                .padding(4)
                .background(Theme.soft, in: .capsule)
                .allowsHitTesting(false)
        }
    }

    private var state: String {
        isPlaying ? String(localized: "moving", bundle: .appLanguage) : String(localized: "paused", bundle: .appLanguage)
    }

    private func turn(_ degrees: Double) {
        var next = camera ?? start
        next.turn(yaw: degrees)
        camera = next
        wishes += 1
    }

    private func number(_ color: Color) -> UInt32 {
        let c = color.resolve(in: environment)
        func part(_ x: Float) -> UInt32 { UInt32((min(max(x, 0), 1) * 255).rounded()) }
        return part(c.red) << 16 | part(c.green) << 8 | part(c.blue)
    }
}

extension Body3DView where Fallback == ExerciseFigureFallback {
    /// With today's figure for a phone that cannot draw the body.
    init(
        _ movement: Movement, person: BodyMesh.Kind, time: BodyTime = .runs, name: String? = nil, touch: BodyTouch = .sideways, yaw: Double? = nil, pitch: Double? = nil,
        zoom: Double = 1, page: Color? = nil, onDisc: Bool = false, look: any BodyLook = AnatomyLook(), skin: BodySkin = .gpu, measures: Bool = false, isBroken: Bool = false
    ) {
        self.init(movement, person: person, time: time, name: name, touch: touch, yaw: yaw, pitch: pitch, zoom: zoom, page: page, onDisc: onDisc, look: look, skin: skin,
                  measures: measures, isBroken: isBroken) { ExerciseFigureFallback(movement: movement, name: name, background: page ?? Theme.page) }
    }
}

/// Today's figure, as high as the place it gets.
struct ExerciseFigureFallback: View {
    let movement: Movement
    let name: String?
    let background: Color

    var body: some View {
        GeometryReader { ExerciseFigureView(movement: movement, name: name, height: $0.size.height, background: background) }
    }
}
