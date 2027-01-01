#if DEBUG
import LiftCore
import MotionKit
import SwiftUI

/// Every part of the design system on a page of its own, with invented sample data. Debug builds only: a UI test opens it
/// with `-uiTestingDesign <page>` (`DesignGalleryUITests`), and its pictures are compared with the drawings.
struct DesignGallery: View {
    enum Page: String, CaseIterable {
        case today, workout, rest, stages, circles, buttons, plates, numbers, chips, steppers, week, rows, bodyMap, hints, sheet, colors, type, list, contrast, calls
        case print, dials, moments
    }

    let page: String

    var body: some View {
        if Page(rawValue: page) == .print {
            // It needs the whole screen, with its own margins.
            PrintPage()
        } else {
            parts
        }
    }

    private var parts: some View {
        Group {
            switch Page(rawValue: page) {
            case .today: TodayPage()
            case .workout: WorkoutGalleryPage()
            case .rest: RestDayPage()
            case .stages: ScrollView { stages.padding(.vertical, 20) }
            case .circles: ScrollView { circles.padding(Theme.Spacing.margin) }
            case .buttons: ScrollView { buttons.padding(Theme.Spacing.margin) }
            case .plates: ScrollView { platesPage.padding(Theme.Spacing.margin) }
            case .numbers: ScrollView { numbers.padding(Theme.Spacing.margin) }
            case .chips: ScrollView { chips.padding(Theme.Spacing.margin) }
            case .steppers: ScrollView { SteppersPage().padding(Theme.Spacing.margin) }
            case .week: ScrollView { week }
            case .rows: ScrollView { rows.padding(.vertical, Theme.Spacing.margin) }
            case .bodyMap: ScrollView { bodyMap }
            case .hints: ScrollView { hints.padding(Theme.Spacing.margin) }
            case .sheet: SheetPage()
            case .colors: ScrollView { ColorsPage().padding(Theme.Spacing.margin) }
            case .type: ScrollView { type.padding(Theme.Spacing.margin) }
            case .list: MoveAndSwipePage()
            case .contrast: IncreasedContrast { contrast.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(Theme.page) }
            case .calls: CallsPage()
            case .print: EmptyView()
            case .dials: DialsPage()
            case .moments: MomentsPage()
            case nil: Text(verbatim: "Unknown page")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Theme.ink)
        .background(Theme.page)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Tells the test that the page is there, without a line of its own.
            Text(verbatim: page).font(.system(size: 4)).foregroundStyle(Theme.page).accessibilityIdentifier("design.page")
        }
    }

    // MARK: Plate and person

    static let chestPress = ExerciseVisual(exerciseID: nil, movementID: "chest-press-machine", group: .chest)
    static let shoulderPress = ExerciseVisual(exerciseID: nil, movementID: "seated-db-shoulder-press", group: .shoulders)
    static func visual(_ id: String) -> ExerciseVisual { ExerciseVisual(exerciseID: nil, movementID: id, group: .other) }

    private var stages: some View {
        VStack(spacing: 60) {
            ForEach(Array(zip(
                ["barbell-back-squat", "db-bench-press", "wide-grip-lat-pulldown", "leg-press"],
                [WorkoutColors.blue, .yellow, .green, .plain]
            )), id: \.0) { id, colors in
                PlateStage(Self.visual(id), size: .workout).workoutColors(colors)
            }
            PlateStage(ExerciseVisual(exerciseID: nil, movementID: nil, group: .chest), size: .workout).workoutColors(.red)
            PlateStage(nil, size: .workout).workoutColors(.plain)
        }
        .frame(maxWidth: .infinity)
    }

