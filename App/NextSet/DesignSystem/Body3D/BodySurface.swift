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
    /// The lowest first angle of ``AnatomyLook`` is -5: a finger that turns sideways must not move the camera up.
    static let pitches = -5.0...50.0, zooms = 0.85...3.2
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
    /// The phone is so hot that iOS turns things off: the body stands still where it is until it has cooled down. A finger may
    /// still turn it.
    static func mustRest(_ heat: ProcessInfo.ThermalState) -> Bool { heat == .critical }

    /// How often a body behind a sheet looks whether it is seen again.
    static let looks = 4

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
    /// Place on the path (0...1) of a still picture while it does not run; `nil` keeps the moment where it stopped.
    var place: Double?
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

/// The view that draws. It owns the clock and the camera, so that a picture costs SwiftUI nothing.
final class BodySurface: MTKView {
    let figure: Body3DFigure
    var onCamera: @MainActor (BodyCamera) -> Void = { _ in }
    var onSwipeDown: (@MainActor () -> Void)?
    var onFailure: @MainActor (any Error) -> Void = { _ in }
    var onReading: @MainActor (BodyReading) -> Void = { _ in }

    private(set) var camera: BodyCamera
    private var state: BodySurfaceState
    /// The body as it lives; its time goes on only here, so a pause, another screen or a hot phone keep it where it is.
    private(set) var life: AnatomyLife
    /// Where a still picture stands; `nil` once the body lives.
    private(set) var place: Double?
    private var lastTime: CFTimeInterval?
    /// When the last picture was drawn while the clock ran.
    private var lastDrawn: CFTimeInterval?
    private var targets: BodyTargets?
    private var isTurning = false { didSet { if isTurning != oldValue { pace() } } }
    /// Degrees a second after the finger let go.
    private var spin = 0.0
    private var failures = 0
    private var meter = BodyMeter()
    private let pan = UIPanGestureRecognizer(), pinch = UIPinchGestureRecognizer(), twice = UITapGestureRecognizer()
    private var panTurns = true
    /// How far the finger had moved at the last report.
    private var panned = CGPoint.zero
    private var pannedAt = 0.0
    /// Where the finger came down.
    private var touched = CGPoint.zero
    private var isSaving = BodySurface.mustSave
    private var isResting = BodyPace.mustRest(ProcessInfo.processInfo.thermalState)
    /// A sheet or another screen lies over the whole body, or it has been scrolled away. iOS says nothing when that begins or
    /// ends, so the clock goes on slowly and looks.
    private(set) var isCovered = false
    /// Pictures so far; for the tests.
    private(set) var drawn = 0
    /// Whether the memory of the size of the view is held; for the tests.
    var hasTargets: Bool { targets != nil }
    /// Tries in a row to draw a still picture for which there was no room.
    private var missed = 0
    /// The close crop of a small picture, and the angle and width it is for.
    private var crop: (key: SIMD3<Double>, shot: BodyFraming.Shot?)?

