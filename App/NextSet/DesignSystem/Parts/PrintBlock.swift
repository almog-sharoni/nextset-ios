import LiftData
import SwiftUI
import UIKit

/// Where a workout stands, as the ``PrintBlock`` shows it. Changing it starts the motion.
enum PrintPhase: Equatable {
    /// The set is being done: the dial is on the block.
    case lifting(after: Arrival = .nothing)
    /// A set is saved: its number is printed on the page, the block is the clock of the rest.
    case resting(PrintedSet, rest: RestSpan)
    /// The end: the colour stays over the whole screen.
    case full(PrintedSet)

    /// How the next set came.
    enum Arrival: Equatable {
        /// Without motion, or with a quiet one.
        case nothing
        /// The rest ran out: the block pushes up.
        case restOver
        /// "Start now".
        case startedEarly
        /// Undo took the set back: its number returns to the block.
        case undo
    }
}

/// A set that was just saved.
struct PrintedSet: Equatable, Identifiable {
    enum Weight: Equatable {
        case normal, lastOfExercise, best
        /// Seconds the colour stands over the screen.
        var hold: Double {
            switch self {
            case .normal: 0.07
            case .lastOfExercise: 0.24
            case .best: 0.52
            }
        }
        /// Seconds from the tap until the number is printed and the clock runs: now the question may come.
        var settles: TimeInterval { PrintMotion.rise + hold + PrintMotion.flight + 0.02 }
    }

    let id: UUID
    /// The number as it is now. Correcting it is no new set and prints nothing.
    var number: Int
    /// Below the number: "reps", or "New best"; `nil` while the question stands there. Changing it fades.
    var caption: String?
    var isStrongCaption = false
    var weight: Weight = .normal
    /// `false` when the set was saved earlier and its rest comes back (Undo, opening the app): no print.
    var isNew = true
}

/// What is written on the block, and what VoiceOver says.
struct PrintWords {
    /// Under the number: "reps".
    var unit: (Int) -> String
    /// "Done".
    var action: String
    /// VoiceOver: what a double tap on the dial does, and for what: "Done, set 2, 42.5 kilograms".
    var dial: String
    /// VoiceOver: a number with its unit.
    var spokenNumber: (Int) -> String
    /// VoiceOver: the printed number: "Reps you did, set 2".
    var printed: String
    /// VoiceOver: the clock: "Rest".
    var rest: String
    var spokenTime: (TimeInterval) -> String
    /// VoiceOver: the printed number with what belongs to it: "10 reps, new best"; `nil`: as ``spokenNumber``.
    var spokenPrinted: ((Int) -> String)?
    /// VoiceOver: what a double tap on the clock does: "Change the rest".
    var changeRest: String?
    /// VoiceOver: an action of the clock: "Start now".
    var startNow: String?
}

/// How the line under the clock is to be drawn. It is there three times: in each of the two colours of the block, cut where
/// they meet, and once on top, clear, for a finger and for VoiceOver.
struct PrintLineStyle: Equatable {
    /// `.clear` for the one that is touched.
    let color: Color
    let isTouchable: Bool

    static let touchable = PrintLineStyle(color: .clear, isTouchable: true)
}

/// How the clock stands on the block.
enum PrintClockStyle: Equatable {
    case large
    /// At the top, with room below for the rest window.
    case small
}

extension PrintGeometry {
    /// For a reader that respects the safe area.
    /// - Parameter textSize: From xLarge on the rest gets the places for large words.
    @MainActor
    init(_ proxy: GeometryProxy, textSize: DynamicTypeSize = .large) {
        let insets = proxy.safeAreaInsets
        self.init(
            width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom, top: insets.top, bottom: insets.bottom,
            isLargeText: textSize >= .xLarge
        )
    }