    private var circles: some View {
        VStack(alignment: .leading, spacing: 20) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 54), spacing: 8)], spacing: 8) {
                ForEach(ExerciseVisual.choices) { PersonCircle(ExerciseVisual($0)) }
            }
            .workoutColors(.red)
            HStack(spacing: 14) {
                PersonCircle(Self.chestPress, size: 42)
                PersonCircle(Self.chestPress, isCurrent: true)
                PersonCircle(Self.shoulderPress, size: 80)
                PersonCircle(ExerciseVisual(exerciseID: nil, movementID: nil, group: .back))
                PersonCircle(ExerciseVisual(exerciseID: nil, movementID: nil, group: .other))
            }
            .workoutColors(.yellow)
            HStack(spacing: 14) {
                PersonCircle(Self.visual("barbell-back-squat"), size: 148, rim: 5).workoutColors(.blue)
                PersonCircle(Self.chestPress, size: 162, cornerRadius: 30).workoutColors(.plain)
            }
        }
    }

    // MARK: Buttons

    private var buttons: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array([WorkoutColors.red, .blue, .yellow, .green, .plain].enumerated()), id: \.offset) { _, colors in
                MainButton("Start") {}.workoutColors(colors)
            }
            MainButton("Start") {}.disabled(true)
            QuietButton("Build my own") {}
            QuietButton("Delete set", systemImage: "trash", role: .destructive, height: Theme.Size.quietButton) {}
            AdaptiveStack {
                TextButton("Add exercise", systemImage: "plus") {}
                TextButton("Swap", systemImage: "arrow.right.arrow.left", kind: .neutral) {}
                TextButton(verbatim: LTR.isolate("+30 s"), kind: .neutral) {}
            }
            .workoutColors(.red)
            HStack(spacing: 14) {
                RoundButton("Close", systemImage: "xmark") {}
                RoundButtonLabel(systemImage: "ellipsis", size: 60)
            }
        }
    }

    private var platesPage: some View {
        VStack(spacing: 24) {
            plates
            AdaptiveStack(spacing: 6) {
                PlateButton("Weight?", symbol: .pencil) {}.workoutColors(.green)
                PlateButton("Log set", ring: .full) {}.workoutColors(.plain)
            }
        }
    }

    private var plates: some View {
        AdaptiveStack(spacing: 6) {
            PlateButton("Log set") {}.workoutColors(.red)
            PlateButton("Log set", ring: .remaining(0.62)) {}.workoutColors(.blue)
            PlateButton("Next", symbol: .forward, ring: .full) {}.workoutColors(.yellow)
        }
    }

    // MARK: The parts of the workout

    private var numbers: some View {
        VStack(spacing: 26) {
            numbers("42.5", "10")
            numbers("102.5", "12")
            numbers("100", "100", unit: "s")
            numbers("–", "–", canDecrease: false)
            numbers(String(localized: "Body weight", bundle: .appLanguage), "8", weightUnit: "")
        }
    }

    private func numbers(_ weight: String, _ reps: String, weightUnit: String = "kg", unit: String = "reps", canDecrease: Bool = true) -> some View {
        SetNumbers(
            weight: .init(weight, unit: weightUnit, name: "Weight", spoken: weight, canDecrease: canDecrease),
            reps: .init(reps, unit: unit, name: "Repetitions", spoken: reps, canDecrease: canDecrease),
            onStep: { _, _ in }, onType: { _ in }
        )
    }

    private var chips: some View {
        VStack(alignment: .leading, spacing: 22) {
            SetLine("Set \(1) of \(3)") { Text(verbatim: "last time 40 kg × 12").foregroundStyle(Theme.sub) }
            SetLine(verbatim: "Set 1: 45 kg × 11, 2 more possible", isDone: true) { SetLineUndo("Undo set 1") {} }
            SetLine("How many more reps could you do?", isQuestion: true) { SetLineUndo("Undo set 1") {} }
            AnswerRow { _ in } onSkip: {}
            AnswerRow(chosen: 2...2) { _ in }
            AnswerRow(chosen: 1...2) { _ in }
            ChipsDemo(states: [.done(isUnanswered: false), .done(isUnanswered: true), .current, .waiting])
            ChipsDemo(states: [.done(isUnanswered: false), .done(isUnanswered: false), .done(isUnanswered: false), .done(isUnanswered: true),
                               .done(isUnanswered: false), .done(isUnanswered: false), .current, .waiting, .waiting])
            ExerciseBars(parts: [1, 1, 1.0 / 3, 0, 0, 0, 0], current: 2)
        }
        .workoutColors(.red)
    }

    // MARK: Lists

    static let weekDays: [WeekRow.Day] = [
        .init(id: UUID(), colors: .red, name: "Upper A", note: String(localized: "Workout or set is done", bundle: .appLanguage), state: .done, spoken: "Upper A, done"),
        .init(id: UUID(), colors: .blue, name: "Lower A", note: String(localized: "Today", bundle: .appLanguage), state: .today, spoken: "Lower A, today"),
        .init(id: UUID(), colors: .yellow, name: "Upper B", note: "Wed", state: .waiting, spoken: "Upper B, Wednesday"),
        .init(id: UUID(), colors: .green, name: "Lower B", note: "Thu", state: .waiting, spoken: "Lower B, Thursday"),
    ]

    private var week: some View {
        VStack(alignment: .leading, spacing: 30) {
            WeekRow(Self.weekDays) { _ in }.padding(.horizontal, Theme.Spacing.margin)
            WeekRow(Self.weekDays + Self.weekDays.map { day in
                var copy = day
                copy = .init(id: UUID(), colors: day.colors, name: day.name, note: day.note, state: day.state, spoken: day.spoken)
                return copy
            }) { _ in }
            .padding(.horizontal, Theme.Spacing.margin)
            Barbell([.init(colors: .red, isDone: true), .init(colors: .blue, isDone: true), .init(colors: .yellow, isDone: false), .init(colors: .green, isDone: false)])
                .frame(height: 230)
        }
        .padding(.top, 20)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ExerciseRow(Self.chestPress, name: "Chest Press Machine", second: "3 × 12") { RowChevron() }
            ExerciseRow(Self.shoulderPress, name: "Seated DB Shoulder Press", second: "Now, set 2 of 3", isCurrent: true)
            ExerciseRow(Self.visual("wide-grip-lat-pulldown"), name: "Wide Grip Lat Pulldown", second: "3 × 12")
            FactRow(verbatim: "15 of 16 workouts", second: "in the last 4 weeks")
            RowLine()
            FactRow("All exercises", value: "36", systemImage: "magnifyingglass")
        }
        .workoutColors(.red)
        .padding(.horizontal, Theme.Spacing.margin)
    }

    private static let sampleSets: [MuscleGroup: Int] = [
        .back: 11, .chest: 8, .sideDelts: 4, .shoulders: 5, .quads: 7, .hamstrings: 4, .biceps: 5, .triceps: 6, .calves: 3, .abs: 3, .glutes: 4,
    ]

    private var bodyMap: some View {
        VStack(spacing: 30) {
            BodyNumbers(sets: Self.sampleSets) {}
            WorkedMuscles()
                .frame(height: 240)
            BodyNumbersList(sets: BodyPart.sets(Self.sampleSets)).padding(.horizontal, Theme.Spacing.margin)
        }
    }

    private var hints: some View {
        VStack(alignment: .leading, spacing: 30) {
            UndoToast(message: String(localized: "\("Seated DB Shoulder Press") left out", bundle: .appLanguage)) {}
            SheetHeader("Machine taken?", second: "Same muscles, just for today.") {}
            EmptyHint("No history yet", more: "Finish a workout and your exercises appear here with charts and records.", action: "Start") {}
        }
    }

    // MARK: Type

    private var type: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(["42.5 kg × 10", "Upper A", "אימון רגליים", "ידיים, גב וכתפיים", "12 חזרות ב-45 ק״ג"].enumerated()), id: \.offset) { _, text in
                Text(verbatim: text).typeStyle(.title)
            }
            Group {
                Text(verbatim: "Seated DB Shoulder Press").typeStyle(.exerciseName)
                Text(verbatim: "Heading, ראש פרק").typeStyle(.heading)
                Text(verbatim: "Row title, כותרת שורה").typeStyle(.rowTitle)
                Text(verbatim: "Button, כפתור").typeStyle(.button)
                Text(verbatim: "Sentence, משפט רגיל עם עוד כמה מילים").typeStyle(.sentence)
                Text(verbatim: "Second line, שורה שנייה").typeStyle(.second).foregroundStyle(Theme.sub)
                Text(verbatim: "Small, קטן").typeStyle(.small).foregroundStyle(Theme.sub)
                Text(verbatim: "1:12").typeStyle(.timer)
                Text(verbatim: "80").typeStyle(.bigNumber)
                Text(verbatim: "104").typeStyle(.hugeNumber)
            }
            Text(verbatim: "A sentence that is balanced over two lines of about the same length.").typeStyle(.sentence).balanced()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var contrast: some View {
        VStack(alignment: .leading, spacing: 16) {
            WeekRow(Self.weekDays) { _ in }
            SetLine(verbatim: "Set 1: 45 kg × 11, 2 more possible", isDone: true) { SetLineUndo("Undo set 1") {} }
            ChipsDemo(states: [.done(isUnanswered: false), .done(isUnanswered: true), .current, .waiting])
            HStack {
                PlateStage(Self.chestPress, size: .workout.fitted(to: 200))
                PlateButton("Log set", ring: .remaining(0.62)) {}
            }
            FactRow(verbatim: "15 of 16 workouts", second: "in the last 4 weeks")
            TextButton("Add exercise", systemImage: "plus") {}
            MainButton("Start") {}
        }
        .workoutColors(.red)
        .padding(Theme.Spacing.margin)
    }
}

