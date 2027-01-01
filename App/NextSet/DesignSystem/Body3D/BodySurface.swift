import BodyKit
import MetalKit
import MotionKit
import os
import SwiftUI
import UIKit

/// What a finger on a 3D body does. It never does anything with a single tap, and never takes a slide that began elsewhere.
enum BodyTouch: String, Sendable {
    /// Nothing; touches go through.
    case none
    /// For a screen with other gestures: sideways turns, two fingers zoom, a double tap goes back. Up and down stays free for a
    /// list, or for ``Body3DView/onSwipeDown(_:)``.
    case sideways
    /// For a screen of its own: one finger turns in all directions.
    case free
}

/// The camera of a body: the angle the user turned it to.
struct BodyCamera: Equatable, Sendable {
    static let pitches = -2.0...50.0, zooms = 0.85...3.2
    var yaw: Double
    var pitch: Double
    var zoom = 1.0

    /// All the way round, as on the web page: the 3D body looks right from every side.
    mutating func turn(yaw: Double, pitch: Double = 0) {
        self.yaw = (self.yaw + yaw).truncatingRemainder(dividingBy: 360)
        self.pitch = min(max(self.pitch + pitch, Self.pitches.lowerBound), Self.pitches.upperBound)
    }
    mutating func zoom(by factor: Double) {
        guard factor.isFinite, factor > 0 else { return }
        zoom = min(max(zoom * factor, Self.zooms.lowerBound), Self.zooms.upperBound)
    }
}

/// How many pictures a second.
enum BodyPace {
    static func pictures(turning: Bool, saving: Bool) -> Int {
        switch (turning, saving) {
        case (false, false): 30
        case (true, false): 60
        case (false, true): 20
        case (true, true): 30
        }
    }
}

/// Everything SwiftUI tells the surface.
struct BodySurfaceState: Equatable {
    var runs: Bool
    /// Phase of the repetition (0...1, in time) while it does not run; `nil` keeps the place where it stopped.
    var phase: Double?
    /// The camera at first, and after a double tap.
    var home: BodyCamera
    /// A camera that VoiceOver asks for, and how often it asked.
    var wish: BodyCamera?
    var wishes = 0
    var touch: BodyTouch
    var colours: VisualColors
    var page: UInt32?
    var reduceMotion: Bool
    /// On screen and the app in front.
    var isShown: Bool
    var measures: Bool
}

@MainActor enum BodyTrace {
    static var lines: [String] = []
    static func add(_ text: String) { lines.append(String(format: "%.3f ", CACurrentMediaTime().truncatingRemainder(dividingBy: 1000)) + text); if lines.count > 60 { lines.removeFirst() } }
}
struct BodyTraceText: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.3)) { _ in
            Text(verbatim: BodyTrace.lines.joined(separator: " | ")).font(.system(size: 1)).lineLimit(1).frame(width: 20, height: 4).accessibilityIdentifier("body3D.trace")
        }
    }
}

/// The view that draws. It owns the clock and the camera, so that a picture costs SwiftUI nothing.
final class BodySurface: MTKView {
    let figure: Body3DFigure
    var onCamera: @MainActor (BodyCamera) -> Void = { _ in }
    var onSwipeDown: (@MainActor () -> Void)?
    var onFailure: @MainActor (any Error) -> Void = { _ in }
    var onReading: @MainActor (BodyReading) -> Void = { _ in }

    private(set) var camera: BodyCamera
    private var state: BodySurfaceState
    private var phase: Double
    private var lastTime: CFTimeInterval?
    private var deep: Double
    private var targets: BodyTargets?
    private var isTurning = false { didSet { if isTurning != oldValue { pace() } } }
    /// Degrees a second after the finger let go.
    private var spin = 0.0
    private var failures = 0
    private var lastDraw = 0.0
    private var meter = BodyMeter()
    private let pan = UIPanGestureRecognizer(), pinch = UIPinchGestureRecognizer(), twice = UITapGestureRecognizer()
    private var panTurns = true
    /// How far the finger had moved at the last report.
    private var panned = CGPoint.zero
    private var isSaving = BodySurface.mustSave

