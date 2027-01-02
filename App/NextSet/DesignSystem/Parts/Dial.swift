import LiftData
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// A row of numbers like the scale of an instrument: one large number in the middle, its neighbours beside it, and a
/// finger moves the row to any other. The numbers grow from left to right in every language.
///
/// ```swift
/// Dial("Repetitions", value: $reps, planned: 10, look: .init(middle: .white, size: 190)) { "\($0) reps" } onCommit: { number in
///     save(number)
/// }
/// ```
///
/// - A tap on the middle, or anywhere but on a neighbour, gives `onCommit` the number in the middle.
/// - A tap on a neighbour gives `onCommit` that number (``NeighborTap/commits``), or rolls it into the middle (``NeighborTap/rolls``).
/// - A slide only changes `value`, when the finger leaves: to the number the row will come to rest on. It never commits.
///   What is a tap and what a slide decides ``DialTouch``.
///
/// The dial takes all the room it gets, and all of it takes touches. It is one adjustable element for VoiceOver; a double
/// tap commits. Hide it with `opacity` and `allowsHitTesting`, or show only its neighbours with `middleOpacity`.
struct Dial: View {
    /// Colours and sizes. Sizes are the largest ones: a wide number gets a smaller one by itself.
    struct Look: Equatable {
        var middle: Color
        var side: Color
        var size: CGFloat
        var sideSize: CGFloat
        /// Distance of a neighbour's middle from the edge.
        var inset: CGFloat

        init(middle: Color, side: Color? = nil, size: CGFloat = 190, sideSize: CGFloat = 54, inset: CGFloat = DialRow.inset) {
            self.middle = middle
            self.side = side ?? middle
            self.size = size
            self.sideSize = sideSize
            self.inset = inset
        }
    }

    enum NeighborTap: Equatable { case commits, rolls }