/// A row of chips that can be tapped: the tapped one becomes the current one.
private struct ChipsDemo: View {
    @State private var chips: [SetChip]

    init(states: [SetChip.State]) {
        _chips = State(initialValue: states.enumerated().map { index, state in
            SetChip(id: UUID(), mark: "\(index + 1)", state: state, spoken: "Set \(index + 1)")
        })
    }

    var body: some View {
        SetChipRow(chips) { id in
            for index in chips.indices {
                if chips[index].id == id { chips[index].state = .current } else if chips[index].state == .current { chips[index].state = .waiting }
            }
        } menu: { _ in
            Button {} label: { Text(verbatim: "Warm-up") }
            Button {} label: { Text(verbatim: "Drop set") }
        } add: {
            Button {} label: { Text(verbatim: "Another set") }
        }
    }
}

// MARK: - Screens from the drawings, made of the parts

/// 02-today.png
private struct TodayPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "Upper A").typeStyle(.title).padding(.top, 50)
                Text(verbatim: "7 exercises, about 50 minutes").typeStyle(.sentence).foregroundStyle(Theme.sub).padding(.top, 2)
                PlateStage(DesignGallery.chestPress, size: .today, progress: nil)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 38)
                Text(verbatim: "Chest Press goes up to 42.5 kg").typeStyle(.body).padding(.top, 26)
                Text(verbatim: "12 in every set last time, with reps to spare.").typeStyle(.reason).foregroundStyle(Theme.sub).padding(.top, 2)
                HStack(spacing: Theme.Spacing.xs) {
                    MainButton("Start") {}
                    RoundButtonLabel(systemImage: "ellipsis", size: 60)
                }
                .padding(.top, 20)
                WeekRow(DesignGallery.weekDays) { _ in }.padding(.top, 28)
            }
            .padding(.horizontal, Theme.Spacing.margin)
        }
        .workoutColors(.red)
    }
}

