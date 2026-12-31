import LiftCore
import LiftData
import SwiftUI

/// [18]: a set that is done: its kind, the answer and both numbers. "Save" writes everything, the cross nothing.
struct ChangeSetView: View {
    let model: WorkoutModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let changing = model.changing, let workout = model.workout,
           let entry = workout.exercises.first(where: { $0.id == changing.entryID }) {
            let parts = ChangeSetParts(model: model, changing: changing, entry: entry, exercise: model.exercise(entry))
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    large(parts)
                } else {
                    standard(parts)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("changeSet")
        }
    }

    private func standard(_ parts: ChangeSetParts) -> some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let height = geometry.size.height + insets.top + insets.bottom
            let layout = WorkoutLayout(height: height, safeTop: insets.top, safeBottom: insets.bottom)
            let d = insets.top - 62
            ZStack(alignment: .topLeading) {
                parts.bar.padding(.horizontal, -4).place(layout.bar)
                parts.head(size: layout.isCompact ? 44 : 64).place(layout.isCompact ? 74 : 116 + d)
                parts.kinds.place(layout.isCompact ? 128 : 196 + d)
                parts.answers(spacing: layout.isCompact ? 2 : 10).place(layout.isCompact ? 170 : 256 + d)
                parts.followers.place(layout.isCompact ? 306 : 414 + d)
                parts.numbers(scale: layout.numberScale).place(layout.numbers)
                parts.dock(width: geometry.size.width).place(layout.dock)
            }
            .frame(width: geometry.size.width, height: height, alignment: .topLeading)
            .offset(y: -insets.top)
        }
        .ignoresSafeArea(.keyboard)
    }

    private func large(_ parts: ChangeSetParts) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                parts.bar
                parts.head(size: 64)
                parts.kindMenu
                parts.answers(spacing: Theme.Spacing.s)
                parts.followers
                parts.numbers(scale: 1)
            }
            .padding(.horizontal, Theme.Spacing.margin)
        }
        .safeAreaInset(edge: .bottom) {
            parts.saveButton
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.top, Theme.Spacing.xs)
                .background(Theme.page)
        }
    }
}

@MainActor
private struct ChangeSetParts {
    let model: WorkoutModel
    let changing: WorkoutModel.Changing
    let entry: WorkoutExerciseRecord
    let exercise: ExerciseRecord?

    private var number: Int? { entry.number(ofSet: changing.original.id) }
    private var draft: SetRecord { changing.draft }

    var bar: some View {
        HStack(spacing: Theme.Spacing.xs) {
            GlassButton(systemImage: "xmark", label: "Close", id: "changeSet.close") { model.cancelChange() }
            Spacer(minLength: 0)
            GlassTextButton("Not done", systemImage: "arrow.uturn.backward", id: "changeSet.notDone") { model.reopen(changing.original.id) }
            GlassTextButton("Delete set", systemImage: "trash", isDestructive: true, id: "changeSet.delete") { model.delete(changing.original.id) }
        }
    }

    func head(size: CGFloat) -> some View {
        WorkoutHead(
            exercise: exercise, title: WorkoutWords.setName(number: number), titleStyle: size < 60 ? .heading : .largeSheetTitle,
            second: exercise.map { LTR.isolate($0.name) } ?? "", size: size
        )
    }

    private var kind: Binding<SetType> {
        Binding(get: { draft.type }, set: { type in model.editChange { $0.type = type } })
    }

    var kinds: some View {
        Picker(selection: kind) {
            ForEach(SetKind.allCases) { Text($0.title).tag($0.type) }
        } label: { Text("Kind of set", comment: "VoiceOver: warm-up, normal, drop set or to failure") }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .accessibilityIdentifier("changeSet.kind")
    }

    var kindMenu: some View {
        Picker(selection: kind) {
            ForEach(SetKind.allCases) { Text($0.title).tag($0.type) }
        } label: { Text("Kind of set", comment: "VoiceOver: warm-up, normal, drop set or to failure") }
        .pickerStyle(.menu)
        .accessibilityIdentifier("changeSet.kind")
    }

    @ViewBuilder
    func answers(spacing: CGFloat) -> some View {
        if draft.type != .warmup {
            VStack(alignment: .leading, spacing: spacing) {
                Text("How many more reps could you do?", comment: "Question after a set")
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

    @ViewBuilder
    var followers: some View {
        if let text = WorkoutWords.followers(model.changeFollowers, weightKg: draft.weightKg, unit: model.unit) {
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

    func numbers(scale: CGFloat) -> some View {
        SetNumbers.make(draft, exercise: exercise, unit: model.unit, scale: scale) { model.step($0, by: $1) } onType: { model.openKeypad($0) }
    }

    var saveButton: some View {
        PlateButton("Save") { model.saveChange() }
            .accessibilityIdentifier("changeSet.save")
    }

    func dock(width: CGFloat) -> some View {
        let column = (width - 2 * Theme.Spacing.margin - WorkoutLayout.dockHeight) / 2
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Was", comment: "Change a set: above the old weight and repetitions").foregroundStyle(Theme.sub)
                Text(verbatim: WorkoutWords.result(of: changing.original, exercise: exercise, unit: model.unit))
            }
            .typeStyle(.second)
            .foregroundStyle(Theme.ink)
            .accessibilityElement(children: .combine)
            .frame(width: column, alignment: .leading)
            saveButton
            SmallRest(model: model)
                .frame(width: column, alignment: .trailing)
        }
        .frame(height: WorkoutLayout.dockHeight)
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

private struct HalfToggle: View {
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

/// The rest goes on while a set is changed: the small time in the corner.
private struct SmallRest: View {
    let model: WorkoutModel

    @Environment(AppServices.self) private var services

    var body: some View {
        if case .running(let state) = model.rest {
            TimelineView(.periodic(from: state.startDate, by: 1)) { _ in
                VStack(alignment: .trailing, spacing: 0) {
                    Text(verbatim: DurationText.clock(TimeInterval(state.secondsRemaining(at: services.now()))))
                        .typeStyle(.heading)
                        .foregroundStyle(Theme.ink)
                    Text("rest", comment: "Under the time that is left of the rest")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Shared by "change a set" and the keypad

/// Picture, title, second line.
struct WorkoutHead: View {
    let exercise: ExerciseRecord?
    let title: String
    let titleStyle: TypeStyle
    let second: String
    let size: CGFloat

    var body: some View {
        HStack(spacing: 14) {
            if let exercise { PersonCircle(ExerciseVisual(exercise), size: size) }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title)
                    .typeStyle(titleStyle)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: second)
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .lineLimit(2)
            }
            .multilineTextAlignment(.leading)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A round button of the glass bar.
struct GlassButton: View {
    let systemImage: String
    let label: LocalizedStringResource
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .glassEffect(.regular, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(id)
    }
}

/// A capsule of the glass bar.
struct GlassTextButton: View {
    private let title: LocalizedStringResource
    private let systemImage: String
    private let isDestructive: Bool
    private let id: String
    private let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: LocalizedStringResource, systemImage: String, isDestructive: Bool = false, id: String, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
        self.id = id
        self.action = action
    }

    var body: some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage).font(.system(size: 15, weight: .medium))
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(title)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isDestructive ? Theme.destructive : Theme.ink)
            .padding(.horizontal, 15)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Capsule())
            .glassEffect(.regular, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier(id)
    }
}
