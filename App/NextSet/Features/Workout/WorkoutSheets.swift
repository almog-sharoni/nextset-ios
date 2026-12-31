import LiftCore
import LiftData
import SwiftUI

/// The sheets of the open workout.
struct WorkoutSheetView: View {
    let sheet: WorkoutSheet
    let model: WorkoutModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch sheet {
            case .exercises:
                WorkoutExercisesSheet(model: model)
                    .presentationDetents([.large])
            case .addExercise:
                ExercisePickerSheet(title: "Add exercise") { model.addExercise($0.id) }
            case .swap(let entryID):
                SwapSheet(model: model, entryID: entryID)
                    .presentationDetents([.height(700), .large])
            case .notes(let entryID):
                NoteAndSeatSheet(model: model, entryID: entryID)
                    .presentationDetents([.large])
            case .cardio(let cardioID):
                WalkRunSheet(workoutID: model.workoutID, editing: cardioID.flatMap { id in model.workout?.cardio.first { $0.id == id } }) { model.load() }
            case .end:
                EndSheet(model: model)
            }
        }
        .workoutColors(WorkoutColors(hex: model.workout?.colorHex ?? ""))
    }
}

// MARK: - All exercises [17]

/// Tap goes there; hold and drag moves a row; a swipe takes it out.
struct WorkoutExercisesSheet: View {
    let model: WorkoutModel

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @State private var isAdding = false
    @State private var editedCardio: CardioRecord?
    @AppStorage("workoutListHintSeen", store: AppGroup.userDefaults) private var isHintSeen = false
    /// The hint stays while the sheet is open for the first time.
    @State private var showsHint = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(verbatim: LTR.isolate(model.workout?.name ?? ""), second: progress) { dismiss() }
                .padding(.horizontal, Theme.Spacing.margin)
            List {
                ForEach(model.entries) { entry in
                    row(entry)
                        .plainRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { model.leaveOut(entry.id) } label: {
                                Label { Text("Leave out", comment: "Swipe on an exercise of the workout: takes it out") } icon: { Image(systemName: "xmark") }
                            }
                        }
                }
                .onMove { model.move(fromOffsets: $0, toOffset: $1) }
                if showsHint {
                    Text("Hold a row to move it. Swipe to take it out.", comment: "Hint under the exercises of the workout, shown once")
                        .typeStyle(.small)
                        .foregroundStyle(Theme.sub)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .plainRow()
                }
                ForEach(model.workout?.cardio ?? []) { cardio in
                    cardioRow(cardio)
                        .plainRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) { model.deleteCardio(cardio.id) } label: {
                                Label { Text("Delete", comment: "Button: delete this entry") } icon: { Image(systemName: "trash") }
                            }
                        }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 12, for: .scrollContent)
            .accessibilityIdentifier("workout.exercises")
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            QuietButton("Add exercise", systemImage: "plus", height: Theme.Size.quietButton) { isAdding = true }
                .accessibilityIdentifier("workout.addExercise")
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.xs)
                .background(Theme.page)
        }
        // Above the button, over everything: its shadow is not cut.
        .undoToastHost(bottomClearance: Theme.Size.quietButton + 2 * Theme.Spacing.xs)
        .screenBackground()
        .onAppear {
            showsHint = !isHintSeen && model.entries.count > 1
            isHintSeen = true
        }
        .sheet(isPresented: $isAdding) {
            ExercisePickerSheet(title: "Add exercise") { exercise in
                model.addExercise(exercise.id)
                isAdding = false
                dismiss()
            }
        }
        .sheet(item: $editedCardio) { WalkRunSheet(workoutID: model.workoutID, editing: $0) { model.load() } }
    }

    private var progress: String {
        let count = model.countedSets
        let minutes = WorkoutWords.minuteCount(WorkoutWords.minutes(of: model.workout?.elapsed(at: services.now()) ?? 0))
        let sets = String(localized: "\(count.done) of \(count.all) sets done", bundle: .appLanguage, comment: "VoiceOver: progress of an exercise in the workout, for example 2 of 3 sets done")
        return String(localized: "\(sets), \(minutes)", bundle: .appLanguage, comment: "Joins two parts of a line")
    }

    private func row(_ entry: WorkoutExerciseRecord) -> some View {
        let exercise = model.exercise(entry), isCurrent = entry.id == model.entryID
        return Button {
            model.go(to: entry.id)
            dismiss()
        } label: {
            WorkoutExerciseRow(entry: entry, exercise: exercise, isCurrent: isCurrent, currentSet: isCurrent ? model.currentSet : nil, unit: settings.weightUnit)
        }
        .buttonStyle(.plain)
        .accessibilityAction(named: Text("Move up", comment: "VoiceOver action")) { model.move(entry.id, up: true) }
        .accessibilityAction(named: Text("Move down", comment: "VoiceOver action")) { model.move(entry.id, up: false) }
        .accessibilityAction(named: Text("Leave out", comment: "Swipe on an exercise of the workout: takes it out")) { model.leaveOut(entry.id) }
        .accessibilityIdentifier("workout.exercise.\((model.entries.firstIndex { $0.id == entry.id } ?? 0) + 1)")
    }

    private func cardioRow(_ cardio: CardioRecord) -> some View {
        Button { editedCardio = cardio } label: {
            HStack(spacing: 14) {
                Image(systemName: CardioSymbol.name(of: cardio.type))
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 54, height: 54)
                    .background(Theme.soft, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: CardioType.displayName(ofStoredType: cardio.type)).typeStyle(.body).foregroundStyle(Theme.ink)
                    Text(verbatim: cardio.minutes.map { WorkoutWords.minuteCount(Int($0.rounded())) } ?? Formatting.blank)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .frame(minHeight: 68)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("workout.cardioRow")
    }
}