/// 12-workout-answered.png
private struct WorkoutGalleryPage: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            PlateStage(DesignGallery.shoulderPress, size: .workout).platePlace().padding(.top, 60)
            VStack(alignment: .leading, spacing: 0) {
                ExerciseBars(parts: [1, 1.0 / 3, 0, 0, 0, 0, 0], current: 1)
                Text(verbatim: "Seated DB Shoulder Press").typeStyle(.exerciseName).frame(width: 190, alignment: .leading).padding(.top, 60)
                Text(verbatim: "Do 12 in every set, then add weight.").typeStyle(.reason).foregroundStyle(Theme.sub).frame(width: 170, alignment: .leading)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                SetLine(verbatim: "Set 1: 45 kg × 11, 2 more possible", isDone: true) { SetLineUndo("Undo set 1") {} }
                ChipsDemo(states: [.done(isUnanswered: false), .current, .waiting]).padding(.top, 10)
                SetNumbers(
                    weight: .init("45", unit: "kg", name: "Weight", spoken: "45 kilograms"),
                    reps: .init("11", unit: "reps", name: "Repetitions", spoken: "11"), onStep: { _, _ in }, onType: { _ in }
                )
                .padding(.top, 16)
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: LTR.isolate("1:12")).typeStyle(.timer)
                        TextButton(verbatim: LTR.isolate("+30 s"), kind: .neutral) {}
                    }
                    Spacer()
                    PlateButton("Log set", ring: .remaining(0.62)) {}
                }
                .padding(.top, 24)
            }
            .padding(.horizontal, Theme.Spacing.margin)
        }
        .workoutColors(.red)
    }
}

