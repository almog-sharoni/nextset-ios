import LiftCore
import LiftData
import SwiftUI

// MARK: - The bar on top

/// Put aside, all exercises, menu.
struct WorkoutTopBar: View {
    let model: WorkoutModel

    @Environment(ActiveWorkoutCoordinator.self) private var coordinator: ActiveWorkoutCoordinator?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLarge: Bool { dynamicTypeSize.isAccessibilitySize }
    private var side: CGFloat { isLarge ? 52 : 44 }

    var body: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Button { coordinator?.minimise() } label: { icon("chevron.down") }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Put the workout aside", comment: "VoiceOver: the arrow down on the workout screen"))
                .accessibilityIdentifier("workout.minimise")
            Spacer(minLength: 0)
            Button { model.openSheet(.exercises) } label: { pill }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: spokenPill))
                .accessibilityIdentifier("workout.list")
            Spacer(minLength: 0)
            Menu { WorkoutMenu(model: model, isLarge: isLarge) } label: { icon("ellipsis") }
                .buttonStyle(.plain)
                .tint(Theme.ink)
                .accessibilityLabel(Text("More", comment: "VoiceOver: a menu with more actions"))
                .accessibilityIdentifier("workout.menu")
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: isLarge ? 22 : 17, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(width: side, height: side)
            .contentShape(Circle())
            .glassEffect(.regular, in: .circle)
    }

    private var position: String {
        let index = model.entries.isEmpty ? 0 : model.currentIndex + 1
        return String(localized: "\(index) of \(model.entries.count)", bundle: .appLanguage, comment: "Workout: the exercise on screen of all exercises, 2 of 7")
    }

    private var pill: some View {
        HStack(spacing: 8) {
            if !isLarge { Image(systemName: "list.bullet").font(.system(size: 15, weight: .semibold)) }
            if !isLarge, let name = model.workout?.name, !name.isEmpty {
                Text(verbatim: LTR.isolate(name)).fontWeight(.semibold)
            }
            Text(verbatim: position)
                .foregroundStyle(isLarge ? Theme.ink : Theme.sub)
        }
        .font(.system(size: isLarge ? 28 : 17, weight: isLarge ? .semibold : .regular, design: .rounded).monospacedDigit())
        .foregroundStyle(Theme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 18)
        .frame(height: side)
        .contentShape(Capsule())
        .glassEffect(.regular, in: .capsule)
    }

    private var spokenPill: String {
        String(
            localized: "\(model.workout?.name ?? ""), exercise \(model.currentIndex + 1) of \(model.entries.count). All exercises", bundle: .appLanguage,
            comment: "VoiceOver: the button that opens the list of exercises of the workout"
        )
    }
}

/// "…" [21]. With the largest text it also holds what the first view leaves out [91d].
struct WorkoutMenu: View {
    let model: WorkoutModel
    var isLarge = false