    /// Low Power Mode, or a phone that is getting hot.
    static var mustSave: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue }

    init(_ figure: Body3DFigure, _ state: BodySurfaceState) {
        self.figure = figure; self.state = state
        // SwiftUI may make the view again: it goes on at the angle the user had.
        camera = state.wish ?? state.home
        life = AnatomyLife(figure.scene.movement)
        if !state.runs { place = state.place ?? TellingMoment.progress(of: figure.scene.movement) }
        super.init(frame: .zero, device: figure.engine.device)
        colorPixelFormat = BodyEngine.colour
        framebufferOnly = true
        autoResizeDrawable = true
        backgroundColor = .clear
        // While the frame is animated the last picture keeps its proportions.
        layer.contentsGravity = .resizeAspect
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
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not from a file") }

    /// These two arrive on any thread.
    @objc private nonisolated func powerChanged() {
        Task { @MainActor [weak self] in
            self?.isSaving = Self.mustSave
            self?.isResting = BodyPace.mustRest(ProcessInfo.processInfo.thermalState)
            self?.pace()
        }
    }

    func apply(_ new: BodySurfaceState, first: Bool = false) {
        guard first || new != state else { return }
        if new.home != state.home { camera = new.home; spin = 0 }
        if new.wishes != state.wishes, let wish = new.wish { camera = wish; spin = 0 }
        if new.runs, let from = place {
            life.start(from: from)
            place = nil
        } else if !new.runs, let fixed = new.place, first || state.runs || fixed != state.place {
            place = fixed
        }
        state = new
        missed = 0
        isOpaque = new.page != nil
        layer.isOpaque = isOpaque
        isUserInteractionEnabled = new.touch != .none
        if !new.isShown {
            lastTime = nil; spin = 0
            // Nobody sees it: the shadow alone is 4 MB. Made again with the next picture.
            targets = nil
        }
        pace()
        redraw()
    }

    private var moves: Bool { state.runs && !isResting }
    private var needsClock: Bool { state.isShown && window != nil && (moves || isTurning || spin != 0) }

    /// Runs a clock only when something moves. Otherwise one picture is drawn when something changes.
    private func pace() {
        let wanted = needsClock
        preferredFramesPerSecond = isCovered ? BodyPace.looks : BodyPace.pictures(turning: isTurning || spin != 0, saving: isSaving)
        if isPaused == wanted { lastTime = nil; lastDrawn = nil }
        enableSetNeedsDisplay = !wanted
        isPaused = !wanted
        if !wanted { redraw() }
    }
    private func redraw() {
        if isPaused, state.isShown { setNeedsDisplay() }
    }
    /// A still picture that could not be drawn now is drawn a moment later; a moving one has the next beat of the clock.
    private func redrawLater() {
        guard isPaused else { return }
        missed += 1
        guard missed < 60 else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(20))
            self?.redraw()
        }
    }

    /// Whether all of the body is hidden: scrolled out of every view around it, or behind what was presented over this screen. A
    /// menu, a question or a low sheet does not hide it.
    private var mustWait: Bool {
        guard let window else { return true }
        var seen = convert(bounds, to: window).intersection(window.bounds), around = superview
        while let now = around, !seen.isEmpty {
            if now.isHidden { return true }
            if now.clipsToBounds { seen = seen.intersection(now.convert(now.bounds, to: window)) }
            around = now.superview
        }
        if seen.isEmpty { return true }
        var responder: UIResponder? = self
        while let now = responder, !(now is UIViewController) { responder = now.next }
        var front = (responder as? UIViewController)?.presentedViewController
        let place = convert(bounds, to: window)
        while let now = front {
            if !now.isBeingPresented, !now.isBeingDismissed, let view = now.viewIfLoaded, view.window === window, view.convert(view.bounds, to: window).insetBy(dx: -1, dy: -1).contains(place) { return true }
            front = now.presentedViewController
        }
        return false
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
        // The first picture is always drawn: nobody should find an empty place.
        let waits = needsClock && drawn > 0 && mustWait
        if waits != isCovered {
            isCovered = waits
            lastTime = nil; lastDrawn = nil
            pace()
        }
        guard !waits else { return }
        // With two on their way and one on the screen iOS has no fourth: asking for it would hold up the main thread.
        guard figure.waiting < 2 else { redrawLater(); return }
        let begin = CACurrentMediaTime(), step = min(lastTime.map { begin - $0 } ?? 0, 0.1)
        if needsClock { lastTime = begin }
        if moves { life.advance(step) }
        if spin != 0, !isTurning {
            camera.turn(yaw: spin * step)
            spin *= exp(-step * 4)
            if abs(spin) < 4 { spin = 0; onCamera(camera); pace() }
        }

        let interval = Body3DLog.signposter.beginInterval("picture")
        defer { Body3DLog.signposter.endInterval("picture", interval) }
        do {
            let width = Int(drawableSize.width), height = Int(drawableSize.height)
            if targets?.width != width || targets?.height != height { targets = try BodyTargets(figure.engine, width: width, height: height, after: targets) }
            guard let targets, let drawable = currentDrawable, drawable.texture.width == width, drawable.texture.height == height else { redrawLater(); return }
            // The camera of a squat goes down with the lifter.
            let u = place ?? min(max(life.progress, 0), 1), points = Double(bounds.width)
            let picture = Body3DPicture(progress: u, deep: u, yaw: camera.yaw, pitch: camera.pitch, zoom: camera.zoom, dark: state.colours.dark,
                                      colours: state.colours.body3D, page: state.page, shot: close(points), life: place == nil ? life : nil, points: points)
            let isOnItsWay = try figure.draw(picture, into: (drawable.texture, targets), present: drawable) { @Sendable [weak self] result, _ in
                if case .success(let seconds) = result { Body3DLog.signposter.emitEvent("chip", "\(seconds * 1000, format: .fixed(precision: 2)) ms") }
                Task { @MainActor in self?.finished(result) }
            }
            if !isOnItsWay { redrawLater() }
            if isOnItsWay {
                missed = 0
                drawn += 1
                meter.drew(processor: CACurrentMediaTime() - begin, after: lastDrawn.map { begin - $0 }, now: begin)
                lastDrawn = needsClock ? begin : nil
            }
        } catch {
            fail(error)
        }
    }

    /// A picture up to ``AnatomyCrop/widestPoints`` wide comes close to the working muscle.
    private func close(_ points: Double) -> BodyFraming.Shot? {
        guard points <= AnatomyCrop.widestPoints else { return nil }
        let key = SIMD3(camera.yaw, camera.pitch, points)
        if crop?.key != key { crop = (key, figure.close(points: points, yaw: camera.yaw, pitch: camera.pitch)) }
        guard var shot = crop?.shot else { return nil }
        shot.size /= camera.zoom
        return shot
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
        let moved = way
        panTurns = state.touch == .free || abs(moved.x) > abs(moved.y)
        return panTurns || (onSwipeDown != nil && moved.y > 0)
    }
    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if recognizer === pan, pan.numberOfTouches == 0 { touched = touch.location(in: self) }
        return true
    }
    /// From where the finger came down to where it is. Not the recogniser's translation: that starts again at zero when the
    /// slide is recognised, and with no speed yet (a busy phone) it has no direction, so that the slide was refused.
    private var way: CGPoint {
        let now = pan.location(in: self)
        return CGPoint(x: now.x - touched.x, y: now.y - touched.y)
    }

    @objc private func panMoved() {
        let moved = way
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
            // A finger that rested before it left lets go of a body that stands: the recogniser still tells the old speed then.
            let rested = CACurrentMediaTime() - pannedAt > 0.08
            if pan.state == .ended { follow(moved) }
            let speed = rested ? 0 : -pan.velocity(in: self).x * Self.degrees
            spin = pan.state == .ended && !state.reduceMotion && abs(speed) > 40 ? min(max(speed, -360), 360) : 0
            isTurning = false
            pace()
            onCamera(camera)
        }
    }

    private func follow(_ moved: CGPoint) {
        camera.turn(yaw: -(moved.x - panned.x) * Self.degrees, pitch: state.touch == .free ? (moved.y - panned.y) * 0.25 : 0)
        panned = moved
        pannedAt = CACurrentMediaTime()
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

/// The numbers a phone can tell: the line of `-body3d stats`, and the page "Try the 3D body".
struct BodyReading: Equatable, Sendable {
    /// Pictures a second now, and wanted. 0 wanted: it stands still.
    var pictures: Double
    var wanted: Int
    /// Milliseconds per picture, the middle one of the last 60.
    var processor, chip: Double
    /// The longest time between two pictures in a row, milliseconds; 0: not known yet. The first second of moving does not count.
    var slowest: Double
    /// Megabytes: what Metal holds for the app, and the whole app as iOS counts it.
    var metal, app: Double

    var text: String {
        String(format: "%.0f/%d per s, %.0f ms  cpu %.1f ms  gpu %.1f ms  metal %.0f MB  app %.0f MB", pictures, wanted, slowest, processor, chip, metal, app)
    }
}

/// Collects the times of the pictures and gives a reading twice a second.
struct BodyMeter {
    private var processor: [Double] = [], chip: [Double] = [], times: [CFTimeInterval] = []
    private var lastReading = 0.0
    private var movesSince: CFTimeInterval?
    private(set) var slowest = 0.0

    /// - Parameter gap: The time since the picture before, if both are of one run of the clock.
    mutating func drew(processor seconds: Double, after gap: CFTimeInterval?, now: CFTimeInterval) {
        Self.keep(&processor, seconds)
        guard let gap else { movesSince = now; return }
        // The first pictures wait for the graphics chip to get everything ready.
        if let movesSince, now - movesSince > 1 { slowest = max(slowest, gap) }
    }

    mutating func finished(chip seconds: Double, pictures wanted: Int, device: any MTLDevice, now: CFTimeInterval = CACurrentMediaTime()) -> BodyReading? {
        Self.keep(&chip, seconds)
        Self.keep(&times, now)
        guard now - lastReading >= 0.5 else { return nil }
        lastReading = now
        let recent = times.filter { now - $0 <= 1 }
        let rate = recent.count > 1 ? Double(recent.count - 1) / max(now - recent[0], 0.001) : 0
        return BodyReading(pictures: rate, wanted: wanted, processor: Self.middle(processor) * 1000, chip: Self.middle(chip) * 1000,
                           slowest: slowest * 1000, metal: Double(device.currentAllocatedSize) / 1_048_576, app: Self.footprint)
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
