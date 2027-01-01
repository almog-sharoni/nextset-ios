import LiftCore
import LiftData
import SwiftUI

/// "Change a set" (contract 5): the sets of the exercise as chips, weight and repetitions, the answer, the kind. "Done"
/// keeps everything as one step for Undo; so does going back or pulling the sheet down. There is no cross: Undo takes it
/// back.
struct ChangeSetView: View {
    let model: WorkoutModel
    /// A page of the sheet: leaving it keeps the changes, and it goes when the set is gone. `false`: the old screen shows it
    /// in its own place.
    var isPage = false
    /// The only page of the sheet.
    var isRoot = false
    /// Closes the sheet.
    var close: () -> Void = {}
    /// How high the page is, for the sheet that shows nothing else.
    var onHeight: (CGFloat) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let changing = model.changing,
               let entry = model.workout?.exercises.first(where: { $0.id == changing.entryID }) {
                content(changing, entry: entry)
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .overlay {
            // The keypad lies inside the page: no sheet over the sheet.
            if isPage, model.typing != nil {
                WorkoutTypingView(model: model).screenBackground()
            }
        }
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isRoot || model.typing != nil ? .hidden : .visible, for: .navigationBar)
        .onChange(of: model.changing == nil) { _, isGone in
            if isGone, isPage { leave() }
        }
        .onDisappear {
            guard isPage, model.changing != nil, model.failure == nil else { return }
            if model.typing != nil { model.finishTyping() }
            model.saveChange()
        }
    }

    private func leave() {
        if isRoot { close() } else { dismiss() }
    }

    private func content(_ changing: WorkoutModel.Changing, entry: WorkoutExerciseRecord) -> some View {
        let exercise = model.exercise(entry)
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                Text(verbatim: exercise.map { LTR.isolate($0.name) } ?? WorkoutWords.missingExercise)
                    .typeStyle(.sheetTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                chips(changing, entry: entry)
                VStack(spacing: Theme.Spacing.xs) {
                    weightRow(changing.draft, exercise: exercise)
                    repsRow(changing.draft)
                }
                followers(changing)
                question(changing.draft)
                kindRow(changing.draft)
                actions(changing, entry: entry)
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.top, isRoot ? Theme.Spacing.xl : Theme.Spacing.xs)
            .padding(.bottom, Theme.Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                onHeight(height + Theme.Size.mainButton + 2 * Theme.Spacing.xs)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MainButton("Done") { model.saveChange() }
                .accessibilityIdentifier("changeSet.save")
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.xs)
                .background(Theme.page)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("changeSet")
    }

    // MARK: The sets

    private func chips(_ changing: WorkoutModel.Changing, entry: WorkoutExerciseRecord) -> some View {
        ChipFlow() {
            ForEach(Array(entry.orderedSets.enumerated()), id: \.element.id) { index, set in
                let name = WorkoutWords.setName(number: entry.number(ofSet: set.id))
                let isChosen = set.id == changing.original.id
                if set.isDone {
                    Button { show(set.id) } label: { chip(name, isChosen: isChosen) }
                        .buttonStyle(FadingButtonStyle())
                        .accessibilityAddTraits(isChosen ? .isSelected : [])
                        .accessibilityIdentifier("changeSet.set.\(index + 1)")
                } else {
                    // A set that is still to do has no numbers to change yet: only its kind.
                    Menu {
                        Picker(selection: Binding(get: { set.type }, set: { model.setType($0, of: set.id) })) {
                            ForEach(SetKind.allCases) { Text($0.title).tag($0.type) }
                        } label: { Text(verbatim: WorkoutText.kindOfSet()) }
                    } label: { chip(name, isChosen: false, isOpen: true) }
                        .accessibilityIdentifier("changeSet.set.\(index + 1)")
                }
            }
        }
    }

    private func chip(_ name: String, isChosen: Bool, isOpen: Bool = false) -> some View {
        Text(verbatim: name)
            .typeStyle(isChosen ? .link : .body)
            .foregroundStyle(isChosen ? Theme.page : isOpen ? Theme.sub : Theme.ink)
            .lineLimit(1)
            .padding(.horizontal, Theme.Spacing.m)
            .frame(minHeight: 44)
            .background {
                if isChosen {
                    Capsule().fill(Theme.ink)
                } else if isOpen {
                    Capsule().strokeBorder(Theme.soft2, lineWidth: 1.5)
                } else {
                    Capsule().fill(Theme.soft)
                }
            }
    }

    /// Another done set: what was changed is kept first.
    private func show(_ setID: UUID) {
        guard setID != model.changing?.original.id else { return }
        model.saveChange()
        guard model.failure == nil else { return }
        model.openChange(of: setID)
    }

    // MARK: The numbers

    private func weightRow(_ draft: SetRecord, exercise: ExerciseRecord?) -> some View {
        let isBare = exercise?.equipment == .bodyweight && (draft.weightKg ?? 0) == 0
        return NumberRow(
            name: WorkoutText.weight(),
            value: isBare ? WorkoutWords.noWeight() : Formatting.weight(kilograms: draft.weightKg, in: model.unit),
            unit: isBare ? "" : WorkoutWords.unitLine(model.unit, load: exercise?.loadType ?? .total),
            spoken: WorkoutWords.spokenWeight(draft.weightKg, exercise: exercise, unit: model.unit),
            identifier: "changeSet.weight", canDecrease: (draft.weightKg ?? 0) > 0,
            onType: { model.openKeypad(.weight) }
        ) { model.step(.weight, by: $0) }
    }

    private func repsRow(_ draft: SetRecord) -> some View {
        NumberRow(
            name: String(localized: "Repetitions", bundle: .appLanguage, comment: "Name of the number of repetitions"),
            value: RepsText.value(draft.reps), unit: WorkoutText.repsUnit(draft.reps ?? 0), spoken: RepsText.spoken(draft.reps),
            identifier: "changeSet.reps", canDecrease: (draft.reps ?? 0) > 0, onType: nil
        ) { model.step(.reps, by: $0) }
    }

    @ViewBuilder
    private func followers(_ changing: WorkoutModel.Changing) -> some View {
        if let text = WorkoutWords.followers(model.changeFollowers, weightKg: changing.draft.weightKg, unit: model.unit) {
            HStack(spacing: Theme.Spacing.xs) {
                Text(verbatim: text)
                    .typeStyle(.reason)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .frame(maxWidth: .infinity, alignment: .leading)
                TextButton("Only this one", kind: .link) { model.changeOnlyThisOne() }
                    .accessibilityIdentifier("changeSet.onlyThis")
            }
            .frame(minHeight: 44)
        }
    }

    // MARK: The answer and the kind

    @ViewBuilder
    private func question(_ draft: SetRecord) -> some View {
        if draft.type != .warmup {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(verbatim: WorkoutText.question())
                    .typeStyle(.reason)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.ink)
                AnswerRow(chosen: AnswerChoice.range(of: draft.rir)) { answer in
                    // A tap on the chosen one takes it back.
                    model.editChange { $0.rir = AnswerChoice.range(of: $0.rir) == answer...answer ? nil : Double(answer) }
                }
                if let rir = draft.rir, rir < 4 {
                    HalfToggle(low: Int(rir), isOn: rir != rir.rounded(.down)) { isHalf in
                        model.editChange { $0.rir = rir.rounded(.down) + (isHalf ? 0.5 : 0) }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func kindRow(_ draft: SetRecord) -> some View {
        HStack {
            Text(verbatim: WorkoutText.kindOfSet())
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Picker(selection: Binding(get: { draft.type }, set: { type in model.editChange { $0.type = type } })) {
                ForEach(SetKind.allCases) { Text($0.title).tag($0.type) }
            } label: { Text(verbatim: WorkoutText.kindOfSet()) }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Theme.ink)
            .accessibilityIdentifier("changeSet.kind")
        }
        .frame(minHeight: 44)
    }

    private func actions(_ changing: WorkoutModel.Changing, entry: WorkoutExerciseRecord) -> some View {
        ChipFlow() {
            action("Not done", "arrow.uturn.backward", "changeSet.notDone") { model.reopen(changing.original.id) }
            action("Delete set", "trash", "changeSet.delete", isDestructive: true) { model.delete(changing.original.id) }
            if isPage {
                Button {
                    // The new set is to be done: the workout goes there.
                    let target = entry.id
                    model.saveChange()
                    guard model.failure == nil else { return }
                    model.go(to: target)
                    model.addSet()
                    close()
                } label: {
                    capsule(Text(verbatim: WorkoutText.anotherSet()), "plus")
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("changeSet.addSet")
            }
        }
    }

    private func action(
        _ title: LocalizedStringResource, _ symbol: String, _ identifier: String, isDestructive: Bool = false, run: @escaping () -> Void
    ) -> some View {
        Button(role: isDestructive ? .destructive : nil, action: run) {
            capsule(Text(title), symbol, isDestructive: isDestructive)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func capsule(_ title: Text, _ symbol: String, isDestructive: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            title.lineLimit(1)
        }
        .typeStyle(.body)
        .foregroundStyle(isDestructive ? Theme.destructive : Theme.ink)
        .padding(.horizontal, Theme.Spacing.m)
        .frame(minHeight: 44)
        .background(Theme.soft, in: Capsule())
    }
}

/// A number with its name, minus and plus of 48 points; a tap on the number types it where that is possible.
private struct NumberRow: View {
    let name: String
    let value: String
    let unit: String
    let spoken: String
    let identifier: String
    let canDecrease: Bool
    let onType: (() -> Void)?
    let onStep: (Int) -> Void

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.s) {
            Text(verbatim: name)
                .typeStyle(.body)
                .foregroundStyle(Theme.sub)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            HStack(spacing: Theme.Spacing.xs) {
                step("minus", -1, "\(identifier).less").disabled(!canDecrease).opacity(canDecrease ? 1 : 0.4)
                number.frame(minWidth: 116, minHeight: 48)
                step("plus", 1, "\(identifier).more")
            }
            // Small is left and large is right, in both languages.
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    @ViewBuilder
    private var number: some View {
        let label = VStack(spacing: 0) {
            Text(verbatim: LTR.isolate(value)).typeStyle(.heading).foregroundStyle(Theme.ink).monospacedDigit()
            if !unit.isEmpty {
                Text(verbatim: unit).typeStyle(.small).foregroundStyle(Theme.sub).lineLimit(2).multilineTextAlignment(.center)
            }
        }
        .contentShape(.rect)
        if let onType {
            Button(action: onType) { label }
                .buttonStyle(FadingButtonStyle())
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityValue(Text(verbatim: spoken))
                .accessibilityAdjustableAction { adjust($0) }
                .accessibilityIdentifier(identifier)
        } else {
            label
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: name))
                .accessibilityValue(Text(verbatim: spoken))
                .accessibilityAdjustableAction { adjust($0) }
                .accessibilityIdentifier(identifier)
        }
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        switch direction {
        case .increment: onStep(1)
        case .decrement: if canDecrease { onStep(-1) }
        @unknown default: break
        }
    }

    private func step(_ symbol: String, _ steps: Int, _ identifier: String) -> some View {
        Button { onStep(steps) } label: {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 48, height: 48)
                .background(Theme.soft, in: Circle())
        }
        .buttonStyle(FadingButtonStyle())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(Text(verbatim: "\(name) \(steps > 0 ? "+" : "−")"))
        .accessibilityIdentifier(identifier)
    }
}

