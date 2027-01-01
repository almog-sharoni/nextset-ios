import LiftCore
import LiftData
import SwiftUI

/// The open workout: one exercise, one button (docs/DESIGN.md 5).
struct WorkoutScreen: View {
    @Bindable var model: WorkoutModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            content
                .phoneSizeForTests()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .screenBackground()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(item: $model.howTo) { ExerciseDetailView(exerciseID: $0) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("screen.workout")
        }
        .keepsScreenAwake()
        .workoutColors(WorkoutColors(hex: model.workout?.colorHex ?? ""))
        .sheet(item: $model.sheet, onDismiss: { model.sheetClosed() }) {
            WorkoutSheetView(sheet: $0, model: model).onAppear { model.sheetAppeared() }
        }
        .alert(
            Text(verbatim: model.failure?.title ?? ""),
            isPresented: Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } }),
            presenting: model.failure
        ) { failure in
            Button(action: failure.retry) {
                Text("Try again", comment: "Button of an error message")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: { _ in
            Text("Saving went wrong. Your other sets are safe.", comment: "Message: a change in the workout was not saved")
        }
        .alert(Text("Discard this workout?", comment: "Question before the open workout is deleted"), isPresented: $model.asksToDiscard) {
            Button(role: .destructive) { model.discard() } label: {
                Text("Discard workout", comment: "Button: delete the open workout")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        } message: {
            Text(verbatim: discardMessage)
        }
        .alert(Text("Why this weight", comment: "Menu entry and title: the reason for today's weight"), isPresented: $model.showsReason) {
            Button(role: .cancel) {} label: { Text("OK", comment: "Button: dismiss an alert") }
        } message: {
            Text(verbatim: model.reason ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.keepTypedInBackground() }
        }
    }

    @ViewBuilder
    private var content: some View {
        ZStack {
            if model.typing != nil {
                WorkoutTypingView(model: model).transition(.opacity)
            } else if model.changing != nil {
                ChangeSetView(model: model).transition(.opacity)
            } else if model.entries.isEmpty {
                EmptyWorkoutView(model: model)
            } else if dynamicTypeSize.isAccessibilitySize {
                WorkoutLargeTextView(model: model)
            } else {
                WorkoutStageView(model: model)
            }
        }
        .animation(Theme.Motion.appear(reduceMotion: reduceMotion), value: model.typing == nil)
        .animation(Theme.Motion.appear(reduceMotion: reduceMotion), value: model.changing == nil)
    }

    private var discardMessage: String {
        let count = model.countedSets.done
        switch count {
        case 0 where model.hasDoneWarmup:
            return String(localized: "The warm-up will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted: only a warm-up is done")
        case 0 where model.hasSomethingToSave:
            return String(localized: "The walk or run will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted: no set is done")
        case 0: return String(localized: "Nothing is ticked yet.", bundle: .appLanguage, comment: "Question before the open workout is deleted: no set is done")
        case 1: return String(localized: "1 set will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted")
        default: return String(localized: "\(count) sets will be deleted.", bundle: .appLanguage, comment: "Question before the open workout is deleted")
        }
    }
}

/// A workout without an exercise: "Train without a plan", or everything was left out.
private struct EmptyWorkoutView: View {
    let model: WorkoutModel

    @State private var didOffer = false

    var body: some View {
        VStack(spacing: Theme.Spacing.l) {
            WorkoutTopBar(model: model)
            Spacer()
            EmptyHint("What are we training?", action: "Add exercise") { model.openSheet(.addExercise) }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .onAppear {
            // "Train without a plan" opens the library at once.
            guard !didOffer, model.workout?.cardio.isEmpty == true, model.workout?.planDayID == nil else { return }
            didOffer = true
            model.openSheet(.addExercise)
        }
    }
}

// MARK: - The screen of one exercise

/// Everything has its place in every state (`WorkoutLayout`).
struct WorkoutStageView: View {
    let model: WorkoutModel

    @Environment(ActiveWorkoutCoordinator.self) private var coordinator: ActiveWorkoutCoordinator?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title2) private var textScale: CGFloat = 1
    @AccessibilityFocusState private var isQuestionFocused: Bool

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let height = geometry.size.height + insets.top + insets.bottom
            let layout = layout(height: height, insets: insets)
            ZStack(alignment: .topLeading) {
                ExerciseBars(parts: model.entries.map(progress), current: model.currentIndex)
                    .place(layout.progress)
                if let entry = model.currentEntry {
                    ZStack(alignment: .topLeading) {
                        exercisePart(entry, layout)
                    }
                    .id(entry.id)
                    .transition(SlideTransition(model: model, isRightToLeft: layoutDirection == .rightToLeft, isStill: reduceMotion))
                }
                WorkoutDock(model: model, width: geometry.size.width).place(layout.dock)
                // Above the stage, so that nothing takes its taps.
                WorkoutTopBar(model: model).padding(.horizontal, -4).place(layout.bar)
                    .accessibilitySortPriority(-1)
            }
            .animation(Theme.Motion.exerciseChange(reduceMotion: reduceMotion), value: model.entryID)
            .frame(width: geometry.size.width, height: height, alignment: .topLeading)
            .offset(y: -insets.top)
        }
        .ignoresSafeArea(.keyboard)
        .onChange(of: model.question?.set.id) { _, id in
            if id != nil { isQuestionFocused = true }
        }
    }

    private func layout(height: CGFloat, insets: EdgeInsets) -> WorkoutLayout {
        let layout = WorkoutLayout(height: height, safeTop: insets.top, safeBottom: insets.bottom)
        return dynamicTypeSize > .xLarge ? layout.forLargerText() : layout
    }

    private func progress(_ entry: WorkoutExerciseRecord) -> Double {
        let sets = entry.countedSets
        return sets.isEmpty ? 0 : Double(sets.count(where: \.isDone)) / Double(sets.count)
    }

    @ViewBuilder
    private func exercisePart(_ entry: WorkoutExerciseRecord, _ layout: WorkoutLayout) -> some View {
        stage(entry, layout)
        texts(entry, layout)
        if let offer = model.offer {
            OfferButton(offer: offer, unit: model.unit) { model.take(offer) }
                .place(layout.offer)
        }
        SwapAndSeat(model: model, entry: entry).place(layout.swap)
        WorkoutLine(model: model).place(layout.line)
            .accessibilityFocused($isQuestionFocused)
            .accessibilitySortPriority(4)
        Group {
            if model.question != nil {
                AnswerRow { model.answer($0) } onSkip: { model.answer(nil) }
                    .transition(reduceMotion ? .opacity : .offset(y: 8).combined(with: .opacity))
            } else {
                WorkoutSetChips(model: model)
                    .transition(.opacity)
            }
        }
        .place(layout.row)
        .animation(Theme.Motion.appear(reduceMotion: reduceMotion), value: model.question?.set.id)
        .accessibilitySortPriority(3)
        if model.isAllDone {
            AllDone(model: model).place(layout.numbers + (layout.isCompact ? 8 : 32))
                .accessibilitySortPriority(2)
        } else {
            WorkoutNumbers(model: model, scale: layout.numberScale).place(layout.numbers)
                .accessibilitySortPriority(2)
        }
    }

    private func stage(_ entry: WorkoutExerciseRecord, _ layout: WorkoutLayout) -> some View {
        ZStack(alignment: .topLeading) {
            PlateStage(model.exercise(entry).map { ExerciseVisual($0) }, size: layout.stageSize)
                .platePlace(leading: WorkoutLayout.plateLeading)
                .padding(.top, layout.plateCentre - layout.plate / 2)
                #if DEBUG
                // `-body3d`: the 3D body takes the finger; its swipe down is this screen's.
                .environment(\.bodyStage, LaunchEnvironment.options.body3D.map { options in BodyStage3D(options: options) { coordinator?.minimise() } })
                .allowsHitTesting(LaunchEnvironment.options.body3D != nil)
                .zIndex(LaunchEnvironment.options.body3D != nil ? 1 : 0)
                #else
                .allowsHitTesting(false)
                #endif
            if LaunchEnvironment.options.body3D != nil { BodyTraceText() }
            Color.clear
                .frame(height: max(0, layout.swap - layout.progress - 10))
                .contentShape(.rect)
                .gesture(drag)
                .onLongPressGesture { model.howTo = entry.exerciseID }
                .padding(.top, layout.progress + 10)
                .accessibilityHidden(true)
        }
    }

    /// Sideways: the exercise before or after. Down: the workout is put aside.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                let x = value.translation.width * (layoutDirection == .rightToLeft ? -1 : 1), y = value.translation.height
                if abs(x) > 50, abs(x) > abs(y) * 1.3 {
                    model.swipe(x < 0 ? 1 : -1)
                } else if y > 90, y > abs(x) * 1.3 {
                    coordinator?.minimise()
                }
            }
    }

    @ViewBuilder
    private func texts(_ entry: WorkoutExerciseRecord, _ layout: WorkoutLayout) -> some View {
        let name = model.exercise(entry)?.name ?? WorkoutWords.missingExercise
        let fit = ExerciseNameFit(name, width: 170, isCompact: layout.isCompact, scale: textScale)
        let hasOffer = model.offer != nil
        VStack(alignment: .leading, spacing: layout.isCompact ? 4 : 8) {
            Text(verbatim: LTR.isolate(name))
                .typeStyle(fit.style)
                .foregroundStyle(Theme.ink)
                .lineLimit(fit.lines)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("workout.exerciseName")
                .accessibilityAction(named: Text("Next exercise", comment: "VoiceOver action")) { model.swipe(1) }
                .accessibilityAction(named: Text("Previous exercise", comment: "VoiceOver action")) { model.swipe(-1) }
                .accessibilityAction(named: Text("How to do it, past results", comment: "Menu entry: opens the screen of the exercise")) { model.howTo = entry.exerciseID }
            if let reason = reasonText, !(layout.isCompact && hasOffer && fit.lines > 1) {
                WorkoutReason(text: reason, isEasyDay: model.isEasyDay, isCompact: layout.isCompact)
                    .frame(width: layout.isCompact ? 150 : 158, alignment: .leading)
            }
        }
        .frame(width: 170, height: max(0, (hasOffer ? layout.offer : layout.swap) - layout.name - 2), alignment: .topLeading)
        .multilineTextAlignment(.leading)
        .allowsHitTesting(false)
        .place(layout.name)
        .accessibilitySortPriority(5)
    }

    private var reasonText: String? {
        if model.isAllDone { return String(localized: "The last one.", bundle: .appLanguage, comment: "Workout: every set of every exercise is done") }
        return model.reason
    }
}

