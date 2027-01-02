import LiftCore
import LiftData
import SwiftUI

/// The page and the block on it, for a workout that has exercises.
///
/// The model is always one step ahead: it has saved before anything moves. What is on the page (``WorkoutPicture``) follows
/// when the colour covers it.
struct WorkoutPageView: View {
    let model: WorkoutModel

    @Environment(ActiveWorkoutCoordinator.self) private var coordinator: ActiveWorkoutCoordinator?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitchControlOn

    /// What is seen.
    @State private var shown: WorkoutPicture?
    @State private var turn: Task<Void, Never>?
    /// The set whose print is over: now its question may stand there.
    @State private var settledID: UUID?
    /// The answer of this set was tapped: its five keys stand again.
    @State private var askAgainID: UUID?
    /// "New best" on the colour while it covers the screen.
    @State private var showsBest = false
    /// The number of this set is on its way to its mark.
    @State private var landingID: UUID?
    /// The window of the rest is open for this set.
    @State private var windowID: UUID?
    @State private var isEditingWeight = false
    @State private var status: PageStatus?
    @State private var line: BlockLineContent?
    /// Counts the touches: what closes by itself starts to wait anew.
    @State private var touches = 0
    @State private var isFingerDown = false
    @State private var isBlockTouched = false

    private struct Settling: Hashable {
        var id: UUID?
        var isNew: Bool
    }

    private struct Waiting: Hashable {
        var touches: Int
        var isDown: Bool
        var isOpen: Bool
    }