    var body: some View {
        if let entry = model.currentEntry {
            if isLarge {
                Section {
                    if let offer = model.offer {
                        Button { model.take(offer) } label: {
                            Label { Text(verbatim: offer.title(unit: model.unit)) } icon: { Image(systemName: offer.symbol) }
                        }
                    }
                    if !model.isAllDone {
                        Button { model.openSheet(.swap(entryID: entry.id)) } label: {
                            Label { Text("Swap", comment: "Button: use another exercise today") } icon: { Image(systemName: "arrow.right.arrow.left") }
                        }
                    }
                    if let seat = model.seat(of: entry) {
                        Button { model.openSheet(.notes(entryID: entry.id)) } label: {
                            Label { Text(verbatim: seat) } icon: { Image(systemName: "pin") }
                        }
                    }
                    if model.reason != nil {
                        Button { model.showsReason = true } label: {
                            Label { Text("Why this weight", comment: "Menu entry and title: the reason for today's weight") } icon: { Image(systemName: "questionmark.circle") }
                        }
                    }
                }
            }
            Section {
                Button { model.howTo = entry.exerciseID } label: {
                    Label { Text("How to do it, past results", comment: "Menu entry: opens the screen of the exercise") } icon: { Image(systemName: "info.circle") }
                }
                .accessibilityIdentifier("workout.menu.howTo")
                Button { model.openSheet(.notes(entryID: entry.id)) } label: {
                    Label { Text("Note and seat", comment: "Menu entry and title of a sheet") } icon: { Image(systemName: "note.text") }
                }
                .accessibilityIdentifier("workout.menu.notes")
                Button { model.leaveOut(entry.id) } label: {
                    Label { Text("Leave it out today", comment: "Menu entry: takes the exercise out of this workout") } icon: { Image(systemName: "xmark") }
                }
                .accessibilityIdentifier("workout.menu.leaveOut")
            }
        }
        Section {
            Button { model.openSheet(.cardio(cardioID: nil)) } label: {
                Label { Text("Add a walk or run", comment: "Menu entry: opens the sheet for a walk or a run") } icon: { Image(systemName: "figure.walk") }
            }
            .accessibilityIdentifier("workout.menu.cardio")
            if model.isEasyDay {
                Button { model.setEasyDay(false) } label: {
                    Label { Text("Back to normal", comment: "Menu entry: ends the easy day") } icon: { Image(systemName: "leaf") }
                }
                .accessibilityIdentifier("workout.menu.easyDay")
            } else {
                Button { model.setEasyDay(true) } label: {
                    // Not a Label: a menu shows the second line only of texts that stand beside each other.
                    Text("Take it easy today", comment: "Menu entry: no added weight today")
                    Text("No added weight", comment: "Second line of the menu entry Take it easy today")
                    Image(systemName: "leaf")
                }
                .accessibilityIdentifier("workout.menu.easyDay")
            }
        }
        Section {
            Button { model.end() } label: {
                Label { Text("End workout", comment: "Menu entry: finishes the workout") } icon: { Image(systemName: "flag") }
            }
            .accessibilityIdentifier("workout.menu.end")
            Button(role: .destructive) { model.asksToDiscard = true } label: {
                Label { Text("Discard workout", comment: "Button: delete the open workout") } icon: { Image(systemName: "trash") }
            }
            .accessibilityIdentifier("workout.menu.discard")
        }
    }
}

extension WorkoutModel {
    /// "Seat 4", as it was entered; a number alone gets the word.
    func seat(of entry: WorkoutExerciseRecord) -> String? {
        guard let text = entry.machine?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
        else { return nil }
        guard text.allSatisfy(\.isNumber) else { return text }
        return String(localized: "Seat \(text)", bundle: .appLanguage, comment: "Setting of a machine: the number of the seat")
    }
}

// MARK: - Offer, swap, seat

extension WorkoutModel.Offer {
    func title(unit: WeightUnit, language: DisplayLanguage = .app) -> String {
        switch self {
        case .goUp(let weight):
            String(localized: "Go up to \(WorkoutWords.weight(weight, unit: unit, language: language))", bundle: language.bundle, comment: "Button: take a heavier weight")
        case .tooHeavy(let weight):
            String(localized: "Too heavy? \(WorkoutWords.weight(weight, unit: unit, language: language))", bundle: language.bundle, comment: "Button: take a lighter weight")
        case .back(let weight, let reps):
            // The weight alone: with the repetitions the line runs over the plate.
            String(localized: "Back to \(weight == nil ? reps.map { RepsText.count($0, language: language) } ?? Formatting.blank : WorkoutWords.weight(weight, unit: unit, language: language))", bundle: language.bundle, comment: "Button: take the weight of last time again")
        case .offTheFloor:
            String(localized: "Swap for one off the floor", bundle: language.bundle, comment: "Button on an easy day: an exercise that needs no lying on the floor")
        }
    }

    var symbol: String {
        switch self {
        case .goUp: "arrow.up"
        case .tooHeavy: "arrow.down"
        case .back: "arrow.uturn.backward"
        case .offTheFloor: "arrow.right.arrow.left"
        }
    }
}

struct OfferButton: View {
    let offer: WorkoutModel.Offer
    let unit: WeightUnit
    let action: () -> Void

    var body: some View {
        TextButton(verbatim: offer.title(unit: unit), systemImage: offer.symbol, action: action)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityIdentifier("workout.offer")
    }
}

struct SwapAndSeat: View {
    let model: WorkoutModel
    let entry: WorkoutExerciseRecord