    /// Low Power Mode, or a phone that is getting hot.
    static var mustSave: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue }

    init(_ figure: Body3DFigure, _ state: BodySurfaceState) {
        self.figure = figure; self.state = state
        camera = state.home
        let tempo = figure.scene.movement.tempo
        phase = state.phase ?? tempo.phase(atProgress: figure.scene.movement.still)
        deep = tempo.progress(at: phase)
        super.init(frame: .zero, device: figure.engine.device)
        colorPixelFormat = BodyEngine.colour
        framebufferOnly = true
        autoResizeDrawable = true
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        // The shader writes finished sRGB values, so half-transparent edges mix with the page as everywhere else in the app.
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        pan.addTarget(self, action: #selector(panMoved)); pinch.addTarget(self, action: #selector(pinched)); twice.addTarget(self, action: #selector(tappedTwice))
        pan.maximumNumberOfTouches = 1
        twice.numberOfTapsRequired = 2
        for recognizer in [pan, pinch, twice] { recognizer.delegate = self; addGestureRecognizer(recognizer) }
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
        }
        apply(state, first: true)
        BodyTrace.add("init")
    }
    private func say(_ name: String, _ touches: Set<UITouch>) {
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        BodyTrace.add(String(format: "%@ %.0f,%.0f t%.3f", name, p.x, p.y, t.timestamp.truncatingRemainder(dividingBy: 1000)))
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesBegan(touches, with: event); say("down", touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesEnded(touches, with: event); say("up", touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesCancelled(touches, with: event); say("cancelled", touches) }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not from a file") }

    /// These two arrive on any thread.
    @objc private nonisolated func powerChanged() {
        Task { @MainActor [weak self] in
            self?.isSaving = Self.mustSave
            self?.pace()
        }
    }

    func apply(_ new: BodySurfaceState, first: Bool = false) {
        guard first || new != state else { return }
        if new.home != state.home { camera = new.home; spin = 0 }
        if new.wishes != state.wishes, let wish = new.wish { camera = wish; spin = 0 }
        if !new.runs, let fixed = new.phase, first || state.runs || fixed != state.phase {
            phase = fixed
            deep = figure.scene.movement.tempo.progress(at: fixed)
        }
        state = new
        isOpaque = new.page != nil
        layer.isOpaque = isOpaque
        isUserInteractionEnabled = new.touch != .none
        if !new.isShown { lastTime = nil; spin = 0 }
        pace()
        redraw()
    }

    private var needsClock: Bool { state.isShown && window != nil && (state.runs || isTurning || spin != 0) }

    /// Runs a clock only when something moves. Otherwise one picture is drawn when something changes.
    private func pace() {
        let wanted = needsClock
        preferredFramesPerSecond = BodyPace.pictures(turning: isTurning || spin != 0, saving: isSaving)
        if isPaused == wanted { lastTime = nil }
        enableSetNeedsDisplay = !wanted
        isPaused = !wanted
        if !wanted { redraw() }
    }
    private func redraw() {
        if isPaused, state.isShown { setNeedsDisplay() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        pace()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        redraw()
    }

    override func draw(_ rect: CGRect) {
        guard state.isShown, window != nil, drawableSize.width >= 1, drawableSize.height >= 1 else { return }
        defer { let took = CACurrentMediaTime() - lastDraw; if took > 0.1 { BodyTrace.add(String(format: "draw %.0f ms", took * 1000)) } }
        lastDraw = CACurrentMediaTime()
        let begin = CACurrentMediaTime(), step = min(lastTime.map { begin - $0 } ?? 0, 0.1)
        if needsClock { lastTime = begin }
        let movement = figure.scene.movement
        if state.runs { phase = (phase + step / movement.tempo.duration).truncatingRemainder(dividingBy: 1) }
        let u = movement.tempo.progress(at: phase)
        // The camera follows slowly; a picture that stands still is there at once.
        deep = state.runs ? deep + (u - deep) * (1 - exp(-step * 3)) : u
        if spin != 0, !isTurning {
            camera.turn(yaw: spin * step)
            spin *= exp(-step * 4)
            if abs(spin) < 4 { spin = 0; onCamera(camera); pace() }
        }

        let interval = Body3DLog.signposter.beginInterval("picture")
        defer { Body3DLog.signposter.endInterval("picture", interval) }
        do {
            let width = Int(drawableSize.width), height = Int(drawableSize.height)
            if targets?.width != width || targets?.height != height { targets = try BodyTargets(figure.engine, width: width, height: height) }
            guard let targets, let drawable = currentDrawable, drawable.texture.width == width, drawable.texture.height == height else { return }
            let picture = Body3DPicture(progress: u, deep: deep, yaw: camera.yaw, pitch: camera.pitch, zoom: camera.zoom, dark: state.colours.dark,
                                      colours: state.colours.body3D, page: state.page)
            let drawn = try figure.draw(picture, into: (drawable.texture, targets), present: drawable) { @Sendable [weak self] result, _ in
                if case .success(let seconds) = result { Body3DLog.signposter.emitEvent("chip", "\(seconds * 1000, format: .fixed(precision: 2)) ms") }
                Task { @MainActor in self?.finished(result) }
            }
            // All three pictures are still on their way: this one is left out, and a still one is tried again.
            if !drawn, isPaused { Task { @MainActor [weak self] in self?.redraw() } }
            if drawn { meter.drew(processor: CACurrentMediaTime() - begin) }
        } catch {
            fail(error)
        }
    }

    private func finished(_ result: Result<Double, any Error>) {
        switch result {
        case .success(let seconds):
            failures = 0
            if let reading = meter.finished(chip: seconds, pictures: isPaused ? 0 : preferredFramesPerSecond, device: figure.engine.device), state.measures { onReading(reading) }
        case .failure(let error):
            // A picture that was on its way when the app left the screen is refused; that is no fault.
            if (error as? MTLCommandBufferError)?.code == .notPermitted { return }
            failures += 1
            if failures >= 2 { fail(error) } else { redraw() }
        }
    }

    private func fail(_ error: any Error) {
        Body3DLog.log.error("3D body: \(String(describing: error), privacy: .public)")
        isPaused = true
        enableSetNeedsDisplay = false
        // Not inside a layout or a drawing of SwiftUI.
        Task { @MainActor [onFailure] in onFailure(error) }
    }

    // MARK: Touch

    /// Degrees per point: the width of a phone is a bit more than half a turn.
    private static let degrees = 0.5

    /// The first movement decides, once: sideways turns the body, down is for the screen (if it asked for it), everything else is
    /// not ours.
    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        guard recognizer === pan else { return true }
        // Where the finger went; the speed only if it has not moved yet.
        let moved = pan.translation(in: self), v = moved == .zero ? pan.velocity(in: self) : moved
        panTurns = state.touch == .free || abs(v.x) > abs(v.y)
        BodyTrace.add(String(format: "should %.0f,%.0f turns %d", v.x, v.y, panTurns ? 1 : 0))
        return panTurns || (onSwipeDown != nil && v.y > 0)
    }

    @objc private func panMoved() {
        let moved = pan.translation(in: self)
        BodyTrace.add(String(format: "pan%d %.0f,%.0f v%.0f yaw%.0f", pan.state.rawValue, moved.x, moved.y, pan.velocity(in: self).x, camera.yaw))
        if !panTurns {
            // "Swipe down on the person" belongs to the screen (80 points, docs of the workout screen).
            if pan.state == .ended, moved.y >= 80, moved.y > abs(moved.x) { onSwipeDown?() }
            return
        }
        switch pan.state {
        case .began, .changed:
            if pan.state == .began {
                spin = 0
                isTurning = true
                // What moved before it was clear that this is a turn counts, except for the first points: no jump, and nothing is
                // lost when the phone is busy and the first report comes late.
                panned = CGPoint(x: min(max(moved.x, -10), 10), y: min(max(moved.y, -10), 10))
            }
            follow(moved)
        default:
            if pan.state == .ended { follow(moved) }
            let speed = -pan.velocity(in: self).x * Self.degrees
            spin = pan.state == .ended && !state.reduceMotion && abs(speed) > 40 ? min(max(speed, -360), 360) : 0
            isTurning = false
            pace()
            onCamera(camera)
        }
    }

    /// Not `setTranslation`: it also resets the velocity, which the spin needs.
    private func follow(_ moved: CGPoint) {
        camera.turn(yaw: -(moved.x - panned.x) * Self.degrees, pitch: state.touch == .free ? (moved.y - panned.y) * 0.25 : 0)
        panned = moved
        redraw()
    }

    @objc private func pinched() {
        camera.zoom(by: pinch.scale)
        pinch.scale = 1
        isTurning = pinch.state == .began || pinch.state == .changed
        redraw()
        if !isTurning { onCamera(camera) }
    }

    @objc private func tappedTwice() {
        spin = 0
        camera = state.home
        pace()
        redraw()
        onCamera(camera)
    }
}

extension BodySurface: UIGestureRecognizerDelegate {
    /// Lists and the swipe back wait until it is clear that this is no turn. The swipe from the edge does not.
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        recognizer === pan && other is UIPanGestureRecognizer && !(other is UIScreenEdgePanGestureRecognizer) && other.view !== self
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        (recognizer === pinch && other === pan) || (recognizer === pan && other === pinch)
    }
}