    var body: some View {
        GeometryReader { proxy in
            // A phone with larger display: laid out 375 wide and drawn smaller.
            let zoom = min(1, proxy.size.width / WorkoutPlaces.leastWidth), insets = proxy.safeAreaInsets
            let block = PrintGeometry(
                width: proxy.size.width / zoom, height: (proxy.size.height + insets.top + insets.bottom) / zoom,
                top: insets.top / zoom, bottom: insets.bottom / zoom, isLargeText: dynamicTypeSize >= .xLarge
            )
            screen(WorkoutPlaces(block: block))
                .frame(width: block.width, height: proxy.size.height / zoom, alignment: .topLeading)
                .scaleEffect(zoom, anchor: .topLeading)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea(.keyboard)
    }

    private func screen(_ places: WorkoutPlaces) -> some View {
        let phase = phase, current = WorkoutPicture(model), picture = shown ?? current
        let marks = marks(of: picture, places, plain: picture.scene == .resting ? picture.printedID : landingID)
        return ZStack(alignment: .topLeading) {
            page(places, picture, phase)
                .frame(width: places.width, height: places.height, alignment: .topLeading)
                .offset(y: -places.block.top)
            block(places, picture, phase, marks)
            top(places, picture, phase)
                .frame(width: places.width, height: places.height, alignment: .topLeading)
                .offset(y: -places.block.top)
        }
        .onChange(of: current, initial: true) { old, new in follow(new, isNew: phase.printedSet?.isNew ?? false, was: old) }
        .task(id: Settling(id: phase.printedSet?.id, isNew: phase.printedSet?.isNew ?? false)) { await settle(phase.printedSet) }
        .task(id: Waiting(touches: touches, isDown: isFingerDown, isOpen: isEditingWeight || windowID != nil)) { await closeByItself() }
        .task(id: LineMoment(picture: picture, asks: question(phase) == .asking, late: model.lateLog, turns: model.newTurns?.causedBy)) {
            await followLine(asks: question(phase) == .asking)
        }
        .onChange(of: phase.scene) { _, _ in
            if case .lifting(.restOver) = phase { sayRestIsOver() }
            // The rest is over, or a set was saved: what was open for the one before closes.
            windowID = nil
            isEditingWeight = false
            askAgainID = nil
        }
        .onChange(of: isFingerDown || isBlockTouched) { _, isTouched in model.isTouched = isTouched }
        .onChange(of: phase.scene == .resting && !model.isListOpen && model.typing == nil, initial: true) { _, isSeen in
            RestTimerSystemFeedback.isSaidByTheWorkout = isSeen
        }
        .onDisappear {
            model.isTouched = false
            RestTimerSystemFeedback.isSaidByTheWorkout = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { coordinator?.minimise() }
        .accessibilityAction(.magicTap) {
            switch phase.scene {
            case .lifting: model.log(reps: model.dialReps)
            case .resting: model.startNow()
            case .full: break
            }
        }
    }

    // MARK: Below the block

    @ViewBuilder
    private func page(_ places: WorkoutPlaces, _ picture: WorkoutPicture, _ phase: PrintPhase) -> some View {
        ZStack(alignment: .topLeading) {
            FingerWatcher { touched(at: $0, places) } onChange: { isDown in
                if isDown {
                    isFingerDown = true
                } else {
                    // First the button under the finger does its work, then the picture may change.
                    Task { isFingerDown = false }
                }
            }
            if picture.scene == .lifting, let exercise = picture.exercise {
                figure(exercise, places.figure(hasStatus: status != nil, hasWeight: picture.weight != nil))
                    .id(exercise.entryID)
                    .transition(.opacity)
            }
            if picture.scene != .full {
                WorkoutPageTop(model: model, places: places, picture: picture, onUndo: undo)
                WorkoutStatusLine(model: model, places: places, picture: picture, status: $status)
            }
            if picture.scene == .resting, let id = picture.printedID {
                RestPage(
                    model: model, places: places, setID: id, question: question(phase), isSettled: settledID == id,
                    nextZone: picture.next == nil ? nil : places.nextZone(hasWeight: picture.weight != nil),
                    onAnswer: { answer($0, of: id) }, onAskAgain: { askAgainID = id }
                )
                .id(id)
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func figure(_ exercise: WorkoutPicture.Exercise, _ place: CGRect) -> some View {
        if let record = model.library[exercise.exerciseID] {
            ZStack {
                Color.clear
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 20).onEnded { drag in
                        // Down: the workout is put aside. Sideways belongs to the number.
                        if drag.translation.height >= 80, drag.translation.height > abs(drag.translation.width) * 1.3 { coordinator?.minimise() }
                    })
                PersonView(ExerciseVisual(record), height: place.height, maxWidth: place.width)
                    #if DEBUG
                    // `-body3d` or the switch of the trial in Settings: a slide on the body turns it, and its swipe down is this screen's.
                    .workoutBody3D { coordinator?.minimise() }
                    #else
                    .allowsHitTesting(false)
                    #endif
            }
            .frame(width: place.width, height: place.height)
            .onGlass(x: place.minX, y: place.minY)
        }
    }

    // MARK: The block

    private func block(_ places: WorkoutPlaces, _ picture: WorkoutPicture, _ phase: PrintPhase, _ marks: MarksLayout) -> some View {
        let restID = phase.scene == .resting ? phase.printedSet?.id : nil
        return PrintBlock(
            places.block, phase: phase, value: Binding { model.dialReps } set: { model.dialReps = $0 }, planned: model.plannedReps,
            in: 0...max(100, model.plannedReps), words: words(phase), landing: landing(places), clockStyle: windowID == nil ? .large : .small,
            isStill: model.isListOpen || scenePhase != .active, now: model.services.now,
            onCommit: { model.log(reps: $0) },
            onCorrect: { number in if let restID { model.correct(number, of: restID) } },
            onNumber: { if let restID { model.openPage(.changeSet(setID: restID)) } },
            // The clock may be the one of the exercise that is next, while two take turns.
            onClock: { windowID = windowID == nil ? model.restSetID : nil },
            onStartNow: { model.startNow() },
            onTouch: { isBlockTouched = $0 },
            onClockStep: { steps in if let clockID = model.restSetID { model.changeRest(by: steps * RestLimits.step, afterSet: clockID, always: false) } }
        ) {
            WeightLine(model: model, places: places, picture: picture, marks: marks, isEditing: $isEditingWeight)
        } line: { style in
            BlockLine(model: model, places: places, content: line, style: style)
        }
    }

    /// Where the workout stands. While the keys stand again the word under the number gives them its room.
    private var phase: PrintPhase {
        guard case .resting(var set, let rest) = model.printPhase, askAgainID == set.id else { return model.printPhase }
        set.caption = nil
        return .resting(set, rest: rest)
    }

    private func words(_ phase: PrintPhase) -> PrintWords {
        let set = model.currentSet, entry = model.currentEntry
        let weight = set.flatMap { $0.weightKg == nil ? nil : WorkoutWords.spokenWeight($0.weightKg, exercise: model.currentExercise, unit: model.unit) }
        let printed = phase.printedSet, number = printed.flatMap { model.location(ofSet: $0.id)?.number }
        return PrintWords(
            unit: { WorkoutText.repsUnit($0) }, action: WorkoutText.done(),
            dial: WorkoutText.spokenDone(set: set.flatMap { entry?.number(ofSet: $0.id) }, weight: weight),
            spokenNumber: { [planned = model.plannedReps] in WorkoutText.spokenReps($0, planned: planned) },
            printed: WorkoutText.spokenPrinted(set: number), rest: WorkoutText.rest(), spokenTime: { DurationText.spokenCountdown($0) },
            spokenPrinted: { WorkoutText.spokenPrintedValue($0, isBest: printed?.weight == .best) }, changeRest: WorkoutText.changeRest(),
            startNow: WorkoutText.startNow()
        )
    }

    private func sayRestIsOver() {
        guard isVoiceOverOn else { return }
        let set = model.currentSet, weight = set?.weightKg.map { WorkoutWords.spokenWeight($0, exercise: model.currentExercise, unit: model.unit) }
        let words = WorkoutText.restIsOver(next: set.flatMap { model.currentEntry?.number(ofSet: $0.id) }, weight: weight, reps: model.dialReps)
        AccessibilityNotification.Announcement(words).post()
    }

    private func marks(of picture: WorkoutPicture, _ places: WorkoutPlaces, plain: UUID?) -> MarksLayout {
        MarksLayout(
            picture.marks, width: places.width, y: places.block.marksRow, isRightToLeft: layoutDirection == .rightToLeft, plain: plain,
            unitWidth: { NumberFace.width(of: String($0)) }
        )
    }

    /// Where the printed number goes when its rest is over: to its mark, as the line will be then. Before another exercise it
    /// has none, and fades.
    private func landing(_ places: WorkoutPlaces) -> NumberPlace? {
        marks(of: WorkoutPicture(model), places, plain: nil).place(of: shown?.printedID)
    }

    // MARK: On top of it

    @ViewBuilder
    private func top(_ places: WorkoutPlaces, _ picture: WorkoutPicture, _ phase: PrintPhase) -> some View {
        ZStack(alignment: .topLeading) {
            if showsBest, let set = phase.printedSet { best(set, places) }
            if phase.scene == .resting, let windowID {
                RestWindow(model: model, places: places, setID: windowID)
                    .transition(.opacity.animation(.easeOut(duration: 0.14)))
            }
            if picture.scene == .lifting, phase.scene == .lifting, let hint = WorkoutHints.current(for: model), hint.place == .foot {
                FootHint(model: model, places: places, hint: hint)
                    .id(hint.id)
                    .transition(.opacity)
            }
            if phase.scene == .full, settledID == phase.printedSet?.id {
                WorkoutSummaryView(model: model, places: places, picture: picture, onUndo: undo)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.22), value: settledID)
        .animation(.easeOut(duration: 0.14), value: windowID)
    }

    private func best(_ set: PrintedSet, _ places: WorkoutPlaces) -> some View {
        let size = places.block.hitSize(unitWidth: NumberFace.width(of: String(set.number)))
        return Text(verbatim: WorkoutText.newBest())
            .font(.system(size: 26, weight: .semibold, design: .rounded))
            .foregroundStyle(PrintColors(WorkoutColors(hex: model.workout?.colorHex ?? "")).onBright)
            .frame(width: places.width, height: 32)
            .offset(y: places.block.hitRow + 0.364 * size + 14)
            .transition(.opacity.animation(.easeOut(duration: 0.08)))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    // MARK: What changes when

    /// The picture follows the model: at the hit of the colour when a set was just saved, else at once.
    private func follow(_ new: WorkoutPicture, isNew: Bool, was old: WorkoutPicture) {
        let seen = shown
        turn?.cancel()
        turn = nil
        guard let seen else {
            shown = new
            return
        }
        if isNew, new.scene != .lifting, seen.printedID != new.printedID || seen.scene == .lifting, !isStill {
            turn = Task {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0 : PrintMotion.rise))
                guard !Task.isCancelled else { return }
                // No fade: the colour is over all of it.
                shown = WorkoutPicture(model)
            }
            return
        }
        if seen.scene == .resting, new.scene == .lifting, !isStill, !reduceMotion, new.marks.contains(where: { $0.id == seen.printedID && $0.reps != nil }) {
            land(seen.printedID)
        }
        withAnimation(isStill ? nil : .easeOut(duration: 0.16)) { shown = new }
    }

    private var isStill: Bool { model.isListOpen || scenePhase != .active }

    /// The mark waits as a dash until the number has arrived.
    private func land(_ id: UUID?) {
        landingID = id
        Task {
            try? await Task.sleep(for: .seconds(PrintMotion.flight))
            if landingID == id { landingID = nil }
        }
    }

    private func settle(_ set: PrintedSet?) async {
        guard let set else {
            settledID = nil
            showsBest = false
            return
        }
        guard settledID != set.id else { return }
        settledID = nil
        if set.isNew, !isStill {
            if set.weight == .best, !reduceMotion {
                try? await Task.sleep(for: .seconds(PrintMotion.rise))
                guard !Task.isCancelled else { return }
                showsBest = true
                try? await Task.sleep(for: .seconds(set.weight.hold))
                showsBest = false
                try? await Task.sleep(for: .seconds(set.weight.settles - PrintMotion.rise - set.weight.hold))
            } else {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.3 : set.weight.settles))
            }
            guard !Task.isCancelled else { return }
        }
        settledID = set.id
        if isVoiceOverOn, model.printPhase.hasRest, model.question?.set.id == set.id {
            // After "Set 2 saved": it waits for that, and takes no focus.
            var words = AttributedString(WorkoutText.question())
            words.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(words).post()
        }
    }