/// 03-today-rest-day.png
private struct RestDayPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Rest day").typeStyle(.title).padding(.top, 50)
            Text(verbatim: "Two workouts done, two to go.").typeStyle(.sentence).foregroundStyle(Theme.sub)
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay {
            Barbell([.init(colors: .red, isDone: true), .init(colors: .blue, isDone: true), .init(colors: .yellow, isDone: false), .init(colors: .green, isDone: false)])
                .frame(height: 230)
        }
    }
}

private struct SteppersPage: View {
    @State private var sets = 3
    @State private var rest = 150

    var body: some View {
        VStack(spacing: 0) {
            StepperRow("Sets", value: "\(sets)", canDecrease: sets > 1) { sets += $0 }
            StepperRow("Rest", value: DurationText.clock(TimeInterval(rest)), canDecrease: rest > 0) { rest += $0 * 15 } onType: {}
            StepperRow("Weight", value: "2.5 kg", canDecrease: false) { _ in }
            StepperCapsule { sets += $0 }.frame(width: 190).padding(.top, 20)
        }
    }
}

/// The parts on a sheet: in dark mode other surfaces than on a page.
private struct SheetPage: View {
    @State private var isShown = true

    var body: some View {
        Color.clear.sheet(isPresented: $isShown) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetHeader("Machine taken?", second: "Same muscles, just for today.") {}
                    ExerciseRow(DesignGallery.chestPress, name: "Chest Press Machine", second: "3 × 12", pictureSize: 80) { RowChevron() }
                    RowLine()
                    StepperRow("Sets", value: "3") { _ in }
                    AnswerRow(chosen: 2...2) { _ in }
                    QuietButton("Build my own") {}
                    MainButton("Done") {}
                }
                .padding(Theme.Spacing.margin)
            }
            .background(Theme.page)
            .workoutColors(.red)
            .presentationDetents([.large])
        }
    }
}

private struct ColorsPage: View {
    private static var sets: [WorkoutColors] {
        var sets: [WorkoutColors] = [.plain]
        for hex in SeedData.defaultPlateColors {
            sets.append(WorkoutColors(hex: hex))
        }
        return sets
    }