    /// The band behind the lower half of a printed number, a little wider than its digits.
    func highlighter(unitWidth: Double) -> CGRect {
        let row = DialRow(width: width, size: printedSize, sideSize: printedSideSize, inset: Self.printedInset)
        let size = row.middleSize(unitWidth: unitWidth), band = (unitWidth + 0.14) * size
        let top = printedRow + 0.05 * size
        // The question begins close below the digits.
        let end = min(top + 0.36 * size, questionTop - 1)
        return CGRect(x: (width - band) / 2, y: top, width: band, height: end - top)
    }
}

/// The block of colour that is the button, the print and the clock (version A of the workout screen).
///
/// It lies over the whole screen, on top of the page, and takes touches only where it has something to touch. The screen
/// tells it where the workout stands; the block does the motion, and the same number exists twice at the same place, one
/// inside the colour and clipped by it, one on the page below. That alone makes the print.
///
/// ```swift
/// GeometryReader { proxy in
///     let geometry = PrintGeometry(proxy)
///     ZStack(alignment: .topLeading) {
///         page                                              // name, person, Undo, "Start now": places in geometry
///         PrintBlock(geometry, phase: phase, value: $reps, planned: 10, words: words, now: services.now) { number in
///             save(number)                                  // then phase = .resting(…)
///         } onCorrect: { number in
///             correct(number)
///         } onNumber: { changeSet() } onClock: { changeRest() } standing: {
///             WeightLine()                                  // stands on the block and moves with it
///         } line: { style in
///             BlockLine(style)                              // under the clock, in the colour it is told
///         }
///     }
/// }
/// ```
///
/// The time of the rest comes from its two dates and `now`. The block does not end a rest and makes no sound at its end:
/// that is the rest timer's.
struct PrintBlock<Standing: View>: View {
    private let geometry: PrintGeometry
    private let phase: PrintPhase
    @Binding private var value: Int
    private let planned: Int
    private let range: ClosedRange<Int>
    private let words: PrintWords
    private let landing: NumberPlace?
    private let clockStyle: PrintClockStyle
    private let isStill: Bool
    private let now: () -> Date
    private let onCommit: (Int) -> Void
    private let onCorrect: (Int) -> Void
    private let onNumber: () -> Void
    private let onClock: () -> Void
    private let onClockStep: ((Int) -> Void)?
    private let onStartNow: (() -> Void)?
    private let onTouch: (Bool) -> Void
    private let standing: Standing
    private let line: ((PrintLineStyle) -> AnyView)?