    var body: some View {
        HStack(spacing: 16) {
            if !model.isAllDone {
                Button {
                    TapLog.note("action workout.swap")
                    model.openSheet(.swap(entryID: entry.id))
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.right.arrow.left")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.sub)
                        Text("Swap", comment: "Button: use another exercise today")
                            .typeStyle(.body)
                            .foregroundStyle(Theme.ink)
                    }
                    .minimumHitTarget()
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("workout.swap")
            }
            if let seat = model.seat(of: entry) {
                Button { model.openSheet(.notes(entryID: entry.id)) } label: {
                    Text(verbatim: seat)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .lineLimit(1)
                        .minimumHitTarget()
                }
                .buttonStyle(FadingButtonStyle())
                .frame(maxWidth: model.isAllDone ? 160 : 96, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHint(Text("Note and seat", comment: "Menu entry and title of a sheet"))
                .accessibilityIdentifier("workout.seat")
            }
        }
        .frame(height: 44)
    }
}

/// Why this weight; on an easy day with the leaf.
struct WorkoutReason: View {
    let text: String
    var isEasyDay = false
    var isCompact = false

    @Environment(\.workoutColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isEasyDay {
                HStack(spacing: 6) {
                    Image(systemName: "leaf").font(.system(size: 15, weight: .medium))
                    Text("Taking it easy", comment: "Workout on an easy day, above the reason for the weight")
                }
                .typeStyle(.reason)
                .fontWeight(.semibold)
                .foregroundStyle(colors.text)
            }
            Text(verbatim: text)
                .typeStyle(isCompact ? .second : .reason)
                .foregroundStyle(Theme.sub)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workout.reason")
    }
}

// MARK: - The line and the sets

struct WorkoutLine: View {
    let model: WorkoutModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch model.line {
        case .position(let number, let count, let last):
            let isLarge = dynamicTypeSize.isAccessibilitySize
            VStack(alignment: .leading, spacing: 0) {
                SetLine(verbatim: position(number, count)) {
                    if let last, !isLarge { lastTime(last) }
                }
                if let last, isLarge {
                    lastTime(last)
                        .font(.system(size: 28, design: .rounded).monospacedDigit())
                        .lineLimit(2)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workout.line")
        case .question(let name):
            question(name) { undoButton }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("workout.question")
        case .result(let text, let isDone):
            SetLine(verbatim: text, isDone: isDone) { undoButton }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("workout.line")
        }
    }

    private func lastTime(_ last: String) -> some View {
        Text(verbatim: WorkoutWords.lastTime(last))
            .foregroundStyle(Theme.sub)
            .minimumScaleFactor(0.8)
            .layoutPriority(1)
    }

    private func question<Trailing: View>(_ name: String?, @ViewBuilder trailing: () -> Trailing) -> some View {
        if let name {
            SetLine("\(LTR.isolate(name)): how many more reps?", isQuestion: true, trailing: trailing)
        } else if dynamicTypeSize.isAccessibilitySize {
            SetLine("How many more reps?", isQuestion: true, trailing: trailing)
        } else {
            SetLine("How many more reps could you do?", isQuestion: true, trailing: trailing)
        }
    }

    @ViewBuilder
    private var undoButton: some View {
        if model.canUndo {
            SetLineUndo(model.spokenUndo) { model.undo() }
        }
    }

    private func position(_ number: Int?, _ count: Int) -> String {
        guard let number else { return WorkoutWords.setName(number: nil) }
        return String(localized: "Set \(number) of \(count)", bundle: .appLanguage, comment: "Workout: the set that is next, of all sets of the exercise")
    }
}

struct WorkoutSetChips: View {
    let model: WorkoutModel

    var body: some View {
        SetChipRow(chips) { model.choose($0) } menu: { setID in
            SetMenu(model: model, setID: setID)
        } add: {
            Button { model.addSet() } label: {
                Label { Text("Another set", comment: "Menu entry: adds a set with the last numbers") } icon: { Image(systemName: "plus") }
            }
            .accessibilityIdentifier("workout.addSet")
            if model.canAddWarmup {
                Button { model.addWarmup() } label: {
                    Text("Warm-up first", comment: "Menu entry: adds a warm-up")
                    Text("Comes before set 1", comment: "Second line of the menu entry Warm-up first")
                    Image(systemName: "arrow.up")
                }
                .accessibilityIdentifier("workout.addWarmup")
            }
        }
        .tint(Theme.ink)
    }

