#if DEBUG
import BodyKit
import LiftCore
import LiftData
import MotionKit
import SwiftUI
import UIKit

/// The trial of the 3D body on a real phone, debug builds only: a page in Settings, and the switch that shows the body in the
/// workout. Kept with the settings of the app, so it survives a restart. `-body3d` wins over the switch.
enum Body3DTrial {
    static let inWorkouts = "debug.body3D.inWorkouts"
    static let woman = "debug.body3D.woman"

    /// What the workout shows; `nil`: today's person.
    static func options(argument: Body3DOptions?, inWorkouts: Bool, woman: Bool) -> Body3DOptions? {
        if let argument { return argument }
        guard inWorkouts else { return nil }
        var options = Body3DOptions()
        options.person = woman ? .woman : .man
        return options
    }
}

extension View {
    /// The person of the workout below this view is the 3D body when `-body3d` or the switch of the trial says so. The body then
    /// takes the finger; a swipe down on it calls `swipeDown`.
    func workoutBody3D(swipeDown: @escaping @MainActor () -> Void) -> some View {
        modifier(WorkoutBody3D(swipeDown: swipeDown))
    }
}

private struct WorkoutBody3D: ViewModifier {
    let swipeDown: @MainActor () -> Void
    @Environment(AppServices.self) private var services: AppServices?

    func body(content: Content) -> some View {
        content.modifier(Switched(defaults: services?.settings.defaults, swipeDown: swipeDown))
    }

    private struct Switched: ViewModifier {
        let swipeDown: @MainActor () -> Void
        @AppStorage private var inWorkouts: Bool
        @AppStorage private var woman: Bool

        init(defaults: UserDefaults?, swipeDown: @escaping @MainActor () -> Void) {
            self.swipeDown = swipeDown
            _inWorkouts = AppStorage(wrappedValue: false, Body3DTrial.inWorkouts, store: defaults)
            _woman = AppStorage(wrappedValue: false, Body3DTrial.woman, store: defaults)
        }

        func body(content: Content) -> some View {
            let options = Body3DTrial.options(argument: LaunchEnvironment.options.body3D, inWorkouts: inWorkouts, woman: woman)
            return content
                .environment(\.bodyStage, options.map { BodyStage3D(options: $0, swipeDown: swipeDown) })
                .allowsHitTesting(options != nil)
                .zIndex(options != nil ? 1 : 0)
        }
    }
}

/// What the page writes down about the phone, in words.
struct Body3DNotes: Equatable {
    var reading: BodyReading?
    /// The last one while it moved: a pause before the screenshot does not take its number away.
    var moving: BodyReading?
    /// The longest time between two pictures since the page was opened, milliseconds.
    var slowest = 0.0
    /// 0...1; `nil`: the phone does not tell (the simulator).
    var battery, batteryAtStart: Double?
    var heat = ProcessInfo.ThermalState.nominal
    /// Seconds the body has moved on this page.
    var moved = 0

    mutating func take(_ new: BodyReading) {
        reading = new
        if new.wanted > 0 { moving = new }
        slowest = max(slowest, new.slowest)
    }

    struct Line: Identifiable, Equatable { let id: String, title: String, value: String }

    func lines(in language: DisplayLanguage = .app) -> [Line] {
        let bundle = language.bundle
        // The simulator does not know how long the graphics chip took.
        let chip = reading.map(\.chip) ?? 0
        return [
            Line(id: "pictures", title: String(localized: "Pictures a second", bundle: bundle), value: pictures(language)),
            Line(id: "slowest", title: String(localized: "Longest wait for a picture", bundle: bundle), value: slowest > 0 ? LTR.isolate("\(Int(slowest.rounded())) ms") : "–"),
            Line(id: "chip", title: String(localized: "Time to draw a picture", bundle: bundle), value: chip > 0.005 ? LTR.isolate(String(format: "%.1f ms", chip)) : "–"),
            Line(id: "memory", title: String(localized: "Memory in use", bundle: bundle), value: reading.map { LTR.isolate("\(Int($0.app.rounded())) MB") } ?? "–"),
            Line(id: "heat", title: String(localized: "Heat of the phone", bundle: bundle), value: Self.word(heat, language)),
            Line(id: "battery", title: String(localized: "Battery now", bundle: bundle), value: Self.percent(battery)),
            Line(id: "batteryAtStart", title: String(localized: "Battery when this page was opened", bundle: bundle), value: Self.percent(batteryAtStart)),
            Line(id: "minutes", title: String(localized: "Minutes moving", bundle: bundle), value: LTR.isolate(String(format: "%d:%02d", moved / 60, moved % 60))),
        ]
    }

