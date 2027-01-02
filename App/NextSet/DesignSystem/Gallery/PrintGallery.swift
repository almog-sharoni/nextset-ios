#if DEBUG
import LiftCore
import SwiftUI

/// The ``Dial`` and the ``PrintBlock`` in the design gallery: `-uiTestingDesign print`, `dials` or `moments`. Everything is
/// an invented example.
///
/// More launch arguments: `-uiTestingColor red|blue|yellow|green`, `-uiTestingRest <seconds>`, `-uiTestingPhone 375x667`,
/// `-uiTestingPlanned <number>`, `-uiTestingStalls <seconds>` (the main thread stands
/// still for so long, again and again, as on a busy phone; on every screen).
enum PrintGallery {
    static func argument(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    static var colors: WorkoutColors {
        switch argument("-uiTestingColor") {
        case "blue": .blue
        case "yellow": .yellow
        case "green": .green
        default: .red
        }
    }

    /// `-uiTestingStalls`: everything that a finger does in that time waits in line and arrives at once.
    @MainActor private static var isBurning = false
    @MainActor
    static func stallIfAsked() {
        guard LaunchEnvironment.isUITesting, let seconds = argument("-uiTestingStalls").flatMap({ Double($0) }) else { return }
        if argument("-uiTestingBurn") != nil, !isBurning {
            isBurning = true
            for _ in 0..<6 { Thread { var x = 1.0; while true { x = (x * 1.0000001).squareRoot() + 1 } }.start() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            usleep(UInt32(seconds * 1_000_000))
            stallIfAsked()
        }
    }

    static var planned: Int { argument("-uiTestingPlanned").flatMap { Int($0) } ?? 10 }

    /// Words that the app does not have yet.
    static func words(_ english: String, _ hebrew: String) -> String { AppLanguage.code == "he" ? hebrew : english }

    static var block: PrintWords {
        .init(
            unit: { _ in String(localized: "reps", bundle: .appLanguage) }, action: String(localized: "Done", bundle: .appLanguage),
            dial: String(localized: "Done", bundle: .appLanguage),
            spokenNumber: { "\($0) " + String(localized: "reps", bundle: .appLanguage) },
            printed: String(localized: "Repetitions", bundle: .appLanguage), rest: String(localized: "Rest", bundle: .appLanguage),
            spokenTime: { DurationText.spokenCountdown($0) }, changeRest: WorkoutText.changeRest(), startNow: WorkoutText.startNow()
        )
    }
}

/// A workout of one exercise that never ends, to try the block with a finger.
struct PrintPage: View {
    private struct Saved: Equatable {
        let id: UUID
        var number: Int
        var rest: RestSpan
    }

    @State private var sets: [Saved] = []
    @State private var phase = PrintPhase.lifting()
    @State private var value = PrintGallery.planned
    @State private var calls = "–"
    /// The workout will have its rest window there.
    @State private var isWindowOpen = false
    @State private var isTouched = false
    /// The rest ran out while a finger was down.
    @State private var isOver = false
    private let hasLine = ProcessInfo.processInfo.arguments.contains("-uiTestingLine")

    private let planned = PrintGallery.planned
    private let colors = PrintGallery.colors
    private let restLength = PrintGallery.argument("-uiTestingRest").flatMap { TimeInterval($0) } ?? 150

    @Environment(\.layoutDirection) private var layoutDirection

    private var isResting: Bool { if case .resting = phase { true } else { false } }

    var body: some View {
        GeometryReader { proxy in
            let geometry = PrintGeometry(proxy)
            ZStack(alignment: .topLeading) {
                page(geometry).offset(y: -geometry.top)
                PrintBlock(
                    geometry, phase: phase, value: $value, planned: planned, words: PrintGallery.block, landing: place(of: sets.count - 1, geometry),
                    clockStyle: isWindowOpen ? .small : .large,
                    onCommit: save, onCorrect: correct, onNumber: { calls = "number" },
                    onClock: {
                        calls = "clock"
                        isWindowOpen.toggle()
                    },
                    onStartNow: { end(.startedEarly) },
                    onTouch: { isDown in
                        isTouched = isDown
                        if !isDown, isOver { end(.restOver) }
                    },
                    onClockStep: { calls = $0 > 0 ? "longer" : "shorter" }
                ) {
                    weightLine(geometry)
                } line: { style in
                    if hasLine { line(style) }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .workoutColors(colors)
        .phoneSizeForTests()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.page.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            // What a test reads: it takes no room.
            VStack {
                Text(verbatim: "print").accessibilityIdentifier("design.page")
                Text(verbatim: state).accessibilityIdentifier("design.print")
            }
            .font(.system(size: 4))
            .foregroundStyle(Theme.page)
            .allowsHitTesting(false)
        }
    }

    /// As the workout has it: words, and a part of them that does something.
    private func line(_ style: PrintLineStyle) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: WorkoutText.didItEarlier())
            Button { calls = "line" } label: {
                Text(verbatim: WorkoutText.minutesAgo(2)).fontWeight(.semibold).frame(height: PrintGeometry.lineHeight).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(style.isTouchable ? "print.line" : "")
        }
        .font(.system(size: 16, design: .rounded))
        .foregroundStyle(style.color)
    }

    private var state: String {
        "phase=\(isResting ? "rest" : "lift") value=\(value) sets=\(sets.map { String($0.number) }.joined(separator: ",")) calls=\(calls) touched=\(isTouched) dial=\(DialTrace.shared.steps.joined(separator: ","))"
    }

    private func page(_ geometry: PrintGeometry) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: geometry.width, height: geometry.height)
            HStack {
                Text(verbatim: "Chest Press Machine").typeStyle(.heading).lineLimit(1)
                Spacer()
                if !sets.isEmpty {
                    Button(action: undo) { Text("Undo").typeStyle(.link).foregroundStyle(Theme.sub).frame(minHeight: 44).contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("print.undo")
                }
            }
            .padding(.horizontal, 24)
            .frame(width: geometry.width, height: 44)
            .offset(y: geometry.nameTop - 8)
            if isResting {
                Button { end(.startedEarly) } label: {
                    Text(verbatim: PrintGallery.words("Start now", "להתחיל עכשיו"))
                        .typeStyle(.button)
                        .padding(.horizontal, 26)
                        .frame(height: geometry.startHeight)
                        .background(Theme.soft, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("print.start")
                .frame(width: geometry.width)
                .offset(y: geometry.startTop)
                .transition(.opacity.animation(.easeOut(duration: 0.2).delay(0.45)))
            }
        }
    }

    private func weightLine(_ geometry: PrintGeometry) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: LTR.measure("42.5", unit: String(localized: "kg", bundle: .appLanguage)))
                .font(.system(size: 50, design: .rounded))
            Spacer()
        }
        .padding(.horizontal, 24)
        .overlay {
            // The finished sets, where the printed number goes. The one that is printed large is a dash.
            ZStack {
                ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                    let place = place(of: index, geometry)
                    Group {
                        if isResting, index == sets.count - 1 {
                            Capsule().fill(colors.plate).frame(width: 17, height: 5)
                        } else {
                            NumberShape(outline: NumberFace.path(String(set.number), size: place.size)).fill(colors.text).frame(width: 20, height: 20)
                        }
                    }
                    .position(x: place.x, y: 30)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(height: 60)
        .padding(.bottom, 19)
        .foregroundStyle(Theme.ink)
    }

    /// Places are physical: the line begins on the side where the weight does not stand.
    private func place(of index: Int, _ geometry: PrintGeometry) -> NumberPlace {
        let along = Double(40 + 44 * max(0, min(sets.count, 4) - 1 - index))
        return NumberPlace(x: layoutDirection == .rightToLeft ? along : geometry.width - along, y: geometry.edge - 49, size: 27)
    }

    // MARK: What the screen of the workout will do

    private func save(_ number: Int) {
        let start = Date(), set = Saved(id: UUID(), number: number, rest: RestSpan(start: start, end: start.addingTimeInterval(restLength)))
        sets.append(set)
        phase = .resting(printed(set), rest: set.rest)
        value = planned
        Task {
            try? await Task.sleep(for: .seconds(restLength))
            guard sets.last?.id == set.id, isResting else { return }
            guard isTouched else { return end(.restOver) }
            isOver = true
            calls = "held"
        }
    }

    private func printed(_ set: Saved, isNew: Bool = true) -> PrintedSet {
        let isBest = set.number > planned
        return PrintedSet(
            id: set.id, number: set.number,
            caption: isBest ? PrintGallery.words("New best", "שיא חדש") : String(localized: "reps", bundle: .appLanguage),
            isStrongCaption: isBest, weight: isBest ? .best : .normal, isNew: isNew
        )
    }

    private func correct(_ number: Int) {
        guard isResting, let last = sets.indices.last else { return }
        sets[last].number = number
        phase = .resting(printed(sets[last]), rest: sets[last].rest)
    }

    private func end(_ arrival: PrintPhase.Arrival) {
        isWindowOpen = false
        isOver = false
        phase = .lifting(after: arrival)
    }

    private func undo() {
        guard let last = sets.last else { return }
        isOver = false
        if isResting {
            isWindowOpen = false
            sets.removeLast()
            phase = .lifting(after: .undo)
        } else if last.rest.remaining(at: Date()) > 0 {
            phase = .resting(printed(last, isNew: false), rest: last.rest)
        } else {
            sets.removeLast()
        }
    }
}

/// Dials of every width and colour, to look at the digits.
struct DialsPage: View {
    private static let samples: [(colors: WorkoutColors, number: Int)] = [(.red, 10), (.blue, 88), (.yellow, 99), (.green, 0), (.plain, 100)]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(Self.samples.enumerated()), id: \.offset) { index, sample in
                let colors = PrintColors(sample.colors)
                SampleDial(number: sample.number, look: .init(middle: colors.onLift, size: 176)).background(colors.lift)
                    .accessibilityIdentifier("dials.\(index)")
            }
        }
        .phoneSizeForTests()
    }

    private struct SampleDial: View {
        @State var number: Int
        let look: Dial.Look

        var body: some View {
            Dial("Repetitions", value: $number, planned: 10, look: look) { String($0) } onCommit: { _ in }
        }
    }
}