    private var chips: [SetChip] {
        guard let entry = model.currentEntry, let workout = model.workout else { return [] }
        let current = model.currentSet?.id, exercise = model.currentExercise
        return entry.orderedSets.compactMap { set in
            guard let location = WorkoutLogic.location(ofSet: set.id, in: workout) else { return nil }
            return SetChip(
                id: set.id,
                mark: location.number.map(String.init) ?? String(localized: "W", bundle: .appLanguage, comment: "In the chip of a warm-up set, instead of its number"),
                state: set.isDone ? .done(isUnanswered: set.type != .warmup && set.rir == nil) : set.id == current ? .current : .waiting,
                spoken: WorkoutWords.spokenSet(location, isCurrent: set.id == current, exercise: exercise, unit: model.unit)
            )
        }
    }
}

/// [28]: what kind of set it is, "Not done", "Delete set".
struct SetMenu: View {
    let model: WorkoutModel
    let setID: UUID

    var body: some View {
        if let workout = model.workout, let location = WorkoutLogic.location(ofSet: setID, in: workout) {
            Section {
                // Switches with a tick, not a picker: a picker takes the headline of the menu away.
                ForEach(SetKind.allCases) { kind in
                    Toggle(isOn: Binding(get: { location.set.type == kind.type }, set: { _ in model.setType(kind.type, of: setID) })) {
                        Text(kind.title)
                    }
                    .accessibilityIdentifier("workout.setKind.\(kind.rawValue)")
                }
            } header: {
                title(location.number)
            }
            Section {
                if location.set.isDone {
                    Button { model.openChange(of: setID) } label: {
                        Label { Text("Change", comment: "Menu entry: opens the numbers of a set") } icon: { Image(systemName: "pencil") }
                    }
                    Button { model.reopen(setID) } label: {
                        Label { Text("Not done", comment: "Button: the set is open again") } icon: { Image(systemName: "arrow.uturn.backward") }
                    }
                }
                Button(role: .destructive) { model.delete(setID) } label: {
                    Label { Text("Delete set", comment: "Button") } icon: { Image(systemName: "trash") }
                }
                .accessibilityIdentifier("workout.deleteSet")
            }
        }
    }

    private func title(_ number: Int?) -> Text {
        if let number {
            Text("Set \(number) is", comment: "Title of the menu of a set, before Warm-up, Normal, Drop set, To failure")
        } else {
            Text("This set is", comment: "Title of the menu of a warm-up, before Warm-up, Normal, Drop set, To failure")
        }
    }
}

/// The four kinds of a set, as the workout screen calls them.
enum SetKind: String, CaseIterable, Identifiable {
    case warmup, normal, drop, failure

    var id: String { rawValue }

    var type: SetType {
        switch self {
        case .warmup: .warmup
        case .normal: .working
        case .drop: .drop
        case .failure: .failure
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .warmup: LocalizedStringResource("Warm-up", comment: "Kind of a set")
        case .normal: LocalizedStringResource("Normal", comment: "Kind of a set")
        case .drop: LocalizedStringResource("Drop set", comment: "Kind of a set")
        case .failure: LocalizedStringResource("To failure", comment: "Kind of a set")
        }
    }
}

// MARK: - The numbers

/// Weight and repetitions of the current set. When every set of the exercise is done they only show.
struct WorkoutNumbers: View {
    let model: WorkoutModel
    var scale: CGFloat = 1