    private func pictures(_ language: DisplayLanguage) -> String {
        guard let moving else { return "–" }
        // Counted over one second, so it may be one too many.
        return String(localized: "\(min(Int(moving.pictures.rounded()), moving.wanted)) of \(moving.wanted)", bundle: language.bundle)
    }

    private static func percent(_ part: Double?) -> String { part.map { LTR.isolate("\(Int(($0 * 100).rounded()))%") } ?? "–" }

    static func word(_ heat: ProcessInfo.ThermalState, _ language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        switch heat {
        case .nominal: return String(localized: "Normal", bundle: bundle)
        case .fair: return String(localized: "A little warm", bundle: bundle)
        case .serious: return String(localized: "Hot", bundle: bundle)
        case .critical: return String(localized: "Too hot", bundle: bundle)
        @unknown default: return "–"
        }
    }

    /// The model as Apple numbers it ("iPhone17,1").
    static var model: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}

@MainActor @Observable
private final class Book {
    var notes = Body3DNotes()
    var lowPower = false

    func look() {
        notes.heat = ProcessInfo.processInfo.thermalState
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let level = Double(UIDevice.current.batteryLevel)
        guard level >= 0 else { return }
        notes.battery = level
        if notes.batteryAtStart == nil { notes.batteryAtStart = level }
    }
}

/// "Try the 3D body": the body large, below it what it does and what it costs the phone. One screenshot shows both.
struct Body3DTrialPage: View {
    @Environment(AppServices.self) private var services

    var body: some View { Inner(defaults: services.settings.defaults) }

    private struct Inner: View {
        @AppStorage private var inWorkouts: Bool
        @AppStorage private var isWoman: Bool
        @State private var number = 0
        @State private var colours = WorkoutColors.red
        /// What the user chose; `nil` follows Reduce Motion.
        @State private var wish: Bool?
        /// Only the readout reads it, so a number that changes does not touch the open menu.
        @State private var book = Book()

        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.scenePhase) private var scenePhase

        init(defaults: UserDefaults) {
            _inWorkouts = AppStorage(wrappedValue: false, Body3DTrial.inWorkouts, store: defaults)
            _isWoman = AppStorage(wrappedValue: false, Body3DTrial.woman, store: defaults)
        }

        private struct Choice: Identifiable { let id: String, hex: String, colours: WorkoutColors }
        private static let choices = [
            Choice(id: "red", hex: SeedData.PlateColorHex.red, colours: .red), Choice(id: "blue", hex: SeedData.PlateColorHex.blue, colours: .blue),
            Choice(id: "yellow", hex: SeedData.PlateColorHex.yellow, colours: .yellow), Choice(id: "green", hex: SeedData.PlateColorHex.green, colours: .green),
        ]

        private var movement: Movement { Movement.all[number] }
        private var isPlaying: Bool { wish ?? !(reduceMotion || LaunchEnvironment.isUITesting) }