    @Environment(\.workoutColors) private var workoutColors
    @Environment(\.layoutDirection) private var readingDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SharedSettings.self) private var settings: SharedSettings?

    @State private var motion: PrintMotion?
    /// The set whose number flies, also after it has left the phase.
    @State private var number = 0
    /// The rest that just ended: its time is still to be seen for a moment.
    @State private var goneRest: RestSpan?
    /// Where the number was when it was tapped.
    @State private var origin: DialRow.Part = .middle
    @State private var isPressed = false
    /// The number in the middle while the dial moves: the word below follows it.
    @State private var passing: Int?
    /// What a finger is on.
    @State private var fingers: Set<Finger> = []
    @State private var clockGuard = TapGuard()
    @State private var dialGuard = TapGuard()

    private enum Finger { case dial, printed, clock }

    /// - Parameters:
    ///   - geometry: The places of the screen, `PrintGeometry(proxy)` from a `GeometryReader` that respects the safe area. The
    ///     block is as large as that area and draws beyond it.
    ///   - value: The number in the middle of the dial. The screen sets it to the plan for every new set.
    ///   - landing: Where the printed number goes when the rest is over, its place in the line of finished sets; `nil` lets it fade.
    ///   - clockStyle: ``PrintClockStyle/small`` while the rest window is open.
    ///   - isStill: The phase that comes with it is there at once, without motion: behind a sheet, after another exercise was
    ///     opened, when the app comes back.
    ///   - now: The clock of the app (`services.now`).
    ///   - onCommit: The set is done with this number.
    ///   - onCorrect: The printed number was changed in the rest.
    ///   - onNumber: The printed number was tapped.
    ///   - onClock: The clock was tapped, or held for a moment.
    ///   - onStartNow: The action "Start now" of the clock, for VoiceOver; `nil` when there is none.
    ///   - onTouch: `true` while a finger is on a dial or on the clock. For a dial it ends when the finger has left and the row
    ///     stands: then the number is stored, and the end of the rest may change the picture.
    ///   - onClockStep: VoiceOver made the rest longer (1) or shorter (-1); `nil` when it cannot.
    ///   - standing: Stands on the upper edge of the block and moves with it: the line with the weight.
    ///   - line: One line under the large clock in the rest, in the middle of a place 44 high and as wide as the block. It is
    ///     drawn in two colours and touched once (``PrintLineStyle``).
    init<Line: View>(
        _ geometry: PrintGeometry, phase: PrintPhase, value: Binding<Int>, planned: Int, in range: ClosedRange<Int> = 0...100, words: PrintWords, landing: NumberPlace? = nil,
        clockStyle: PrintClockStyle = .large, isStill: Bool = false, now: @escaping () -> Date = { Date() }, onCommit: @escaping (Int) -> Void, onCorrect: @escaping (Int) -> Void,
        onNumber: @escaping () -> Void = {}, onClock: @escaping () -> Void = {}, onStartNow: (() -> Void)? = nil,
        onTouch: @escaping (Bool) -> Void = { _ in }, onClockStep: ((Int) -> Void)? = nil, @ViewBuilder standing: () -> Standing = { EmptyView() },
        @ViewBuilder line: @escaping (PrintLineStyle) -> Line = { _ in EmptyView() }
    ) {
        self.geometry = geometry
        self.phase = phase
        _value = value
        self.planned = planned
        self.range = range
        self.words = words
        self.landing = landing
        self.clockStyle = clockStyle
        self.isStill = isStill
        self.now = now
        self.onCommit = onCommit
        self.onCorrect = onCorrect
        self.onNumber = onNumber
        self.onClock = onClock
        self.onClockStep = onClockStep
        self.onStartNow = onStartNow
        self.onTouch = onTouch
        self.standing = standing()
        self.line = Line.self == EmptyView.self ? nil : { AnyView(line($0)) }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            moving(geometry)
            // It stands still, outside everything that is drawn again and again.
            if isResting {
                clock(geometry)
                if let drawnLine, clockStyle == .large {
                    drawnLine(.touchable)
                        .frame(width: geometry.width, height: PrintGeometry.lineHeight)
                        .offset(y: geometry.lineRow - PrintGeometry.lineHeight / 2)
                }
            }
        }
        .frame(width: geometry.width, height: geometry.height, alignment: .topLeading)
        .offset(y: -geometry.top)
        // For its neighbours it is as large as the safe area.
        .frame(width: geometry.width, height: max(geometry.height - geometry.top - geometry.bottom, 0), alignment: .topLeading)
        .onChange(of: phase) { old, new in begin(from: old, to: new, geometry) }
        // Places are physical: numbers grow to the right, the block is the same in Hebrew.
        .environment(\.layoutDirection, .leftToRight)
        .task(id: motion?.start) { await finish() }
    }

    private func moving(_ geometry: PrintGeometry) -> some View {
        let motion = motion, isMoving = motion != nil
        // While something moves every picture the screen can show, else none: the rest draws only its colour and its clock.
        return TimelineView(.animation(paused: !isMoving)) { context in
            let frame = motion?.frame(at: context.date) ?? PrintMotion(.still(scene(of: phase)), start: context.date, geometry: geometry).frame(after: 0)
            PrintScene(
                frame: frame, geometry: geometry, colors: PrintColors(workoutColors), number: shownNumber,
                caption: printedSet?.caption, isStrongCaption: printedSet?.isStrongCaption ?? false, rest: rest ?? (isMoving ? goneRest : nil), now: now, clockStyle: clockStyle,
                unit: words.unit(passing ?? value), action: words.action, isPressed: isPressed && !reduceMotion,
                standing: standing.environment(\.layoutDirection, readingDirection), line: drawnLine
            ) {
                // What is not to be seen is not there, for a finger and for VoiceOver alike.
                if isLifting || isMoving { dial(geometry) }
            } printed: {
                if isResting || frame.printed > 0 { printedDial(geometry, frame) }
            }
        }
    }

    /// The line under the clock as it is drawn: it reads in the direction of the language.
    private var drawnLine: ((PrintLineStyle) -> AnyView)? {
        guard let line else { return nil }
        let direction = readingDirection
        return { AnyView(line($0).environment(\.layoutDirection, direction)) }
    }

    // MARK: What can be touched

    private func dial(_ geometry: PrintGeometry) -> some View {
        let colors = PrintColors(workoutColors)
        return Dial(
            words.dial, value: $value, planned: planned, in: range,
            look: .init(middle: colors.onLift, size: geometry.dialSize, sideSize: geometry.dialSideSize),
            row: geometry.dialRow - geometry.edge, spokenValue: words.spokenNumber, onPress: { isPressed = $0 },
            onTouch: { touch(.dial, $0) }, onPass: { passing = $0 },
            onCommit: { number in
                guard dialGuard.admits(at: Uptime.now) else {
                    #if DEBUG
                    DialTrace.shared.note("asleep")
                    #endif
                    return
                }
                // Taps can already wait in line while the screen still shows the dial: one set is one tap.
                dialGuard.close(at: Uptime.now, for: TapGuard.clock)
                origin = number < value ? .less : number > value ? .more : .middle
                onCommit(number)
            }
        )
        .accessibilityIdentifier("workout.main")
        // Read after what stands on the page: name, Undo, weight.
        .accessibilitySortPriority(30)
        .allowsHitTesting(isLifting)
        .accessibilityHidden(!isLifting)
    }

    private func printedDial(_ geometry: PrintGeometry, _ frame: PrintFrame) -> some View {
        Dial(
            words.printed, value: Binding { shownNumber } set: { if $0 != shownNumber { onCorrect($0) } }, planned: planned,
            // A stored number that is larger than the range stays where it is.
            in: range.lowerBound...max(range.upperBound, shownNumber),
            look: .init(middle: PrintColors(workoutColors).printed, side: Theme.ink, size: geometry.printedSize, sideSize: geometry.printedSideSize, inset: PrintGeometry.printedInset),
            row: geometry.printedRow - geometry.printedDialTop, neighborTap: .rolls, middleOpacity: frame.number == nil ? 1 : 0,
            sideOpacity: frame.printed, spokenValue: words.spokenPrinted ?? words.spokenNumber, onTouch: { touch(.printed, $0) },
            onCommit: { _ in onNumber() }
        )
        .accessibilityIdentifier("workout.number")
        // First the number that was printed, then the question about it.
        .accessibilitySortPriority(85)
        .allowsHitTesting(isResting && frame.printed > 0.3)
        .accessibilityHidden(!isResting)
    }

    private func clock(_ geometry: PrintGeometry) -> some View {
        // In the rest window its two buttons stand beside the small clock.
        let isSmall = clockStyle == .small, side: CGFloat = isSmall ? 90 : 16
        let top = isSmall ? geometry.smallClockRow - 36 : geometry.edge + 24
        return PrintClockButton(
            rest: rest, words: words, now: now, onStep: onClockStep, onStartNow: onStartNow, onTouch: { touch(.clock, $0) }
        ) {
            if clockGuard.admits(at: Uptime.now) { onClock() }
        }
        .accessibilitySortPriority(20)
        .frame(width: geometry.width - 2 * side, height: isSmall ? 72 : geometry.chevronRow + 22 - top)
        .offset(x: side, y: top)
    }

    private func touch(_ finger: Finger, _ isDown: Bool) {
        let was = !fingers.isEmpty
        if isDown { fingers.insert(finger) } else { fingers.remove(finger) }
        if fingers.isEmpty == was { onTouch(isDown) }
    }

    // MARK: The phase

    private var printedSet: PrintedSet? {
        switch phase {
        case .lifting: nil
        case .resting(let set, _), .full(let set): set
        }
    }

    private var rest: RestSpan? {
        if case .resting(_, let rest) = phase { rest } else { nil }
    }

    private var shownNumber: Int { printedSet?.number ?? number }
    private var isLifting: Bool { scene(of: phase) == .lifting }
    private var isResting: Bool { scene(of: phase) == .resting }

    private func scene(of phase: PrintPhase) -> PrintMotion.Scene {
        switch phase {
        case .lifting: .lifting
        case .resting: .resting
        case .full: .full
        }
    }

    private func begin(from old: PrintPhase, to new: PrintPhase, _ geometry: PrintGeometry) {
        let was = scene(of: old), next = scene(of: new), date = Date()
        // The same scene with other numbers (a correction, a longer rest) moves nothing. Another set does.
        var set: PrintedSet?
        switch (old, new) {
        case (.resting(let one, _), .resting(let two, _)) where one.id == two.id, (.full(let one), .full(let two)) where one.id == two.id: return
        case (.lifting, .lifting): return
        case (_, .resting(let saved, _)), (_, .full(let saved)): set = saved
        case (.resting(let gone, _), .lifting), (.full(let gone), .lifting): number = gone.number
        }
        if let set { number = set.number }
        if case .resting(_, let rest) = old { goneRest = rest }
        isPressed = false
        let unit = NumberFace.width(of: String(number))
        let isPrint = set?.isNew ?? false
        if isPrint { clockGuard.close(at: Uptime.now, for: TapGuard.clock) }
        if case .lifting(let arrival) = new {
            dialGuard.close(at: Uptime.now, for: arrival == .restOver ? TapGuard.restOver : TapGuard.change)
        }
        guard !isStill else {
            motion = nil
            return
        }
        guard !reduceMotion else {
            var still = PrintMotion(.still(was), start: date, geometry: geometry).frame(after: 0)
            still.level = still.level ?? goneRest?.passed(at: now()) ?? 0
            motion = PrintMotion(.fade(from: was, to: next), start: date, geometry: geometry, unitWidth: unit, from: still)
            if isPrint { hit() }
            return
        }

        // Another motion may still run: the new one begins where that one is, and as fast.
        var current = motion?.frame(at: date) ?? PrintMotion(.still(was), start: date, geometry: geometry).frame(after: 0)
        current.level = current.level ?? goneRest?.passed(at: now()) ?? 0
        let speed = motion.map { (current.edge - $0.frame(at: date.addingTimeInterval(-0.008)).edge) / 0.008 } ?? 0
        motion = PrintMotion(kind(to: new, set, geometry, unit), start: date, geometry: geometry, unitWidth: unit, from: current, edgeSpeed: speed)
        guard isPrint else { return }
        let id = set?.id
        Task {
            try? await Task.sleep(for: .seconds(PrintMotion.rise))
            // Undo may have been faster than the colour.
            if printedSet?.id == id { hit() }
        }
    }

    private func kind(to new: PrintPhase, _ set: PrintedSet?, _ geometry: PrintGeometry, _ unit: Double) -> PrintMotion.Kind {
        let row = DialRow(width: geometry.width, size: geometry.dialSize, sideSize: geometry.dialSideSize)
        switch new {
        case .lifting(let arrival):
            let back = NumberPlace(x: geometry.width / 2, y: geometry.dialRow, size: row.middleSize(unitWidth: unit))
            switch arrival {
            case .nothing: return .lift(push: 0, bounce: 0.8, number: landing, goesBack: false)
            case .restOver: return .lift(push: 1_500, bounce: 0.5, number: landing, goesBack: false)
            case .startedEarly: return .lift(push: 700, bounce: 0.5, number: landing, goesBack: false)
            case .undo: return .lift(push: 0, bounce: 0.8, number: back, goesBack: true)
            }
        case .resting, .full:
            guard let set, set.isNew else { return scene(of: new) == .full ? .still(.full) : .rest }
            let distance = origin == .less ? -1.0 : origin == .more ? 1 : 0
            let place = NumberPlace(x: row.x(distance: distance), y: geometry.dialRow, size: row.size(distance: distance, unitWidth: unit))
            return .print(from: place, hold: set.weight.hold, to: scene(of: new))
        }
    }

    private func finish() async {
        guard let current = motion else { return }
        try? await Task.sleep(for: .seconds(max(0, current.duration - Date().timeIntervalSince(current.start)) + 0.02))
        if !Task.isCancelled { motion = nil }
    }

    /// The colour meets the top of the screen, and the number is printed.
    private func hit() {
        guard settings?.hapticsOn ?? true else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        Task {
            try? await Task.sleep(for: .milliseconds(170))
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.7)
        }
    }
}