/// The motion as strips of pictures: the print, the end of a rest, and Undo.
struct MomentsPage: View {
    private static let phone = PrintGeometry(width: 402, height: 874, top: 62, bottom: 34)
    private static let start = Date(timeIntervalSince1970: 1_000)

    private struct Moment: Identifiable {
        let id: Int
        let name: String
        let motion: PrintMotion
        let time: Double
    }

    private static let moments: [Moment] = {
        let unit = NumberFace.width(of: "9"), row = DialRow(width: phone.width, size: phone.dialSize, sideSize: phone.dialSideSize)
        let side = NumberPlace(x: row.x(distance: -1), y: phone.dialRow, size: row.neighborSize(unitWidth: unit))
        let middle = NumberPlace(x: phone.width / 2, y: phone.dialRow, size: row.middleSize(unitWidth: unit))
        var resting = PrintMotion(.still(.resting), start: start, geometry: phone).frame(after: 0)
        resting.level = 1
        let print = PrintMotion(.print(from: side, hold: 0.07, to: .resting), start: start, geometry: phone, unitWidth: unit)
        let over = PrintMotion(
            .lift(push: 1_500, bounce: 0.5, number: NumberPlace(x: 362, y: phone.edge - 49, size: 27), goesBack: false), start: start,
            geometry: phone, unitWidth: unit, from: resting
        )
        resting.level = 0.3
        let undo = PrintMotion(.lift(push: 0, bounce: 0.8, number: middle, goesBack: true), start: start, geometry: phone, unitWidth: unit, from: print.frame(after: 0.3))
        let strips: [(String, PrintMotion, [Double])] = [
            ("print", print, [0, 0.06, 0.1, 0.17, 0.3, 0.34, 0.38, 0.44, 0.5, 0.6, 0.7, 1.3]), ("over", over, [0, 0.05, 0.12, 0.25]), ("undo", undo, [0.03, 0.1, 0.2, 0.4]),
        ]
        return strips.flatMap { name, motion, times in times.map { (name, motion, $0) } }.enumerated().map {
            Moment(id: $0.offset, name: $0.element.0, motion: $0.element.1, time: $0.element.2)
        }
    }()

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(76), spacing: 3), count: 5), spacing: 3) {
            ForEach(Self.moments) { moment in
                picture(moment)
                    .frame(width: Self.phone.width, height: Self.phone.height)
                    .background(Theme.page)
                    .scaleEffect(0.185)
                    .frame(width: 76, height: 162)
                    .clipped()
                    .overlay(alignment: .topLeading) { Text(verbatim: "\(moment.name) \(moment.time)").font(.system(size: 8)).foregroundStyle(Theme.sub) }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }

    private func picture(_ moment: Moment) -> some View {
        let frame = moment.motion.frame(after: moment.time), colors = PrintColors(PrintGallery.colors), phone = Self.phone
        // The rest began with the tap.
        let rest = moment.name != "over" ? RestSpan(start: Self.start, end: Self.start.addingTimeInterval(150)) : nil
        return PrintScene(
            frame: frame, geometry: phone, colors: colors, number: 9, caption: "reps", isStrongCaption: false, rest: rest,
            now: { Self.start.addingTimeInterval(moment.time) }, unit: "reps", action: "Done", isPressed: false,
            standing: Text(verbatim: "42.5 kg").font(.system(size: 50, design: .rounded)).foregroundStyle(Theme.ink).padding(.bottom, 19)
        ) {
            Dial("", value: .constant(10), planned: 10, look: .init(middle: colors.onLift), row: phone.dialRow - phone.edge) { "\($0)" } onCommit: { _ in }
        } printed: {
            Dial(
                "", value: .constant(9), planned: 10, look: .init(middle: colors.printed, side: Theme.ink, size: phone.printedSize, sideSize: phone.printedSideSize, inset: PrintGeometry.printedInset),
                row: phone.printedRow - phone.printedDialTop, middleOpacity: frame.number == nil ? 1 : 0, sideOpacity: frame.printed
            ) { "\($0)" } onCommit: { _ in }
        }
    }
}
#endif
