import LiftCore
import LiftData
import SwiftUI

/// Your own exercise (drawing 55): name, picture, muscle and equipment in sight; what the weight means, reps, step,
/// rest, seat and floor behind "More settings". The name and the muscle are required. With ``init(editing:)`` it changes only name, picture, muscle and equipment of an
/// exercise that exists.
///
/// Identifiers for UI tests: `exerciseEditor.name`, `.picture`, `.muscleGroup`, `.equipment`, `.loadType`,
/// `.more`, `.repMin`, `.repMax`, `.rest`, `.step`, `.machine`, `.floor`, `.add`, `.problem.<name|duplicate|reps|step|video>`,
/// and `sheet.close`.
struct OwnExerciseSheet: View {
    private let editing: ExerciseRecord?
    private let name: String
    private let muscleGroup: MuscleGroup?
    private let onDone: (ExerciseRecord) -> Void

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @State private var draft: ExerciseDraft?
    @State private var problems: [ExerciseDraft.Problem] = []
    @State private var saveError: String?
    @State private var prompt: TextPrompt?
    @State private var isPickingMovement = false
    @State private var isPickingLoadType = false
    @State private var showsMore = false
    @FocusState private var isNaming: Bool

    /// A new exercise.
    init(name: String = "", muscleGroup: MuscleGroup? = nil, onCreate: @escaping (ExerciseRecord) -> Void) {
        self.editing = nil
        self.name = name
        self.muscleGroup = muscleGroup
        self.onDone = onCreate
    }

