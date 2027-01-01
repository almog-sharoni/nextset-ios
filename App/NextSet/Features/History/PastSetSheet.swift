import LiftCore
import LiftData
import SwiftUI

/// "Change a set" of a past workout: weight and repetitions first, which is what people come to correct; the kind of
/// set, the question and the half step behind "More about this set". "Save" writes everything, the cross nothing.
///
/// Identifiers for UI tests: `pastSet.sheet`, `pastSet.close`, `pastSet.notDone`, `pastSet.delete`, `pastSet.more`, inside it `pastSet.kind` and
/// `pastSet.kindLine`, the
/// parts' own (`setNumbers.weight|reps`, `answer.0…4`, `changeSet.half`), `pastSet.field`, `pastSet.save`.
struct PastSetSheet: View {
    let workoutID: UUID
    let setID: UUID

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var entry: WorkoutExerciseRecord?
    @State private var exercise: ExerciseRecord?
    @State private var original: SetRecord?
    @State private var draft: SetRecord?
    @State private var endOfWorkout: Date?
    @State private var typing: SetNumbers.Field?
    @State private var typed = ""
    @State private var saveFailed = false
    @State private var retry: () -> Void = {}
    @State private var showsMore = false

    private var unit: WeightUnit { settings.weightUnit }

    var body: some View {
        ScrollView {
            if let entry, let original, let draft {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    bar(original)
                    WorkoutHead(
                        exercise: exercise, title: WorkoutWords.setName(number: entry.number(ofSet: setID)),
                        titleStyle: .largeSheetTitle, second: exercise.map { LTR.isolate($0.name) } ?? "", size: 64
                    )
                    SetNumbers.make(draft, exercise: exercise, unit: unit) { step($0, by: $1) } onType: { startTyping($0) }
                    more(draft)
                }
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.m)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("pastSet.sheet")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let original { dock(original) }
        }
        .screenBackground()
        .presentationDetents([.large])
        .alert(Text(verbatim: typing == .reps
            ? String(localized: "Repetitions", bundle: .appLanguage, comment: "Name of the number of repetitions")
            : String(localized: "Weight of a set", bundle: .appLanguage, comment: "VoiceOver and keypad: the weight that is lifted in a set")), isPresented: Binding(
            get: { typing != nil }, set: { if !$0 { typing = nil } }
        )) {
            TextField(text: $typed) { Text(verbatim: "") }
                .keyboardType(typing == .reps ? .numberPad : .decimalPad)
                .accessibilityIdentifier("pastSet.field")
            Button { keepTyped() } label: {
                Text("Done", comment: "Button: close a sheet or dismiss a message")
            }
            Button(role: .cancel) {} label: {
                Text("Not now", comment: "Button: close a message without doing anything")
            }
        }
        .saveFailedAlert("Not saved", message: "Saving went wrong. Your other data is safe.", isPresented: $saveFailed) { retry() }
        .onAppear { load() }
    }

    // MARK: Parts

    private func bar(_ original: SetRecord) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            GlassButton(systemImage: "xmark", label: "Close", id: "pastSet.close") { dismiss() }
            Spacer(minLength: 0)
            if original.isDone {
                GlassTextButton("Not done", systemImage: "arrow.uturn.backward", id: "pastSet.notDone") {
                    store { $0.completedAt = nil }
                }
            }
            GlassTextButton("Delete set", systemImage: "trash", isDestructive: true, id: "pastSet.delete") { delete() }
        }
        .padding(.horizontal, -4)
    }

    /// One closed row that says the kind and the answer; opened, it holds what changes them.
    @ViewBuilder
    private func more(_ set: SetRecord) -> some View {
        Button { showsMore.toggle() } label: {
            HStack(spacing: Theme.Spacing.s) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("More about this set", comment: "Change a set: opens the kind of set and the question")
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: Self.summary(set))
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: showsMore ? "chevron.up" : "chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.sub)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityLabel(Text("More about this set", comment: "Change a set: opens the kind of set and the question"))
        .accessibilityValue(Text(verbatim: Self.summary(set)))
        .accessibilityIdentifier("pastSet.more")
        if showsMore {
            kinds(set)
            if let line = Self.kindLine(set.type) {
                Text(verbatim: line)
                    .typeStyle(.second)
                    .foregroundStyle(Theme.sub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("pastSet.kindLine")
            }
            if set.type != .warmup { answers(set) }
        }
    }

    /// "Normal \u{00B7} could do 2 more". A warm-up has no answer.
    static func summary(_ set: SetRecord, language: DisplayLanguage = .app) -> String {
        let answer = set.type == .warmup ? nil : PastSetWords.answer(set.rir, language: language)
        return [set.type.displayName(in: language), answer].compactMap { $0 }.joined(separator: HistoryText.separator)
    }

    /// What the chosen kind means, for the two that need saying.
    static func kindLine(_ type: SetType, language: DisplayLanguage = .app) -> String? {
        switch type {
        case .drop:
            String(localized: "Less weight, no pause", bundle: language.bundle, comment: "Change a set: what a drop set is")
        case .failure:
            String(localized: "No further rep was possible", bundle: language.bundle, comment: "Change a set: what to failure means")
        case .warmup, .working:
            nil
        }
    }

    @ViewBuilder
    private func kinds(_ set: SetRecord) -> some View {
        let picker = Picker(selection: Binding(get: { set.type }, set: { draft?.type = $0 })) {
            ForEach(SetKind.allCases) { Text($0.title).tag($0.type) }
        } label: { Text("Kind of set", comment: "VoiceOver: warm-up, normal, drop set or to failure") }
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                picker.pickerStyle(.menu)
            } else {
                picker.pickerStyle(.segmented).controlSize(.large)
            }
        }
        .accessibilityIdentifier("pastSet.kind")
    }

    private func answers(_ set: SetRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How many more reps could you do?", comment: "Question after a set")
                .typeStyle(.reason)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.ink)
            AnswerRow(chosen: AnswerChoice.range(of: set.rir)) { answer in
                // A tap on the chosen one takes it back.
                draft?.rir = AnswerChoice.range(of: set.rir) == answer...answer ? nil : Double(answer)
            }
            if let rir = set.rir, rir < 4 {
                HalfToggle(low: Int(rir), isOn: rir != rir.rounded(.down)) { isHalf in
                    draft?.rir = rir.rounded(.down) + (isHalf ? 0.5 : 0)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func dock(_ original: SetRecord) -> some View {
        let save = PlateButton("Save") { store { _ in } }
            .accessibilityIdentifier("pastSet.save")
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                save
            } else {
                ZStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Was", comment: "Change a set: above the old weight and repetitions").foregroundStyle(Theme.sub)
                        Text(verbatim: WorkoutWords.result(of: original, exercise: exercise, unit: unit))
                    }
                    .typeStyle(.second)
                    .foregroundStyle(Theme.ink)
                    .accessibilityElement(children: .combine)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    save
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.vertical, Theme.Spacing.xs)
        .frame(maxWidth: .infinity)
        .background(Theme.page)
    }

    // MARK: Numbers

    private func step(_ field: SetNumbers.Field, by steps: Int) {
        guard let set = draft, let entry else { return }
        switch field {
        case .weight:
            if let weight = WorkoutLogic.steppedWeight(set.weightKg, steps: steps, stepKg: entry.stepKg, unit: unit) { draft?.weightKg = weight }
        case .reps:
            if let reps = WorkoutLogic.steppedReps(set.reps, steps: steps, repMin: entry.repMin) { draft?.reps = reps }
        }
    }

    private func startTyping(_ field: SetNumbers.Field) {
        typed = field == .weight
            ? draft?.weightKg.map { Formatting.weight(kilograms: $0, in: unit) } ?? ""
            : draft?.reps.map(String.init) ?? ""
        typing = field
    }

    private func keepTyped() {
        let text = typed.trimmingCharacters(in: .whitespaces)
        // An emptied field is an unknown value, never 0.
        switch typing {
        case .weight:
            if text.isEmpty { draft?.weightKg = nil }
            else if let value = NumberInput.kilograms(text, unit: unit), value >= 0 { draft?.weightKg = value }
        case .reps:
            if text.isEmpty { draft?.reps = nil }
            else if let value = NumberInput.decimal(text), value >= 0, value <= Double(WorkoutLogic.maximumReps) { draft?.reps = Int(value) }
        case nil: break
        }
        typing = nil
    }

    // MARK: Store

    /// Writes the draft and closes. A set with new numbers counts as done.
    private func store(_ change: @escaping (inout SetRecord) -> Void) {
        guard var new = draft, let original else { return }
        if !new.isDone { new.completedAt = endOfWorkout ?? services.now() }
        change(&new)
        guard new != original else { return dismiss() }
        do {
            _ = try services.workouts.updateSet(setID, in: workoutID, now: services.now()) {
                $0.type = new.type
                $0.weightKg = new.weightKg
                $0.reps = new.reps
                $0.rir = new.rir
                $0.completedAt = new.completedAt
            }
            dismiss()
        } catch {
            retry = { store(change) }
            saveFailed = true
        }
    }

    private func delete() {
        do {
            _ = try services.workouts.removeSet(setID, in: workoutID, now: services.now(), undo: services.undo)
            dismiss()
        } catch {
            retry = delete
            saveFailed = true
        }
    }

    private func load() {
        guard draft == nil else { return }
        do {
            let workout = try services.workouts.workout(id: workoutID)
            endOfWorkout = workout?.endedAt
            entry = workout?.exercises.first { $0.sets.contains { $0.id == setID } }
            exercise = try entry.flatMap { try services.exercises.exercise(id: $0.exerciseID) }
            original = entry?.sets.first { $0.id == setID }
            draft = original
        } catch {
            retry = load
            saveFailed = true
        }
    }
}