/// The five answers as a range: a half answer marks two neighbours.
enum AnswerChoice {
    static func range(of rir: Double?) -> ClosedRange<Int>? {
        guard let rir = RIR.normalized(rir) else { return nil }
        let low = min(max(Int(rir.rounded(.down)), 0), 4), high = min(max(Int(rir.rounded(.up)), 0), 4)
        return low...high
    }
}

struct HalfToggle: View {
    let low: Int
    let isOn: Bool
    let onChange: (Bool) -> Void

    @Environment(\.workoutColors) private var colors

    var body: some View {
        Button { onChange(!isOn) } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20))
                    .foregroundStyle(isOn ? colors.text : Theme.sub)
                Text("Between \(low) and \(low + 1)", comment: "Change a set: half a repetition")
                    .typeStyle(.reason)
                    .fontWeight(.medium)
                    .foregroundStyle(isOn ? colors.text : Theme.ink)
            }
            .minimumHitTarget()
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("changeSet.half")
    }
}

/// The kind of a set that is still to do.
struct SetKindPage: View {
    let model: WorkoutModel
    let setID: UUID

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let chosen = model.location(ofSet: setID)?.set.type
        List {
            ForEach(SetKind.allCases) { kind in
                Button {
                    model.setType(kind.type, of: setID)
                    dismiss()
                } label: {
                    HStack {
                        Text(kind.title).typeStyle(.body).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                        if kind.type == chosen {
                            Image(systemName: "checkmark").foregroundStyle(Theme.ink).accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 56)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .plainRow()
                .accessibilityAddTraits(kind.type == chosen ? .isSelected : [])
                .accessibilityIdentifier("setKind.\(kind.rawValue)")
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(Text(verbatim: WorkoutText.kindOfSet()))
        .navigationBarTitleDisplayMode(.inline)
    }
}