/// The largest way to set the name of an exercise beside the plate: 26 in two lines, 22 in two, 22 in three, then cut.
struct ExerciseNameFit {
    let style: TypeStyle
    let lines: Int

    init(_ name: String, width: CGFloat, isCompact: Bool, scale: CGFloat) {
        let large = Self.lineCount(name, size: TypeStyle.exerciseName.size * scale, width: width)
        if !isCompact, large <= 2 {
            style = .exerciseName
            lines = large
        } else {
            style = .longExerciseName
            lines = min(3, Self.lineCount(name, size: TypeStyle.longExerciseName.size * scale, width: width))
        }
    }

    static func lineCount(_ text: String, size: CGFloat, width: CGFloat) -> Int {
        let system = UIFont.systemFont(ofSize: size, weight: .medium)
        let font = system.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? system
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: width - 1, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil
        )
        return max(1, Int((bounds.height / font.lineHeight).rounded()))
    }
}

/// Comes in from one side and leaves to the other; asks the model for the side when it moves.
private struct SlideTransition: Transition {
    let model: WorkoutModel
    let isRightToLeft: Bool
    let isStill: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        let side: CGFloat = phase == .willAppear ? 1 : phase == .didDisappear ? -1 : 0
        content
            .offset(x: isStill ? 0 : side * 70 * CGFloat(model.direction) * (isRightToLeft ? -1 : 1))
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension View {
    /// Puts a view at a distance from the top edge of the screen, between the margins.
    func place(_ y: CGFloat) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.top, y)
    }
}