    var body: some View {
        if let entry = model.currentEntry, let set = model.shownSet {
            let isDone = model.currentSet == nil
            SetNumbers.make(set, exercise: model.exercise(entry), unit: model.unit, scale: scale) { field, steps in
                model.step(field, by: steps)
            } onType: { model.openKeypad($0) }
                .opacity(isDone ? 0.4 : 1)
                .allowsHitTesting(!isDone)
                .accessibilityHidden(isDone)
        }
    }
}

extension SetNumbers {
    /// The numbers of a set with the words for its exercise: "kg in each hand", "No weight".
    static func make(
        _ set: SetRecord, exercise: ExerciseRecord?, unit: WeightUnit, scale: CGFloat = 1,
        onStep: @escaping (Field, Int) -> Void, onType: @escaping (Field) -> Void
    ) -> SetNumbers {
        let isBare = exercise?.equipment == .bodyweight && (set.weightKg ?? 0) == 0
        return SetNumbers(
            weight: Number(
                isBare ? WorkoutWords.noWeight() : Formatting.weight(kilograms: set.weightKg, in: unit),
                unit: isBare ? "" : WorkoutWords.unitLine(unit, load: exercise?.loadType ?? .total),
                name: String(localized: "Weight of a set", bundle: .appLanguage, comment: "VoiceOver and keypad: the weight that is lifted in a set"),
                spoken: WorkoutWords.spokenWeight(set.weightKg, exercise: exercise, unit: unit),
                canDecrease: (set.weightKg ?? 0) > 0
            ),
            reps: Number(
                RepsText.value(set.reps), unit: String(localized: "reps", bundle: .appLanguage, comment: "Unit under the number of repetitions"),
                name: String(localized: "Repetitions", bundle: .appLanguage, comment: "Name of the number of repetitions"),
                spoken: RepsText.spoken(set.reps), canDecrease: (set.reps ?? 0) > 0
            ),
            scale: scale, onStep: onStep, onType: onType
        )
    }
}

/// [16]: every set of every exercise is done.
struct AllDone: View {
    let model: WorkoutModel

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: Self.title(count: model.countedSets.done))
                .typeStyle(.title)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("workout.allDone")
            Text("Still feeling good? Add something.", comment: "Workout: every set is done")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .padding(.top, 6)
            HStack(spacing: 30) {
                TextButton("Another set", systemImage: "plus", kind: .neutral) { model.addSet() }
                TextButton("Add exercise", systemImage: "plus", kind: .neutral) { model.openSheet(.addExercise) }
            }
            .padding(.top, 24)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    static func title(count: Int) -> String {
        count == 1
            ? String(localized: "Your set is done", bundle: .appLanguage, comment: "Workout: the only set is done")
            : String(localized: "All \(count) sets done", bundle: .appLanguage, comment: "Workout: every set is done")
    }
}

// MARK: - The dock

/// Rest, the round button, more time and skip.
struct WorkoutDock: View {
    let model: WorkoutModel
    let width: CGFloat

    @Environment(AppServices.self) private var services

    private var column: CGFloat { (width - 2 * Theme.Spacing.margin - WorkoutLayout.dockHeight) / 2 }

    var body: some View {
        let state = services.restTimer.state
        TimelineView(.periodic(from: state?.startDate ?? Date(timeIntervalSinceReferenceDate: 0), by: state == nil ? 3_600 : 1)) { _ in
            let rest = model.rest
            HStack(spacing: 0) {
                // The clear colour keeps the place when there is nothing to say, so that the button stays in the middle.
                ZStack(alignment: .leading) {
                    Color.clear
                    RestLeading(rest: rest, timerWidth: column - 7, now: services.now())
                }
                .frame(width: column)
                WorkoutMainButton(model: model, rest: rest)
                ZStack(alignment: .trailing) {
                    Color.clear
                    RestTrailing(model: model, rest: rest)
                }
                .frame(width: column)
            }
        }
        .frame(height: WorkoutLayout.dockHeight)
    }
}

struct RestLeading: View {
    let rest: WorkoutModel.Rest
    let timerWidth: CGFloat
    let now: Date