    /// Name, picture, muscle and equipment of an exercise that exists.
    init(editing: ExerciseRecord) {
        self.editing = editing
        self.name = editing.name
        self.muscleGroup = editing.muscleGroup
        self.onDone = { _ in }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if editing == nil {
                    SheetHeader("Your own exercise") { dismiss() }
                } else {
                    SheetHeader("Name and picture") { dismiss() }
                }
                if draft != nil {
                    form
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
        }
        .scrollDismissesKeyboard(.interactively)
        // The button stays at the bottom, above the keyboard.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if draft != nil {
                confirm
            }
        }
        .background(Theme.surface)
        .screenBackground()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .environment(\.stepperFill, Theme.soft2)
        .workoutColors(.plain)
        .onAppear {
            guard draft == nil else { return }
            draft = editing.map { ExerciseDraft($0, unit: settings.weightUnit) }
                ?? ExerciseDraft.own(unit: settings.weightUnit, name: name, muscleGroup: muscleGroup)
            isNaming = editing == nil && name.isEmpty
            check()
        }
        .onChange(of: draft) { _, _ in check() }
        .sheet(isPresented: $isPickingMovement) {
            if let draft {
                MovementPickerSheet(muscleGroup: draft.isMuscleChosen ? draft.muscleGroup : .other, selection: draft.movementID) { id in
                    self.draft?.movementID = id
                }
            }
        }
        .sheet(isPresented: $isPickingLoadType) {
            if let draft {
                WeightMeansSheet(selection: draft.loadType) { self.draft?.loadType = $0 }
            }
        }
        .textPrompt($prompt)
        .planSaveErrorAlert($saveError)
    }

    private var current: ExerciseDraft { draft ?? ExerciseDraft.own(unit: settings.weightUnit) }

    private var choose: String {
        String(localized: "Choose", bundle: .appLanguage, comment: "Own exercise: a choice that is not made yet")
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<ExerciseDraft, Value>) -> Binding<Value> {
        Binding(
            get: { current[keyPath: keyPath] },
            set: { draft?[keyPath: keyPath] = $0 }
        )
    }

    @ViewBuilder
    private var form: some View {
        AdaptiveStack(spacing: Theme.Spacing.m) {
            picture
            VStack(alignment: .leading, spacing: 0) {
                Text("Name", comment: "Exercise editor: the field of the name")
                    .typeStyle(.small)
                    .foregroundStyle(Theme.sub)
                TextField(text: binding(\.name), axis: .vertical) {
                    Text("Name", comment: "Exercise editor: the field of the name")
                }
                .typeStyle(.sheetTitle)
                .foregroundStyle(Theme.ink)
                .typedTextFollowsLayout()
                .focused($isNaming)
                .submitLabel(.done)
                .onChange(of: current.name) { _, text in
                    // Return closes the keyboard; a name is one line.
                    if text.contains("\n") {
                        draft?.name = text.replacingOccurrences(of: "\n", with: "")
                        isNaming = false
                    }
                }
                .padding(.vertical, 6)
                .frame(minHeight: 48)
                .accessibilityIdentifier("exerciseEditor.name")
                Rectangle()
                    .fill(WorkoutColors.plain.plate)
                    .frame(height: 2)
            }
        }
        .padding(.top, Theme.Spacing.m)
        problemLine

        FormCard(fill: Theme.soft) {
            menuRow(
                "Muscle", value: current.isMuscleChosen ? current.muscleGroup.displayName() : choose,
                identifier: "exerciseEditor.muscleGroup"
            ) {
                Picker(selection: Binding<MuscleGroup?>(
                    get: { current.isMuscleChosen ? current.muscleGroup : nil },
                    set: { if let group = $0 { draft?.muscleGroup = group } }
                )) {
                    ForEach(MuscleGroup.allCases, id: \.self) { Text(verbatim: $0.displayName()).tag(Optional($0)) }
                } label: {
                    Text("Muscle", comment: "Exercise editor: the muscle group")
                }
            }
            RowLine()
            menuRow(
                "Equipment", value: current.isEquipmentChosen ? current.equipment.displayName() : choose,
                identifier: "exerciseEditor.equipment"
            ) {
                Picker(selection: Binding<Equipment?>(
                    get: { current.isEquipmentChosen ? current.equipment : nil },
                    set: { if let kind = $0 { draft?.equipment = kind } }
                )) {
                    ForEach(Equipment.allCases, id: \.self) { Text(verbatim: $0.displayName()).tag(Optional($0)) }
                } label: {
                    Text("Equipment", comment: "Exercise editor and library filter: what an exercise is done with")
                }
            }
        }
        .padding(.top, Theme.Spacing.l)

        if editing == nil {
            moreSettings
        }
    }

    /// Everything with a usable default, behind one row.
    @ViewBuilder
    private var moreSettings: some View {
        Button {
            isNaming = false
            showsMore.toggle()
        } label: {
            HStack(spacing: Theme.Spacing.xs) {
                Text("More settings", comment: "Own exercise: opens the numbers that have usual values")
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: showsMore ? "chevron.up" : "chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.faint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.top, Theme.Spacing.xs)
        .accessibilityIdentifier("exerciseEditor.more")

        if showsMore {
            FormCard(fill: Theme.soft) {
                Button {
                    isPickingLoadType = true
                } label: {
                    CardValueRow(label: "Weight means", value: LibraryText.weightMeans(current.loadType), showsChevron: true)
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("exerciseEditor.loadType")
                RowLine()
                ExerciseNumberRows(
                    draft: current, identifierPrefix: "exerciseEditor",
                    change: { edit in
                        if var changed = draft {
                            edit(&changed)
                            draft = changed
                        }
                    },
                    ask: { prompt = $0 }
                )
                RowLine()
                Button {
                    prompt = TextPrompt(
                        title: String(localized: "Seat or pin", bundle: .appLanguage, comment: "Exercise: the setting of the machine"),
                        text: current.machineSetting
                    ) { draft?.machineSetting = $0 }
                } label: {
                    CardValueRow(
                        label: "Seat or pin",
                        value: current.machineSetting.isEmpty
                            ? String(localized: "Add", bundle: .appLanguage, comment: "Button: add a text that is still empty")
                            : current.machineSetting
                    )
                }
                .buttonStyle(FadingButtonStyle())
                .accessibilityIdentifier("exerciseEditor.machine")
                RowLine()
                FloorRow(isOn: binding(\.isFloorExercise))
            }
        }
    }

    private var confirm: some View {
        MainButton(editing == nil ? "Add exercise" : "Save") { done() }
            .disabled(current.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !current.isMuscleChosen)
            .accessibilityIdentifier("exerciseEditor.add")
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.surface)
    }

    private var picture: some View {
        Button {
            isNaming = false
            isPickingMovement = true
        } label: {
            PersonCircle(
                // The neutral picture until the muscle is chosen.
                ExerciseVisual(
                    exerciseID: editing?.id, movementID: current.movementID,
                    group: current.isMuscleChosen ? current.muscleGroup : .other
                ),
                size: 104
            )
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "pencil")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 34, height: 34)
                    .background(Theme.surface, in: Circle())
                    .shadow(color: Color.black.opacity(0.15), radius: 6, y: 2)
            }
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text("Picture", comment: "VoiceOver: chooses the moving figure of an own exercise"))
        .accessibilityIdentifier("exerciseEditor.picture")
    }

    private func menuRow<Items: View>(
        _ label: LocalizedStringResource, value: String, identifier: String, @ViewBuilder items: () -> Items
    ) -> some View {
        Menu {
            items()
        } label: {
            CardValueRow(label: label, value: value, showsChevron: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(verbatim: value))
        .accessibilityIdentifier(identifier)
    }

    /// What keeps the exercise from being stored, under the name.
    @ViewBuilder
    private var problemLine: some View {
        // A blank name or a muscle not chosen only keeps the button off; it needs no sentence.
        ForEach(problems.filter { $0 != .nameMissing && $0 != .muscleMissing }, id: \.self) { problem in
            Text(verbatim: LibraryText.message(for: problem))
                .typeStyle(.second)
                .foregroundStyle(Theme.destructive)
                .padding(.top, Theme.Spacing.xs)
                .accessibilityIdentifier("exerciseEditor.problem.\(problem.identifierSuffix)")
        }
    }

    private func check() {
        guard let draft else { return }
        do {
            problems = try draft.problems(in: services.exercises, excluding: editing?.id, unit: settings.weightUnit)
        } catch {
            saveError = LibraryText.saveFailure(error)
        }
    }

    private func done() {
        guard let draft else { return }
        check()
        guard problems.isEmpty else { return }
        do {
            if let editing {
                onDone(try draft.save(to: editing.id, in: services.exercises, unit: settings.weightUnit, now: services.now()).exercise)
                dismiss()
            } else if let created = try draft.create(in: services.exercises, unit: settings.weightUnit, now: services.now()) {
                dismiss()
                onDone(created)
            }
        } catch {
            saveError = LibraryText.saveFailure(error)
        }
    }
}