/// An exercise in the list: done, now, or what is planned.
struct WorkoutExerciseRow: View {
    let entry: WorkoutExerciseRecord
    let exercise: ExerciseRecord?
    let isCurrent: Bool
    let currentSet: SetRecord?
    let unit: WeightUnit

    @Environment(\.workoutColors) private var colors

    private var isDone: Bool { !entry.sets.isEmpty && !entry.hasOpenSets }

    var body: some View {
        AdaptiveStack(spacing: 14) {
            if let exercise { PersonCircle(ExerciseVisual(exercise), size: 54, isCurrent: isCurrent) }
            HStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: exercise.map { LTR.isolate($0.name) } ?? WorkoutWords.missingExercise)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: second)
                        .typeStyle(.second)
                        .fontWeight(isCurrent && !isDone ? .medium : .regular)
                        .foregroundStyle(isCurrent && !isDone ? colors.text : Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(colors.text)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: Theme.Size.row)
        .padding(.horizontal, isCurrent ? 10 : 0)
        .background {
            if isCurrent { RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous).fill(colors.tint) }
        }
        .padding(.horizontal, isCurrent ? -10 : 0)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var second: String {
        let sets = entry.countedSets, done = sets.count(where: \.isDone)
        if isDone {
            return done == 1
                ? String(localized: "1 set done", bundle: .appLanguage, comment: "An exercise of the workout that is finished")
                : String(localized: "\(done) sets done", bundle: .appLanguage, comment: "An exercise of the workout that is finished")
        }
        if isCurrent, let currentSet {
            guard let number = entry.number(ofSet: currentSet.id) else {
                return String(localized: "Now, warm-up", bundle: .appLanguage, comment: "The exercise on screen in the list of the workout")
            }
            return String(localized: "Now, set \(number) of \(sets.count)", bundle: .appLanguage, comment: "The exercise on screen in the list of the workout")
        }
        if done > 0 {
            return String(localized: "\(done) of \(sets.count) sets done", bundle: .appLanguage, comment: "VoiceOver: progress of an exercise in the workout, for example 2 of 3 sets done")
        }
        guard let first = sets.first else { return "" }
        let result = WorkoutWords.result(of: first, exercise: exercise, unit: unit)
        return exercise?.loadType == .perHand && first.weightKg != nil
            ? String(localized: "\(result), each hand", bundle: .appLanguage, comment: "Weight and repetitions of an exercise with a weight in each hand")
            : result
    }
}

// MARK: - Swap [20]