    private func row(_ colors: WorkoutColors) -> some View {
        let fills: [Color] = [colors.disc, colors.rim, colors.waiting, colors.tint, colors.plate, colors.deep]
        let lines: [Color] = [colors.text, colors.edge, colors.printed, colors.muscle, colors.helper, colors.machine]
        let swatches: [Color] = fills + lines
        return HStack(spacing: 3) {
            ForEach(swatches.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 5).fill(swatches[index]).frame(height: 30)
            }
            WeekPlate(.done).workoutColors(colors)
            WeekPlate(.waiting).workoutColors(colors)
            Text(verbatim: "Aa").foregroundStyle(colors.onButton).padding(5).background(colors.button, in: Capsule())
            Text(verbatim: "9").foregroundStyle(colors.printed).padding(.horizontal, 5).background(colors.mark)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The plain colours, then the ten plate colours.
            ForEach(Self.sets.indices, id: \.self) { index in
                row(Self.sets[index])
            }
            HStack(spacing: 6) {
                ForEach(Array([Theme.surface, Theme.soft, Theme.soft2, Theme.line, Theme.chosenSegment, Theme.ink, Theme.sub, Theme.faint, Theme.destructive].enumerated()), id: \.offset) { _, color in
                    RoundedRectangle(cornerRadius: 8).fill(color).frame(height: 34)
                }
            }
        }
    }
}

/// Can one list have a tap, a swipe and hold-to-move? (docs/DESIGN.md 5: All exercises of the workout)
private struct MoveAndSwipePage: View {
    @State private var names = ["Chest Press Machine", "Seated DB Shoulder Press", "Wide Grip Lat Pulldown", "Seated Cable Row", "Cable Curl"]
    @State private var tapped = "–"

    var body: some View {
        List {
            Text(verbatim: "tapped=\(tapped)").accessibilityIdentifier("design.tapped").plainRow()
            Text(verbatim: "order=\(names.map { String($0.prefix(2)) }.joined(separator: ","))").accessibilityIdentifier("design.order").plainRow()
            ForEach(names, id: \.self) { name in
                Button { tapped = name } label: {
                    ExerciseRow(DesignGallery.chestPress, name: name, second: "3 × 12", isCurrent: name == "Seated Cable Row") { RowChevron() }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("design.row.\(name)")
                .plainRow()
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { names.removeAll { $0 == name } } label: { Text("Delete") }
                }
            }
            .onMove { names.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .workoutColors(.red)
    }
}

/// Every button of the parts counts its taps: what a test presses must do something.
private struct CallsPage: View {
    @State private var calls: [String] = []
    @State private var weight = 45.0

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(verbatim: "calls=\(calls.suffix(4).joined(separator: ","))").accessibilityIdentifier("design.calls")
                Text(verbatim: "weight=\(weight)").accessibilityIdentifier("design.weight")
                PlateButton("Log set") { calls.append("plate") }.accessibilityIdentifier("design.plate")
                AnswerRow { calls.append("answer\($0)") } onSkip: { calls.append("skip") }
                SetNumbers(
                    weight: .init(String(weight), unit: "kg", name: "Weight", spoken: "\(weight)"),
                    reps: .init("11", unit: "reps", name: "Repetitions", spoken: "11"),
                    onStep: { field, step in if field == .weight { weight += Double(step) * 2.5 } },
                    onType: { calls.append("type-\($0.rawValue)") }
                )
                UndoToast(message: "Set 2") { calls.append("undo") }
                Barbell([.init(colors: .red, isDone: true)]).frame(height: 160)
            }
            .padding(Theme.Spacing.margin)
        }
    }
}

/// Shows its content as with Increase Contrast.
private struct IncreasedContrast<Content: View>: UIViewControllerRepresentable {
    @ViewBuilder let content: Content

    func makeUIViewController(context: Context) -> UIHostingController<Content> {
        let controller = UIHostingController(rootView: content)
        controller.traitOverrides.accessibilityContrast = .high
        return controller
    }

    func updateUIViewController(_ controller: UIHostingController<Content>, context: Context) {}
}
private struct WorkedMuscles: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let colors = VisualColors(scheme, contrast, workout: .red)
        BodyMapPair(colors: colors, fills: DesignGallery.chestPress.focus.fills(colors))
    }
}
#endif