    // MARK: The question

    private func question(_ phase: PrintPhase) -> RestQuestion {
        guard phase.hasRest, let id = phase.printedSet?.id, settledID == id else { return .none }
        if askAgainID == id || model.question?.set.id == id { return .asking }
        return model.location(ofSet: id)?.set.rir == nil ? .none : .answered
    }

    private func answer(_ number: Int, of id: UUID) {
        let old = model.location(ofSet: id)?.set.rir
        askAgainID = nil
        // The same key keeps the answer, also one between two keys. An open question has none yet.
        if model.question?.set.id != id, let old, min(4, Int(old)) == number { return }
        model.setAnswer(Double(number), of: id)
    }

    private func undo() {
        askAgainID = nil
        windowID = nil
        isEditingWeight = false
        model.undo()
    }

    // MARK: Fingers

    private func touched(at point: CGPoint, _ places: WorkoutPlaces) {
        touches += 1
        if windowID != nil, point.y < places.block.edge || point.y > places.block.windowChoiceTop + 50 { windowID = nil }
        if isEditingWeight, abs(point.y - places.weightRow) > 38 { isEditingWeight = false }
    }

    /// The window of the rest 6 seconds after the last touch, the weight 4. Not for somebody who looks for the buttons by
    /// ear or with one switch.
    private func closeByItself() async {
        guard isEditingWeight || windowID != nil, !isFingerDown, !isVoiceOverOn, !isSwitchControlOn else { return }
        let isSlow = LaunchEnvironment.isUITesting
        try? await Task.sleep(for: .seconds(isEditingWeight ? (isSlow ? 10 : 4) : isSlow ? 15 : 6))
        guard !Task.isCancelled else { return }
        isEditingWeight = false
        windowID = nil
    }