/// The same muscle first, with the last result. A tap swaps at once; the plan stays as it is.
struct SwapSheet: View {
    let model: WorkoutModel
    let entryID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [SwapCandidate] = []
    @State private var isShowingAll = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SheetHeader(title, second: "Same muscles, just for today.") { dismiss() }
                    if model.isEasyDay {
                        HStack(spacing: Theme.Spacing.xs) {
                            Image(systemName: "leaf")
                            Text("Floor exercises are hidden today.", comment: "Swap list on an easy day")
                        }
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                        .padding(.top, 10)
                    }
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, candidate in
                        Button {
                            model.swap(entryID, with: candidate.id)
                            dismiss()
                        } label: { row(candidate) }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("swap.\(index + 1)")
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, Theme.Spacing.margin)
            }
            QuietButton("All exercises", systemImage: "magnifyingglass", height: Theme.Size.quietButton) { isShowingAll = true }
                .accessibilityIdentifier("swap.all")
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.xs)
        }
        .screenBackground()
        .task {
            candidates = (try? model.services.workouts.swapCandidates(forExercise: entryID, in: model.workoutID)) ?? []
        }
        .sheet(isPresented: $isShowingAll) {
            ExercisePickerSheet(title: "Swap", excluding: Set(model.entries.map(\.exerciseID))) { exercise in
                model.swap(entryID, with: exercise.id)
                isShowingAll = false
                dismiss()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("swapSheet")
    }

    private var title: LocalizedStringResource {
        isMachine
            ? LocalizedStringResource("Machine taken?", comment: "Title of the list of other exercises")
            : LocalizedStringResource("Something else today?", comment: "Title of the list of other exercises, for dumbbells, barbell and body weight")
    }

    private var shown: [SwapCandidate] { WorkoutLogic.swapList(candidates) }

    private var isMachine: Bool {
        guard let entry = model.entries.first(where: { $0.id == entryID }), let exercise = model.exercise(entry) else { return true }
        switch exercise.equipment {
        case .machine, .cable, .smithMachine: return true
        default: return false
        }
    }

    private func row(_ candidate: SwapCandidate) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.m) {
            PersonCircle(ExerciseVisual(candidate.exercise), size: 80)
            HStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: LTR.isolate(candidate.exercise.name)).typeStyle(.rowTitle).foregroundStyle(Theme.ink)
                    Text(verbatim: last(candidate)).typeStyle(.second).foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 96)
        .contentShape(.rect)
    }

    private func last(_ candidate: SwapCandidate) -> String {
        guard let set = candidate.lastResult?.sets.first(where: { $0.weightKg != nil || $0.reps != nil }) else {
            return String(localized: "Not done yet", bundle: .appLanguage, comment: "An exercise that was never done")
        }
        let result = WorkoutWords.result(
            weightKg: set.weightKg, reps: set.reps, isBodyweight: candidate.exercise.equipment == .bodyweight,
            isHelp: candidate.exercise.loadType == .assistance, unit: model.unit
        )
        return String(localized: "Last time \(result)", bundle: .appLanguage, comment: "The last result of an exercise: Last time 40 kg × 14")
    }
}

// MARK: - Note and seat [22]