    private let label: String
    @Binding private var value: Int
    private let planned: Int
    private let range: ClosedRange<Int>
    private let look: Look
    private let row: CGFloat?
    private let neighborTap: NeighborTap
    private let middleOpacity: Double
    private let sideOpacity: Double
    private let spokenValue: (Int) -> String
    private let onPress: (Bool) -> Void
    private let onTouch: (Bool) -> Void
    private let onPass: (Int) -> Void
    private let onCommit: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SharedSettings.self) private var settings: SharedSettings?

    @State private var touch: DialTouch?
    @State private var flight: DialFlight?
    @State private var pressed: DialRow.Part?
    /// What ``onTouch`` was told last.
    @State private var isTouched = false
    @State private var ticks = DialTicks()

    /// - Parameters:
    ///   - label: What VoiceOver calls it: "Repetitions".
    ///   - value: The number in the middle. Changing it from outside moves the row there at once.
    ///   - planned: The number of the plan; passing it ticks a little stronger.
    ///   - row: Height of the middle of the numbers, from the top of the dial; `nil` for the middle of it.
    ///   - spokenValue: A number in words, with its unit.
    ///   - onPress: A finger is on a number and lifting it now would commit.
    ///   - onTouch: `true` from the moment a finger is down until it has left and the row stands: what the finger did is stored
    ///     by then, and nothing should change under it before.
    ///   - onPass: Another number is in the middle, while the finger moves the row or the row rolls.
    ///   - onCommit: A tap on the middle or on a neighbour.
    init(
        _ label: String, value: Binding<Int>, planned: Int, in range: ClosedRange<Int> = 0...100, look: Look, row: CGFloat? = nil,
        neighborTap: NeighborTap = .commits, middleOpacity: Double = 1, sideOpacity: Double = 1,
        spokenValue: @escaping (Int) -> String, onPress: @escaping (Bool) -> Void = { _ in }, onTouch: @escaping (Bool) -> Void = { _ in },
        onPass: @escaping (Int) -> Void = { _ in }, onCommit: @escaping (Int) -> Void
    ) {
        self.label = label
        _value = value
        self.planned = planned
        self.range = range
        self.look = look
        self.row = row
        self.neighborTap = neighborTap
        self.middleOpacity = middleOpacity
        self.sideOpacity = sideOpacity
        self.spokenValue = spokenValue
        self.onPress = onPress
        self.onTouch = onTouch
        self.onPass = onPass
        self.onCommit = onCommit
    }

    var body: some View {
        GeometryReader { proxy in
            content(DialRow(width: proxy.size.width, size: look.size, sideSize: look.sideSize, inset: look.inset), middle: row ?? proxy.size.height / 2)
        }
        // Left is less, in Hebrew too; and a finger that goes right goes right.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: spokenValue(value)))
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: roll(to: value + 1)
            case .decrement: roll(to: value - 1)
            @unknown default: break
            }
        }
        .accessibilityAction { onCommit(value) }
        .task(id: flight) {
            // Once the row stands, nothing asks for pictures any more.
            guard let flight else { return }
            try? await Task.sleep(for: .seconds(max(0, flight.duration - Date().timeIntervalSince(flight.start))))
            guard !Task.isCancelled else { return }
            self.flight = nil
            settle()
        }
        // A finger that is on it when it goes away never reports its end.
        .onDisappear { tell(false) }
    }

    private func content(_ places: DialRow, middle: CGFloat) -> some View {
        let scale = DialScale(range: range, notch: places.pitch), held = touch?.position
        let flying = held == nil && flight?.to == value ? flight : nil
        return TimelineView(.animation(paused: flying == nil)) { context in
            let position = held ?? flying?.position(at: context.date) ?? Double(value)
            DialNumbers(
                position: position, range: range, places: places, middle: middle, look: look, pressed: pressed,
                middleOpacity: middleOpacity, sideOpacity: sideOpacity
            )
            .onChange(of: scale.nearest(to: position)) { _, number in
                if held != nil || flying != nil { ticks.pass(number, isPlanned: number == planned, isOn: settings?.hapticsOn ?? true) }
                onPass(number)
            }
        }
        .contentShape(.rect)
        .gesture(DialFinger { event in handle(event, places, scale, middle) })
    }

    // MARK: The finger

    private func handle(_ event: DialFinger.Event, _ places: DialRow, _ scale: DialScale, _ middle: CGFloat) {
        #if DEBUG
        DialTrace.shared.note("\(event.phase)")
        #endif
        switch event.phase {
        case .down:
            let now = Date(), rolling = flight?.to == value ? flight : nil
            guard let part = places.part(at: event.location, row: middle) else { return }
            let position = rolling?.position(at: now) ?? Double(value), isRolling = rolling?.isRolling(at: now) ?? false
            ticks.begin(at: scale.nearest(to: position))
            flight = nil
            tell(true)
            touch = DialTouch(at: event.location, time: event.time, on: scale, position: position, catchesRow: isRolling || event.isSpoiled)
            press(touch?.kind == .tap ? part : nil)
        case .move:
            follow(event)
        case .up:
            follow(event)
            guard let finger = touch else { return }
            end()
            switch finger.kind {
            case .slide:
                fly(from: finger.position, pace: finger.pace(at: event.time), to: finger.landing(at: event.time), places.pitch)
            case .tap:
                let part = places.part(at: finger.start, row: middle) ?? .middle
                let number = value + (part == .less ? -1 : part == .more ? 1 : 0), isNumber = range.contains(number)
                let rolls = part != .middle && isNumber && neighborTap == .rolls
                fly(from: finger.position, pace: 0, to: rolls ? number : value, places.pitch)
                if isNumber, !rolls { onCommit(number) }
            }
            settle()
        case .lost:
            guard let finger = touch else { return }
            end()
            // The system took the finger away (a call, the edge of the screen): nobody let go, so the number stays as it was.
            fly(from: finger.position, pace: 0, to: value, places.pitch)
            settle()
        }
    }

    private func follow(_ event: DialFinger.Event) {
        guard var finger = touch else { return }
        finger.move(to: event.location, time: event.time)
        if event.isSpoiled { finger.spoil() }
        touch = finger
        if finger.kind == .slide { press(nil) }
    }

    private func end() {
        touch = nil
        press(nil)
    }

    /// The finger has left and the row stands.
    private func settle() {
        if touch == nil, flight == nil { tell(false) }
    }

    private func tell(_ isDown: Bool) {
        guard isTouched != isDown else { return }
        isTouched = isDown
        onTouch(isDown)
    }

    private func press(_ part: DialRow.Part?) {
        guard pressed != part else { return }
        pressed = part
        onPress(part != nil)
    }

    private func fly(from position: Double, pace: Double, to number: Int, _ pitch: Double) {
        value = number
        // Without motion the row stands on its number at once; following the finger is no animation.
        flight = reduceMotion || abs(position - Double(number)) * pitch < 0.5
            ? nil : DialFlight(from: position, speed: pace, to: number, start: Date(), pitch: pitch)
    }

    /// One step by VoiceOver.
    private func roll(to number: Int) {
        guard range.contains(number) else { return }
        let old = value
        ticks.begin(at: old)
        fly(from: Double(old), pace: 0, to: number, 155)
    }
}

/// The digits for one position of the row. Everything here is moved and scaled after the layout.
private struct DialNumbers: View {
    let position: Double
    let range: ClosedRange<Int>
    let places: DialRow
    let middle: CGFloat
    let look: Dial.Look
    let pressed: DialRow.Part?
    let middleOpacity: Double
    let sideOpacity: Double