    // MARK: The line under the clock

    private struct LineMoment: Equatable {
        var picture: WorkoutPicture
        var asks: Bool
        var late: LateLog?
        var turns: UUID?
    }

    private func followLine(asks: Bool) async {
        while !Task.isCancelled {
            let new = BlockLineContent.current(model, asks: asks, staysLong: isVoiceOverOn)
            if new != line { line = new }
            // Without a line there is nothing to follow: a change of the model starts this anew.
            guard new != nil else { return }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }
}

extension PrintPhase {
    enum Scene: Equatable { case lifting, resting, full }

    var scene: Scene {
        switch self {
        case .lifting: .lifting
        case .resting: .resting
        case .full: .full
        }
    }

    /// A set without a rest is printed for a moment only: there is no time for its question.
    var hasRest: Bool {
        if case .resting(_, let rest) = self { rest.end > rest.start } else { false }
    }

    var printedSet: PrintedSet? {
        switch self {
        case .lifting: nil
        case .resting(let set, _), .full(let set): set
        }
    }
}

extension WorkoutModel {
    /// "Which weight?": the keypad for a set that was saved without one. The open sets of the exercise get it too.
    func typeWeight(ofDone setID: UUID) {
        openChange(of: setID)
        openKeypad()
    }

    /// "Done" of the keypad. In "Change a set" the number waits there for its own "Done".
    func keepTypedWeight() {
        #if DEBUG
        DialTrace.shared.note("kept")
        #endif
        finishTyping()
        if typing == nil, changing != nil, !isListOpen { saveChange() }
    }

    /// The cross of the keypad.
    func dropTypedWeight() {
        cancelTyping()
        if changing != nil, !isListOpen { cancelChange() }
    }
}