/// The numbers a phone can tell: see the line of `-body3d stats`.
struct BodyReading: Equatable, Sendable {
    /// Pictures a second now, and wanted. 0 wanted: it stands still.
    var pictures: Double
    var wanted: Int
    /// Milliseconds per picture, the middle one of the last 60.
    var processor, chip: Double
    /// Megabytes: what Metal holds for the app, and the whole app as iOS counts it.
    var metal, app: Double

    var text: String {
        String(format: "%.0f/%d per s  cpu %.1f ms  gpu %.1f ms  metal %.0f MB  app %.0f MB", pictures, wanted, processor, chip, metal, app)
    }
}

/// Collects the times of the pictures and gives a reading twice a second.
struct BodyMeter {
    private var processor: [Double] = [], chip: [Double] = [], times: [CFTimeInterval] = []
    private var lastReading = 0.0

    mutating func drew(processor seconds: Double) { Self.keep(&processor, seconds) }

    mutating func finished(chip seconds: Double, pictures wanted: Int, device: any MTLDevice, now: CFTimeInterval = CACurrentMediaTime()) -> BodyReading? {
        Self.keep(&chip, seconds)
        Self.keep(&times, now)
        guard now - lastReading >= 0.5 else { return nil }
        lastReading = now
        let recent = times.filter { now - $0 <= 1 }
        let rate = recent.count > 1 ? Double(recent.count - 1) / max(now - recent[0], 0.001) : 0
        return BodyReading(pictures: rate, wanted: wanted, processor: Self.middle(processor) * 1000, chip: Self.middle(chip) * 1000,
                           metal: Double(device.currentAllocatedSize) / 1_048_576, app: Self.footprint)
    }

    private static func keep(_ list: inout [Double], _ value: Double) {
        list.append(value)
        if list.count > 60 { list.removeFirst() }
    }
    private static func middle(_ list: [Double]) -> Double { list.isEmpty ? 0 : list.sorted()[list.count / 2] }

    /// Megabytes of the app as iOS counts them against its limit.
    static var footprint: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(task_self_trap(), task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}

struct BodySurfaceView: UIViewRepresentable {
    let figure: Body3DFigure
    let state: BodySurfaceState
    let onCamera: @MainActor (BodyCamera) -> Void
    let onSwipeDown: (@MainActor () -> Void)?
    let onFailure: @MainActor (any Error) -> Void
    let onReading: @MainActor (BodyReading) -> Void

    func makeUIView(context: Context) -> BodySurface {
        let view = BodySurface(figure, state)
        connect(view)
        return view
    }
    func updateUIView(_ view: BodySurface, context: Context) {
        connect(view)
        view.apply(state)
    }
    private func connect(_ view: BodySurface) {
        view.onCamera = onCamera; view.onSwipeDown = onSwipeDown; view.onFailure = onFailure; view.onReading = onReading
    }
}