    var body: some View {
        let nearest = Int(position.rounded())
        ZStack {
            ForEach(Array(max(range.lowerBound, nearest - 2)...max(range.lowerBound, min(range.upperBound, nearest + 2))), id: \.self) { number in
                digits(number, distance: Double(number) - position)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func digits(_ number: Int, distance: Double) -> some View {
        let text = String(number), unit = NumberFace.width(of: text)
        let drawn = places.middleSize(unitWidth: unit)
        let inMiddle = max(0, 1 - abs(distance))
        return NumberShape(outline: NumberFace.path(text, size: drawn))
            .fill(look.middle == look.side ? look.middle : look.side.mix(with: look.middle, by: inMiddle))
            .frame(width: 1, height: 1)
            .animation(.spring(duration: 0.12, bounce: 0)) { $0.scaleEffect(pressScale(distance)) }
            .scaleEffect(places.size(distance: distance, unitWidth: unit) / drawn)
            .offset(x: places.x(distance: distance) - 0.5, y: middle - 0.5)
            .opacity((sideOpacity + (middleOpacity - sideOpacity) * inMiddle) * places.opacity(distance: distance))
    }

    /// The number under the finger answers at once.
    private func pressScale(_ distance: Double) -> Double {
        switch pressed {
        case .middle where abs(distance) < 0.5: 0.97
        case .less where distance < -0.5 && distance > -1.5: 1.12
        case .more where distance > 0.5 && distance < 1.5: 1.12
        default: 1
        }
    }
}

/// A short tick for every number that passes the middle, never two for the same.
@MainActor
private final class DialTicks {
    private lazy var generator = UIImpactFeedbackGenerator(style: .rigid)
    private var last: Int?

    func begin(at number: Int) {
        last = number
        generator.prepare()
    }

    func pass(_ number: Int, isPlanned: Bool, isOn: Bool) {
        guard number != last else { return }
        last = number
        guard isOn else { return }
        generator.impactOccurred(intensity: isPlanned ? 0.9 : 0.5)
        generator.prepare()
    }
}

/// One finger from the first touch on, with the exact times of its samples.
///
/// While the app is busy a finger may come down and leave before anything is told: then there is one action for both. So
/// every step is kept with its place and its time, and an action hands over all of them in their order. No tap gets lost.
private struct DialFinger: UIGestureRecognizerRepresentable {
    enum Phase { case down, move, up, lost }

    struct Event {
        let phase: Phase
        let location: CGPoint
        let time: TimeInterval
        /// A second finger came down.
        let isSpoiled: Bool
    }

    let onEvent: @MainActor (Event) -> Void

    func makeUIGestureRecognizer(context: Context) -> Recognizer { Recognizer() }

    func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
        let steps = recognizer.takeSteps(), here = context.converter.localLocation
        for step in steps {
            // The converter knows the newest place only; the earlier ones are as far from it here as in the window.
            let way = steps.last.map { CGPoint(x: step.location.x - $0.location.x, y: step.location.y - $0.location.y) } ?? .zero
            let place = CGPoint(x: here.x + way.x, y: here.y + way.y)
            onEvent(Event(phase: step.phase, location: place, time: step.time, isSpoiled: step.isSpoiled))
        }
        // Another gesture took the finger: that is no step of it.
        if recognizer.state == .cancelled || recognizer.state == .failed, steps.last?.phase != .lost {
            onEvent(Event(phase: .lost, location: here, time: 0, isSpoiled: false))
        }
    }

    final class Recognizer: UIGestureRecognizer {
        /// What the finger did and nobody was told yet, with places in the window.
        private var steps: [Event] = []
        private var isSpoiled = false
        private var finger: UITouch?

        func takeSteps() -> [Event] {
            defer { steps = [] }
            return steps
        }

        private func note(_ phase: Phase, _ touch: UITouch) {
            steps.append(Event(phase: phase, location: touch.location(in: nil), time: touch.timestamp, isSpoiled: isSpoiled))
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            if let finger {
                for other in touches { ignore(other, for: event) }
                isSpoiled = true
                note(.move, finger)
                state = .changed
            } else if let first = touches.first {
                finger = first
                isSpoiled = touches.count > 1
                for other in touches where other !== first { ignore(other, for: event) }
                note(.down, first)
                state = .began
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesMoved(touches, with: event)
            guard let finger, touches.contains(finger) else { return }
            note(.move, finger)
            state = .changed
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesEnded(touches, with: event)
            guard let finger, touches.contains(finger) else { return }
            note(.up, finger)
            state = .ended
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesCancelled(touches, with: event)
            guard let finger, touches.contains(finger) else { return }
            note(.lost, finger)
            state = .cancelled
        }

        override func reset() {
            super.reset()
            finger = nil
            isSpoiled = false
        }
    }
}

#if DEBUG
/// What the fingers did on the dials, for the UI tests: when a tap had no effect, the page of a failed test tells whether the
/// finger arrived, was taken away by the system ("lost"), or came while "Done" slept ("asleep"). And
/// of the keypad: every key, and "kept" for its "Done".
@MainActor
@Observable
final class DialTrace {
    static let shared = DialTrace()
    private(set) var steps: [String] = []

    func note(_ step: String) {
        guard LaunchEnvironment.isUITesting, steps.last != step || step != "move" else { return }
        steps = steps.suffix(11) + [step]
    }
}
#endif

#Preview("Dial") {
    @Previewable @State var reps = 10
    Dial("Repetitions", value: $reps, planned: 10, look: .init(middle: .white)) { "\($0)" } onCommit: { _ in }
        .frame(height: 300)
        .background(Color.red)
}