    var body: some View {
        switch rest {
        case .waiting(let seconds):
            if let seconds {
                Text("Then rest\n\(DurationText.clock(TimeInterval(seconds)))", comment: "Beside the button of the workout, in two lines: the rest that a set starts")
                .multilineTextAlignment(.leading)
                .fixedSize()
                .typeStyle(.second)
                .foregroundStyle(Theme.sub)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Then rest \(DurationText.spokenCountdown(TimeInterval(seconds)))", comment: "VoiceOver: the rest that follows a set"))
                .accessibilityIdentifier("workout.thenRest")
            }
        case .running(let state):
            VStack(alignment: .leading, spacing: 0) {
                RestTime(text: DurationText.clock(TimeInterval(state.secondsRemaining(at: now))))
                    .frame(width: timerWidth, alignment: .leading)
                Text("rest", comment: "Under the time that is left of the rest")
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Rest", comment: "VoiceOver label of the time left on the rest timer"))
            .accessibilityValue(Text(verbatim: DurationText.spokenCountdown(TimeInterval(state.secondsRemaining(at: now)))))
            .accessibilityIdentifier("workout.rest")
        case .over:
            Text("Rest over", comment: "Rest timer bar: the rest time has passed")
                .typeStyle(.heading)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("workout.restOver")
        }
    }
}

/// The time of the rest, as large as it fits: from 10:00 on it is a little smaller. Digits of equal width stand still.
private struct RestTime: View {
    let text: String

    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([48, 44, 40, 36, 32, 28] as [CGFloat], id: \.self) { size in
                Text(verbatim: text)
                    .font(.system(size: size * scale, design: .rounded).monospacedDigit())
                    .tracking(-0.03 * size * scale)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(height: 50 * scale)
    }
}

struct RestTrailing: View {
    let model: WorkoutModel
    let rest: WorkoutModel.Rest

    var body: some View {
        switch rest {
        case .waiting:
            EmptyView()
        case .running:
            VStack(alignment: .trailing, spacing: 0) {
                AddRestButton(model: model)
                Button { model.skipRest() } label: {
                    Text("Skip rest", comment: "Button: end the rest")
                        .font(.system(size: 17, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .minimumHitTarget()
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("workout.rest.skip")
            }
        case .over:
            AddRestButton(model: model)
        }
    }
}

struct AddRestButton: View {
    let model: WorkoutModel

    var body: some View {
        TextButton("+30 s", kind: .neutral) { model.addRest() }
            .accessibilityLabel(Text("30 seconds more", comment: "VoiceOver: adds time to the rest"))
            .accessibilityIdentifier("workout.rest.add")
    }
}

/// The round button. It logs the shown set, opens the keypad for a missing number, goes on or finishes.
struct WorkoutMainButton: View {
    let model: WorkoutModel
    let rest: WorkoutModel.Rest

    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        PlateButton(title, symbol: symbol, ring: ring, now: { services.now() }) { model.pressMain() }
            .scaleEffect(isPulsing ? 1.04 : 1)
            .onChange(of: ring == .full) { _, isOver in
                guard isOver, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.3)) { isPulsing = true } completion: {
                    withAnimation(.easeInOut(duration: 0.4)) { isPulsing = false }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityHint(Text(verbatim: hint))
            .accessibilitySortPriority(1)
            .accessibilityIdentifier("workout.main")
    }

    private var title: LocalizedStringResource {
        switch model.mainAction {
        case .log(let number?): LocalizedStringResource("Log set \(number)", comment: "The round button of the workout")
        case .log(nil): LocalizedStringResource("Log it", comment: "The round button of the workout, when a warm-up is next")
        case .typeWeight: LocalizedStringResource("Weight?", comment: "The round button of the workout: the weight is missing")
        case .typeReps: LocalizedStringResource("Reps?", comment: "The round button of the workout: the repetitions are missing")
        case .next: LocalizedStringResource("Next", comment: "The round button of the workout: goes to the next exercise")
        case .finish: LocalizedStringResource("Finish", comment: "The round button of the workout: ends it")
        }
    }

    private var symbol: PlateButton.Symbol {
        switch model.mainAction {
        case .log, .finish: .tick
        case .typeWeight, .typeReps: .pencil
        case .next: .forward
        }
    }

    private var ring: PlateButton.Ring {
        switch rest {
        case .waiting: .empty
        case .running(let state): .running(from: state.startDate, to: state.endDate)
        case .over: .full
        }
    }

    private var spoken: String {
        guard case .log = model.mainAction, let set = model.currentSet else { return title.inAppLanguage }
        return [
            title.inAppLanguage, WorkoutWords.spokenWeight(set.weightKg, exercise: model.currentExercise, unit: model.unit),
            RepsText.spoken(set.reps),
        ].joined(separator: ", ")
    }

    private var hint: String {
        guard case .log = model.mainAction, model.currentEntry?.restSeconds ?? 0 > 0 else { return "" }
        return String(localized: "Starts the rest", bundle: .appLanguage, comment: "VoiceOver hint of the button that logs a set")
    }
}