/// One picture of the block, from numbers alone: what the app shows, and what the gallery shows as a strip of pictures.
struct PrintScene<Standing: View, OnBlock: View, Printed: View>: View {
    let frame: PrintFrame
    let geometry: PrintGeometry
    let colors: PrintColors
    let number: Int
    let caption: String?
    let isStrongCaption: Bool
    let rest: RestSpan?
    /// The clock of the app. While a rest runs it is asked ten times a second.
    let now: () -> Date
    var clockStyle = PrintClockStyle.large
    let unit: String
    let action: String
    let isPressed: Bool
    let standing: Standing
    /// The line under the clock.
    var line: ((PrintLineStyle) -> AnyView)?
    @ViewBuilder let dial: OnBlock
    @ViewBuilder let printed: Printed

    @ScaledMetric(relativeTo: .title2) var textScale: CGFloat = 1

    /// The words are large already: with the largest text they grow by a third, which is what the smallest block has room for.
    private var scale: CGFloat { min(max(textScale, 0.9), 1.33) }
    private var width: CGFloat { geometry.width }
    private var height: CGFloat { geometry.height }

    var body: some View {
        ZStack(alignment: .topLeading) {
            page
            ZStack(alignment: .topLeading) {
                standing
                    .frame(width: width, height: geometry.edge, alignment: .bottom)
                    .offset(y: frame.standing)
                block
            }
            .animation(.spring(duration: 0.12, bounce: 0)) { $0.offset(y: isPressed ? 6 : 0) }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }

    // MARK: On the page

    private var page: some View {
        ZStack(alignment: .topLeading) {
            highlighter
            flyingNumber(colors.printed).opacity(frame.numberOnPage)
            if frame.printed > 0 {
                ZStack {
                    if let caption {
                        text(caption, size: 20, weight: isStrongCaption ? .semibold : .regular, at: geometry.captionRow)
                            .foregroundStyle(isStrongCaption ? colors.word : Theme.sub)
                            .id(caption)
                            // First out, then in.
                            .transition(.asymmetric(
                                insertion: .opacity.animation(.easeOut(duration: 0.08).delay(0.07)), removal: .opacity.animation(.easeOut(duration: 0.07))
                            ))
                    }
                }
                .animation(.easeOut(duration: 0.15), value: caption)
                .opacity(frame.printed)
            }
            printed
                .frame(width: width, height: geometry.printedDialBottom - geometry.printedDialTop)
                .offset(y: geometry.printedDialTop)
                .opacity(frame.printed > 0 ? 1 : 0)
        }
    }

    /// A band behind the lower half of the printed number, where the palette has one: yellow alone cannot be read on white.
    private var highlighter: some View {
        let place = geometry.highlighter(unitWidth: NumberFace.width(of: String(number)))
        return RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(colors.mark)
            .frame(width: place.width, height: place.height)
            .offset(x: place.minX, y: place.minY)
            .opacity(frame.printed)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func flyingNumber(_ color: Color) -> some View {
        if let place = frame.number {
            let text = String(number), drawn = geometry.hitSize(unitWidth: NumberFace.width(of: text))
            NumberShape(outline: NumberFace.path(text, size: drawn))
                .fill(color)
                .frame(width: 1, height: 1)
                .scaleEffect(place.size / drawn)
                .offset(x: place.x - 0.5, y: place.y - 0.5)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private func text(_ text: String, size: CGFloat, weight: Font.Weight, at middle: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: size * scale, weight: weight, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .frame(width: width, height: 44)
            .offset(y: middle - 22)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    // MARK: The block

    private var block: some View {
        let edge = frame.edge
        return ZStack(alignment: .topLeading) {
            RestColors(frame: frame, geometry: geometry, colors: colors, rest: rest, now: now, clockStyle: clockStyle, line: line)
            // What stands still on the screen while the colour moves.
            ZStack(alignment: .topLeading) {
                words
                dial
                    .frame(width: width, height: height - geometry.edge)
                    .offset(y: geometry.edge + frame.dialShift)
                    .opacity(frame.dial)
                flyingNumber(colors.onLift).opacity(frame.numberInside)
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .offset(y: -edge)
        }
        .frame(width: width, height: height + PrintGeometry.below, alignment: .topLeading)
        .clipped()
        .offset(y: edge)
    }

    private var words: some View {
        ZStack(alignment: .topLeading) {
            text(unit, size: 24, weight: .regular, at: geometry.unitRow)
            text(action, size: 30, weight: .semibold, at: geometry.actionRow)
        }
        .foregroundStyle(colors.onLift)
        .offset(y: frame.dialShift)
        .opacity(frame.dial)
    }
}

/// The two colours of the block and the clock in them. All of it is drawing: it is hidden from VoiceOver, so that what
/// changes ten times a second changes nothing there.
private struct RestColors: View {
    let frame: PrintFrame
    let geometry: PrintGeometry
    let colors: PrintColors
    let rest: RestSpan?
    let now: () -> Date
    let clockStyle: PrintClockStyle
    let line: ((PrintLineStyle) -> AnyView)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var width: CGFloat { geometry.width }
    private var height: CGFloat { geometry.height }

    var body: some View {
        // A frame with a level of its own needs no clock to know it.
        TimelineView(.animation(minimumInterval: interval, paused: rest == nil)) { _ in
            picture(at: now())
        }
        .frame(width: width, height: height + PrintGeometry.below, alignment: .topLeading)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// So often that the colour rises by one pixel: in a rest of two minutes ten times a second, in a short one more often.
    private var interval: Double {
        guard let rest, geometry.height > geometry.edge else { return 0.1 }
        let pixels = 3 * (geometry.height - geometry.edge)
        return min(0.1, max(rest.end.timeIntervalSince(rest.start) / pixels, 1.0 / 60))
    }

    private func picture(at now: Date) -> some View {
        let edge = frame.edge, text = rest?.clock(at: now) ?? "0:00"
        // Where the bright colour begins, from the upper edge of the block.
        let level = (height - edge) * (1 - (frame.level ?? rest?.passed(at: now) ?? 1))
        return ZStack(alignment: .topLeading) {
            colors.deep
            clock(text, colors.onDeep).offset(y: -edge)
            // The bright colour rises in the deep one, and each digit changes its colour exactly at the edge.
            ZStack(alignment: .topLeading) {
                colors.full(dial: frame.dial)
                clock(text, colors.onBright).offset(y: -edge - level)
            }
            .frame(width: width, height: height + PrintGeometry.below, alignment: .topLeading)
            .clipped()
            .offset(y: level)
            colors.full(dial: frame.dial).opacity(frame.flash)
        }
    }

    private func clock(_ text: String, _ color: Color) -> some View {
        let isSmall = clockStyle == .small
        // Large digits never shrink by themselves: the size comes from their width.
        let size = min(geometry.clockSize, (width - 34) / NumberFace.width(of: text, spacing: .even))
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                NumberShape(outline: NumberFace.path(text, size: size, spacing: .even))
                    .fill(color)
                    .frame(width: 1, height: 1)
                    .scaleEffect(isSmall ? geometry.smallClockScale : 1)
                    .offset(x: width / 2 - 0.5, y: (isSmall ? geometry.smallClockRow : geometry.clockRow) - 0.5)
            }
            // Without motion the one fades out and the other in.
            .id(reduceMotion ? clockStyle : .large)
            .transition(.opacity)
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color.opacity(0.55))
                .frame(width: width, height: 20)
                .offset(y: geometry.chevronRow - 10)
                .opacity(isSmall ? 0 : 1)
            if let line {
                line(PrintLineStyle(color: color, isTouchable: false))
                    .frame(width: width, height: PrintGeometry.lineHeight)
                    .offset(y: geometry.lineRow - PrintGeometry.lineHeight / 2)
                    .opacity(isSmall ? 0 : 1)
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .timingCurve(0.2, 0.95, 0.25, 1, duration: 0.3), value: clockStyle)
        .opacity(frame.clock)
    }
}

/// What a finger and VoiceOver find where the clock is drawn. Its value changes once a second and not more often.
private struct PrintClockButton: View {
    let rest: RestSpan?
    let words: PrintWords
    let now: () -> Date
    let onStep: ((Int) -> Void)?
    let onStartNow: (() -> Void)?
    let onTouch: (Bool) -> Void
    let action: () -> Void

    /// Whole seconds that are left.
    @State private var left: TimeInterval = 0
    /// The finger was held, which did it already: lifting it is no second tap.
    @State private var wasHeld = false

    /// Seconds after which a finger that stays counts.
    private static let hold = 0.38

    var body: some View {
        Button {
            if !wasHeld { action() }
        } label: {
            Color.clear.contentShape(.rect)
        }
        .buttonStyle(PrintPressStyle { isDown in
            if isDown { wasHeld = false }
            onTouch(isDown)
        })
        .simultaneousGesture(LongPressGesture(minimumDuration: Self.hold).onEnded { _ in
            wasHeld = true
            action()
        })
        .accessibilityLabel(Text(verbatim: words.rest))
        .accessibilityValue(Text(verbatim: rest == nil ? "" : words.spokenTime(left)))
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityAction {
            wasHeld = false
            action()
        }
        .modifier(PrintClockActions(words: words, onStep: onStep, onStartNow: onStartNow, onChange: action))
        .accessibilityIdentifier("workout.rest")
        .onChange(of: rest, initial: true) { _, rest in left = rest?.remaining(at: now()).rounded(.up) ?? 0 }
        .onDisappear { onTouch(false) }
        .task(id: rest) {
            guard let rest else { return }
            while !Task.isCancelled {
                let remaining = rest.remaining(at: now())
                left = remaining.rounded(.up)
                guard remaining > 0 else { return }
                // Until the next whole second.
                try? await Task.sleep(for: .seconds(remaining - remaining.rounded(.up) + 1.01))
            }
        }
    }
}

/// What VoiceOver can do with the clock besides the double tap.
private struct PrintClockActions: ViewModifier {
    let words: PrintWords
    let onStep: ((Int) -> Void)?
    let onStartNow: (() -> Void)?
    let onChange: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        let named = content.accessibilityActions {
            if let startNow = words.startNow, let onStartNow { Button(action: onStartNow) { Text(verbatim: startNow) } }
            if let changeRest = words.changeRest { Button(action: onChange) { Text(verbatim: changeRest) } }
        }
        if let onStep {
            named.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onStep(1)
                case .decrement: onStep(-1)
                @unknown default: break
                }
            }
        } else {
            named
        }
    }
}

/// Draws nothing when pressed; it only tells that a finger is down.
private struct PrintPressStyle: ButtonStyle {
    let onPress: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { _, isPressed in onPress(isPressed) }
    }
}