        var body: some View {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    person.frame(height: geometry.size.height * 0.42)
                    ScrollView {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            exercise
                            looks
                            Text("One finger turns it, two fingers zoom, a double tap puts it back. For the test: unplug the phone, press play, leave it on for 15 minutes, then take a screenshot of this page.")
                                .typeStyle(.small)
                                .foregroundStyle(Theme.sub)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("body3DTrial.howTo")
                            Readout(book: book)
                            inTheWorkout.padding(.top, Theme.Spacing.xs)
                        }
                        .padding(.horizontal, Theme.Spacing.margin)
                        .padding(.bottom, Theme.Spacing.m)
                    }
                }
            }
            .foregroundStyle(Theme.ink)
            .workoutColors(.plain)
            .screenBackground()
            .toolbar(.hidden, for: .tabBar)
            .navigationTitle(Text("Try the 3D body"))
            .navigationBarTitleDisplayMode(.inline)
            // A container of its own: otherwise its identifier goes to the body and the list below.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.body3DTrial")
            .onAppear {
                UIDevice.current.isBatteryMonitoringEnabled = true
                book.look()
            }
            .onDisappear {
                UIDevice.current.isBatteryMonitoringEnabled = false
                keepAwake(false)
            }
            .task(id: isPlaying && scenePhase == .active) { await watch(isPlaying && scenePhase == .active) }
        }

        /// Once a second: battery, heat and the time it moves. The display stays on, for the battery needs a quarter of an hour.
        private func watch(_ moves: Bool) async {
            keepAwake(moves)
            while !Task.isCancelled {
                book.look()
                guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
                if moves { book.notes.moved += 1 }
            }
        }

        /// Not while a workout lies over this page: that looks after the display itself.
        private func keepAwake(_ on: Bool) {
            if !ScreenAwake.shared.isActive { UIApplication.shared.isIdleTimerDisabled = on }
        }

        private var person: some View {
            let movement = movement
            let isBroken = LaunchEnvironment.options.body3D?.isBroken ?? false
            return Body3DView(movement, person: isWoman ? .woman : .man, time: isPlaying ? .runs : .paused, touch: .free, isBroken: isBroken) {
                VStack(spacing: Theme.Spacing.xs) {
                    GeometryReader { place in
                        PersonView(ExerciseVisual(movement), height: place.size.height, maxWidth: place.size.width, isPaused: !isPlaying)
                    }
                    Text("This phone could not draw the 3D body. Here is the flat figure.")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Theme.Spacing.margin)
                        .accessibilityIdentifier("body3DTrial.failed")
                }
            }
            .onReading { book.notes.take($0) }
            .environment(\.figureMotion, .moving)
            .workoutColors(colours)
        }

        private var exercise: some View {
            HStack(spacing: Theme.Spacing.xs) {
                Menu {
                    Picker(selection: $number) {
                        ForEach(Movement.all.indices, id: \.self) { Text(verbatim: Movement.all[$0].name).tag($0) }
                    } label: {
                        Text("Exercise")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(verbatim: LTR.isolate(movement.name)).typeStyle(.body).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub).accessibilityHidden(true)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .accessibilityIdentifier("body3DTrial.exercise")
                RoundButton("Previous exercise", systemImage: "chevron.backward") { step(-1) }
                    .accessibilityIdentifier("body3DTrial.previous")
                RoundButton("Next exercise", systemImage: "chevron.forward") { step(1) }
                    .accessibilityIdentifier("body3DTrial.next")
                Group {
                    if isPlaying {
                        RoundButton("Pause", systemImage: "pause.fill") { wish = false }
                    } else {
                        RoundButton("Play", systemImage: "play.fill") { wish = true }
                    }
                }
                .accessibilityIdentifier("body3DTrial.play")
            }
        }

        private func step(_ by: Int) {
            let count = Movement.all.count
            number = (number + by + count) % count
        }

        private var looks: some View {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.xs) { people; Spacer(minLength: 0); dots }
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) { people; dots }
            }
        }

        private var people: some View {
            HStack(spacing: Theme.Spacing.xs) {
                FilterChip(String(localized: "Man", bundle: .appLanguage), isSelected: !isWoman, identifier: "body3DTrial.man") { isWoman = false }
                FilterChip(String(localized: "Woman", bundle: .appLanguage), isSelected: isWoman, identifier: "body3DTrial.woman") { isWoman = true }
            }
            .fixedSize()
        }

        private var dots: some View {
            HStack(spacing: 0) {
                ForEach(Self.choices) { choice in
                    let isSelected = choice.colours == colours
                    Button { colours = choice.colours } label: {
                        Circle().fill(choice.colours.plate)
                            .overlay { Circle().strokeBorder(choice.colours.plateEdge, lineWidth: 1) }
                            .overlay {
                                if isSelected { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(choice.colours.onPlate) }
                            }
                            .frame(width: 30, height: 30)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityLabel(Text(verbatim: PlanText.colorName(hex: choice.hex)))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("body3DTrial.\(choice.id)")
                }
            }
        }

        private var inTheWorkout: some View {
            VStack(alignment: .leading, spacing: 2) {
                Toggle(isOn: $inWorkouts) { Text("Use it in my workouts on this phone").typeStyle(.body) }
                    .toggleStyle(.nextSet)
                    .accessibilityIdentifier("body3DTrial.inWorkouts")
                Text("The workout then shows this man or woman in place of the flat figure.")
                    .typeStyle(.small)
                    .foregroundStyle(Theme.sub)
            }
        }
    }
}

private struct Readout: View {
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(book.notes.lines()) { line in
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                    Text(verbatim: line.title).foregroundStyle(Theme.sub).frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: line.value).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("body3DTrial.line.\(line.id)")
            }
            if book.lowPower {
                Text("Low Power Mode is on: fewer pictures a second.").foregroundStyle(Theme.sub)
            }
            Text(verbatim: LTR.isolate("\(Body3DNotes.model), iOS \(UIDevice.current.systemVersion)")).foregroundStyle(Theme.sub)
        }
        .typeStyle(.second)
    }
}
#endif