/// The switch "Done on the floor" with what it does, for a ``FormCard``: in the form of an own exercise and in the
/// settings of an exercise.
struct FloorRow: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(isOn: $isOn) {
                Text("Done on the floor", comment: "Exercise: done on the floor")
                    .typeStyle(.body)
                    .foregroundStyle(Theme.ink)
            }
            .tint(WorkoutColors.plain.plate)
            .frame(minHeight: 52)
            .toggleStyle(.nextSet)
            .accessibilityIdentifier("exerciseEditor.floor")
            Text("On easy days another exercise is offered instead.", comment: "Under the switch Done on the floor")
                .typeStyle(.small)
                .foregroundStyle(Theme.sub)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Theme.Spacing.xs)
        }
        .cardRow()
    }
}

/// The five choices of "Weight means", each with one line that explains it.
///
/// Identifiers for UI tests: `exerciseEditor.loadType.<raw>`.
struct WeightMeansSheet: View {
    let selection: LoadType
    let onPick: (LoadType) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetHeader("Weight means") { dismiss() }
                    .padding(.bottom, Theme.Spacing.m)
                ForEach(LoadType.allCases, id: \.self) { loadType in
                    row(loadType)
                    RowLine()
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        // All five choices are in sight.
        .presentationDetents([.height(560), .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ loadType: LoadType) -> some View {
        let title = LibraryText.weightMeans(loadType)
        let explanation = LibraryText.explanation(of: loadType)
        return Button {
            onPick(loadType)
            dismiss()
        } label: {
            HStack(spacing: Theme.Spacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .typeStyle(.rowTitle)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: explanation)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if loadType == selection {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(WorkoutColors.plain.text)
                }
            }
            .padding(.vertical, 12)
            .frame(minHeight: 64)
            .contentShape(.rect)
        }
        .buttonStyle(FadingButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(loadType == selection ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(Text(verbatim: "\(title). \(explanation)"))
        .accessibilityIdentifier("exerciseEditor.loadType.\(loadType.rawValue)")
    }
}
