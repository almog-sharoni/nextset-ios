import LiftCore
import LiftData
import SwiftUI

/// [23]: a walk, a run or another way to move. In a workout, or on its own; then it also asks when.
///
/// Speed and incline start at "–" and stay unknown until they are set: never 0.
struct WalkRunSheet: View {
    /// The workout it belongs to; `nil`: on its own.
    let workoutID: UUID?
    var editing: CardioRecord?
    /// A page of the workout's sheet: the title stands in the bar and the sheet keeps its height.
    var isPage = false
    var onSaved: () -> Void = {}

    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var type = CardioType.walk
    @State private var minutes: Double? = 20
    @State private var speed: Double?
    @State private var incline: Double?
    @State private var date = Date()
    @State private var typing: Field?
    @State private var typed = ""
    @State private var isLoaded = false
    @State private var didFail = false

    private enum Field { case minutes, speed, incline }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isPage {
                        Text("Saved with this workout.")
                            .typeStyle(.sentence)
                            .foregroundStyle(Theme.sub)
                            .padding(.top, Theme.Spacing.xs)
                    } else if workoutID != nil {
                        SheetHeader("Walk or run", second: "Saved with this workout.") { dismiss() }
                    } else {
                        SheetHeader("Walk or run") { dismiss() }
                    }
                    CardioChips(chosen: type) { choose($0) }
                        .padding(.top, Theme.Spacing.l)
                    minutesPart.padding(.top, Theme.Spacing.l)
                    VStack(spacing: 0) {
                        StepperRow(
                            "Speed", value: value(speed, unit: String(localized: "km/h", bundle: .appLanguage, comment: "Unit of speed")),
                            canDecrease: (speed ?? 0) > 0, onStep: { stepSpeed($0) }, onType: { startTyping(.speed) }
                        )
                        .accessibilityIdentifier("cardio.speed")
                        if hasIncline {
                            RowLine()
                            StepperRow(
                                "Incline", value: value(incline, unit: "%"), canDecrease: (incline ?? 0) > 0,
                                onStep: { incline = max(0, (incline ?? 0) + Double($0)) }, onType: { startTyping(.incline) }
                            )
                            .accessibilityIdentifier("cardio.incline")
                        }
                        if workoutID == nil {
                            RowLine()
                            DateRow(LocalizedStringResource("When", comment: "Walk or run: the time it was done"), identifier: "cardio.when") {
                                DatePicker(selection: $date, in: ...services.now(), displayedComponents: [.date, .hourAndMinute]) {
                                    Text("When", comment: "Walk or run: the time it was done")
                                }
                            }
                        }
                    }
                    .padding(.top, Theme.Spacing.l)
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.bottom, Theme.Spacing.m)
            }
            VStack(spacing: Theme.Spacing.xs) {
                MainButton(editing == nil ? "Add" : "Save") { save() }
                    .accessibilityIdentifier("cardio.save")
                if editing != nil {
                    TextButton("Delete", kind: .destructive) { delete() }
                        .accessibilityIdentifier("cardio.delete")
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.page)
        }
        .screenBackground()
        .modifier(OwnSheet(
            isPage: isPage, detents: dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(editing == nil ? 700 : 740), .large]
        ))
        .alert(Text(typingTitle), isPresented: Binding(get: { typing != nil }, set: { if !$0 { typing = nil } })) {
            TextField(text: $typed) { Text(verbatim: "") }
                .keyboardType(.decimalPad)
                .accessibilityIdentifier("cardio.field")
            Button { keepTyped() } label: { Text("Done", comment: "Button: close a sheet or dismiss a message") }
            Button(role: .cancel) {} label: { Text("Not now", comment: "Button: close a message without doing anything") }
        }
        .saveFailedAlert("That was not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $didFail) { save() }
        .onAppear(perform: load)
    }

    private var minutesPart: some View {
        VStack(spacing: 4) {
            Button { startTyping(.minutes) } label: {
                VStack(spacing: 0) {
                    Text(verbatim: minutes.map { Formatting.number($0, maxDecimals: 0) } ?? Formatting.blank)
                        .typeStyle(.bigNumber)
                        .foregroundStyle(minutes == nil ? Theme.sub : Theme.ink)
                    Text("minutes", comment: "Under the number of minutes of a walk or a run")
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: stepMinutes(1)
                case .decrement: stepMinutes(-1)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("cardio.minutes")
            StepperCapsule(canDecrease: (minutes ?? 0) > 1) { stepMinutes($0) }
                .frame(width: 240)
                .padding(.top, Theme.Spacing.xs)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Values

    private var hasIncline: Bool { type == .walk || type == .run || type == .treadmill }

    private func value(_ number: Double?, unit: String) -> String {
        let text = "\(number.map { Formatting.number($0, maxDecimals: 1) } ?? Formatting.blank) \(unit)"
        return unit == "%" ? LTR.isolate(text) : LTR.measure(text)
    }

    private func stepMinutes(_ steps: Int) {
        minutes = min(max(1, (minutes ?? 0) + Double(steps)), 1_440)
    }

    /// The first tap on plus starts at a usual speed; after that half a kilometre per hour each.
    private func stepSpeed(_ steps: Int) {
        guard let speed else {
            let usual: Double = switch type {
            case .run: 9
            case .bike: 20
            default: 5
            }
            speed = usual
            return
        }
        self.speed = min(max(0, speed + Double(steps) * 0.5), 99)
    }

    private func choose(_ new: CardioType) {
        guard new != type else { return }
        type = new
        if editing == nil { minutes = lastMinutes(of: new) }
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        date = services.now()
        if let editing {
            type = editing.knownType ?? .other
            minutes = editing.minutes
            speed = editing.speedKmh
            incline = editing.inclinePercent
            date = editing.date
        } else {
            minutes = lastMinutes(of: type)
        }
    }

    /// The minutes of the last one of this kind; 20 the first time.
    private func lastMinutes(of type: CardioType) -> Double {
        let inWorkouts = ((try? services.workouts.history()) ?? []).flatMap(\.cardio)
        let alone = (try? services.workouts.standaloneCardio()) ?? []
        let last = (inWorkouts + alone).filter { $0.knownType == type && $0.minutes != nil }.max { $0.date < $1.date }
        return last?.minutes ?? 20
    }

    // MARK: Typing

    private var typingTitle: LocalizedStringResource {
        switch typing {
        case .speed: LocalizedStringResource("Speed", comment: "Walk or run")
        case .incline: LocalizedStringResource("Incline", comment: "Walk or run")
        default: LocalizedStringResource("Minutes", comment: "Walk or run")
        }
    }

    private func startTyping(_ field: Field) {
        let value = switch field {
        case .minutes: minutes
        case .speed: speed
        case .incline: incline
        }
        typed = value.map { Formatting.number($0, maxDecimals: 1) } ?? ""
        typing = field
    }

    private func keepTyped() {
        let value = NumberInput.decimal(typed).flatMap { $0 >= 0 && $0 < 10_000 ? $0 : nil }
        switch typing {
        case .minutes: minutes = value.flatMap { $0 > 0 ? $0 : nil }
        case .speed: speed = value
        case .incline: incline = value
        case nil: break
        }
        typing = nil
    }

    // MARK: Saving

    private func save() {
        let incline = hasIncline ? self.incline : nil
        do {
            if let editing {
                try services.workouts.updateCardio(editing.id, now: services.now()) { entry in
                    // A kind this version does not know stays what it is, unless another one was chosen.
                    if entry.knownType != nil || type != .other { entry.type = type.rawValue }
                    entry.minutes = minutes
                    entry.speedKmh = speed
                    entry.inclinePercent = incline
                    if workoutID == nil { entry.date = date }
                }
            } else {
                try services.workouts.addCardio(
                    toWorkout: workoutID, type: type.rawValue, date: workoutID == nil ? date : services.now(), minutes: minutes,
                    speedKmh: speed, inclinePercent: incline, now: services.now()
                )
            }
            onSaved()
            dismiss()
        } catch {
            didFail = true
        }
    }

    private func delete() {
        guard let editing else { return }
        do {
            try services.workouts.removeCardio(editing.id, now: services.now(), undo: services.undo)
            onSaved()
            dismiss()
        } catch {
            didFail = true
        }
    }
}

/// The height of a walk or run that is a sheet of its own; as a page it names itself in the bar.
private struct OwnSheet: ViewModifier {
    let isPage: Bool
    let detents: Set<PresentationDetent>

    func body(content: Content) -> some View {
        if isPage {
            content
                .navigationTitle(Text("Walk or run"))
                .navigationBarTitleDisplayMode(.inline)
        } else {
            content.presentationDetents(detents)
        }
    }
}

enum CardioSymbol {
    static func name(of storedType: String) -> String {
        switch CardioType(rawValue: storedType) {
        case .walk: "figure.walk"
        case .run: "figure.run"
        case .treadmill: "figure.run.treadmill"
        case .bike: "figure.outdoor.cycle"
        case .elliptical: "figure.elliptical"
        case .stairs: "figure.stairs"
        case .rower: "figure.rower"
        case .swim: "figure.pool.swim"
        case .other, nil: "figure.mixed.cardio"
        }
    }
}

/// The kinds as chips that wrap.
private struct CardioChips: View {
    let chosen: CardioType
    let onChoose: (CardioType) -> Void

    @Environment(\.workoutColors) private var colors

    private static let order: [CardioType] = [.walk, .run, .treadmill, .bike, .rower, .elliptical, .stairs, .swim, .other]

    var body: some View {
        ChipFlow() {
            ForEach(Self.order, id: \.self) { type in
                Button { onChoose(type) } label: {
                    name(type)
                        .typeStyle(type == chosen ? .link : .body)
                        .foregroundStyle(type == chosen ? colors.chosenText : Theme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, Theme.Spacing.m)
                        .frame(minHeight: 44)
                        .background(type == chosen ? colors.chosenFill : Theme.soft, in: Capsule())
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityAddTraits(type == chosen ? .isSelected : [])
                .accessibilityIdentifier("cardio.type.\(type.rawValue)")
            }
        }
    }

    private func name(_ type: CardioType) -> Text {
        type == .rower ? Text("Rowing", comment: "Kind of cardio") : Text(verbatim: type.displayName())
    }
}