/// Three fields that save while typing.
struct NoteAndSeatSheet: View {
    let model: WorkoutModel
    let entryID: UUID?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.workoutColors) private var colors
    @State private var seat = ""
    @State private var note = ""
    @State private var workoutNote = ""
    @State private var isLoaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack(alignment: .top) {
                    SheetHeader(verbatim: String(localized: "Note and seat", bundle: .appLanguage, comment: "Menu entry and title of a sheet"), second: exerciseName)
                    Button { dismiss() } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
                            .typeStyle(.link)
                            .foregroundStyle(colors.text)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .background(Theme.soft, in: Capsule())
                    }
                    .buttonStyle(FadingButtonStyle())
                    .accessibilityIdentifier("notes.done")
                    .padding(.top, 20)
                }
                if let entry {
                    field("Seat or pin", hint: "Shown every time you do this exercise.", text: $seat, prompt: "", id: "notes.seat")
                        .onChange(of: seat) { _, text in if isLoaded { model.setSeat(text, of: entry.id) } }
                    field("Note for this exercise", text: $note, prompt: "", lines: 2...6, id: "notes.exercise")
                        .onChange(of: note) { _, text in if isLoaded { model.setNotes(text, of: entry.id) } }
                }
                field("Note for the workout", text: $workoutNote, prompt: String(localized: "How did it go?", bundle: .appLanguage, comment: "Shown in the empty field for the note of a workout"), lines: 3...8, id: "notes.workout")
                    .onChange(of: workoutNote) { _, text in if isLoaded { model.setWorkoutNotes(text) } }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        .onAppear {
            guard !isLoaded else { return }
            seat = entry.flatMap { $0.machine } ?? ""
            note = entry?.notes ?? ""
            workoutNote = model.workout?.notes ?? ""
            Task { isLoaded = true }
        }
    }

    private var entry: WorkoutExerciseRecord? { model.entries.first { $0.id == entryID } }

    private var exerciseName: String? { entry.flatMap(model.exercise).map { LTR.isolate($0.name) } }

    private func field(
        _ title: LocalizedStringResource, hint: LocalizedStringResource? = nil, text: Binding<String>, prompt: String, lines: ClosedRange<Int> = 1...1, id: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).typeStyle(.group).foregroundStyle(Theme.sub)
            TextField(text: text, axis: .vertical) { Text(verbatim: prompt) }
                .lineLimit(lines)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, 14)
                .frame(minHeight: 54)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
                .accessibilityLabel(Text(title))
                .accessibilityIdentifier(id)
            if let hint { Text(hint).typeStyle(.small).foregroundStyle(Theme.sub) }
        }
    }
}

// MARK: - End here? [25]

struct EndSheet: View {
    let model: WorkoutModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The sheet is as high as what it says.
    @State private var height: CGFloat = 330

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.s) {
                Text("End here?", comment: "Question before the workout ends with open sets")
                    .typeStyle(.largeSheetTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: message)
                    .typeStyle(.largeSentence)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .accessibilityIdentifier("end.message")
                VStack(spacing: 10) {
                    MainButton("Keep going") { dismiss() }
                        .accessibilityIdentifier("end.keepGoing")
                    if model.hasSomethingToSave {
                        quiet(saveTitle) { model.finish() }
                            .accessibilityIdentifier("end.save")
                    } else {
                        QuietButton("End without saving") { model.discard() }
                            .accessibilityIdentifier("end.withoutSaving")
                    }
                }
                .padding(.top, Theme.Spacing.m)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.top, 40)
            .padding(.bottom, Theme.Spacing.xs)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .screenBackground()
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(height)])
        .presentationDragIndicator(.visible)
    }

    private func quiet(_ title: LocalizedStringResource, action: @escaping () -> Void) -> some View { QuietButton(title, action: action) }

    private var message: String {
        let count = model.countedSets, open = count.all - count.done
        guard model.hasSomethingToSave else {
            return String(localized: "No set is ticked yet. There is nothing to save.", bundle: .appLanguage, comment: "End of a workout without a set")
        }
        guard count.done > 0 || !model.hasDoneWarmup else {
            return String(localized: "Only the warm-up is ticked, and only that is saved.", bundle: .appLanguage, comment: "End of a workout with a warm-up and no other set")
        }
        guard count.done > 0 else {
            return String(localized: "No set is ticked. Only the walk or run is saved.", bundle: .appLanguage, comment: "End of a workout with a walk or a run and no set")
        }
        let first = open == 1
            ? String(localized: "1 set is not ticked.", bundle: .appLanguage, comment: "End of a workout with open sets")
            : String(localized: "\(open) sets are not ticked.", bundle: .appLanguage, comment: "End of a workout with open sets")
        let second = count.done == 1
            ? String(localized: "Only the one you ticked is saved.", bundle: .appLanguage, comment: "End of a workout with open sets")
            : String(localized: "Only the \(count.done) you ticked are saved.", bundle: .appLanguage, comment: "End of a workout with open sets")
        return "\(first)\n\(second)"
    }

    private var saveTitle: LocalizedStringResource {
        switch model.countedSets.done {
        case 0: LocalizedStringResource("End and save", comment: "Button: ends the workout")
        case 1: LocalizedStringResource("End and save 1 set", comment: "Button: ends the workout and saves what is ticked")
        case let count: LocalizedStringResource("End and save \(count) sets", comment: "Button: ends the workout and saves what is ticked")
        }
    }
}
