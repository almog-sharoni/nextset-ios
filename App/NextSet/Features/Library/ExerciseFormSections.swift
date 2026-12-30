import LiftCore
import LiftData
import SwiftUI

/// The fields of an exercise as the sections of a `Form`: name, muscle group, equipment, how the weight
/// is counted, rep range, weight step, rest, floor exercise, machine or seat setting, form notes and
/// video link. Shared by the screen that edits an exercise and the one that creates one.
///
/// The view only edits the draft it is given. What is wrong with the draft is passed in as `problems`
/// and shown under the field it belongs to.
///
/// Identifiers for UI tests: `exerciseEditor.name`, `.muscleGroup`, `.equipment`,
/// `.loadType.<raw value>`, `.repMin`, `.repMax`, `.step`, `.rest`, `.floor`, `.machine`, `.notes`,
/// `.video`, `.openVideo`, and one line per problem `exerciseEditor.problem.<name|duplicate|reps|step|video>`.
///
/// The form that shows the sections owns the keyboard focus and adds the keyboard's **Done** button
/// with `exerciseFormKeyboard(focus:)`:
///
/// ```swift
/// @FocusState private var focus: ExerciseFormSections.Field?
///
/// Form {
///     ExerciseFormSections(draft: $draft, problems: problems, unit: unit, focus: $focus)
/// }
/// .exerciseFormKeyboard(focus: $focus)
/// ```
struct ExerciseFormSections: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The fields that take the keyboard.
    enum Field: Hashable, Sendable {
        case name
        case step
        case machine
        case notes
        case video
    }

    @Binding var draft: ExerciseDraft
    /// The problems to show.
    let problems: [ExerciseDraft.Problem]
    /// The unit the weight step is typed in.
    let unit: WeightUnit
    /// The field that has the keyboard.
    let focus: FocusState<Field?>.Binding
    /// Whether the name field takes the keyboard when the form appears.
    var focusesName = false

    /// `true` once the name field took the keyboard, so that scrolling back to it does not take it again.
    @State private var hasFocusedName = false

    var body: some View {
        // No modifiers on the group: a modifier here would be applied to every section.
        Group {
            nameSection
            groupSection
            loadTypeSection
            repsSection
            stepSection
            restSection
            floorSection
            machineSection
            formSection
            videoSection
        }
    }

    // MARK: Sections

    private var nameSection: some View {
        Section {
            // At accessibility text sizes a long name wraps instead of being cut off.
            TextField(
                text: $draft.name,
                prompt: Text("Exercise name", comment: "Exercise editor: placeholder of the name field"),
                axis: dynamicTypeSize.isAccessibilitySize ? .vertical : .horizontal
            ) {
                Text("Name", comment: "Exercise editor: label of the name field")
            }
            .typedTextFollowsLayout()
            .focused(focus, equals: .name)
            .lineLimit(1...4)
            .onChange(of: draft.name) { _, name in
                // In a wrapping field Return types a line break: it means "done" here.
                if name.contains(where: \.isNewline) {
                    draft.name = name.filter { !$0.isNewline }
                    focus.wrappedValue = nil
                }
            }
            .textInputAutocapitalization(.words)
            .submitLabel(.done)
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier("exerciseEditor.name")
            .task {
                // On the field itself: it exists when this runs, and it runs once per form.
                if focusesName, !hasFocusedName {
                    hasFocusedName = true
                    focus.wrappedValue = .name
                }
            }

            ForEach(problems.filter(\.isAboutIdentity), id: \.self) { problem in
                problemLine(problem)
            }
        } header: {
            Text("Name", comment: "Exercise editor: label of the name field")
        }
    }

    private var groupSection: some View {
        Section {
            Picker(selection: $draft.muscleGroup) {
                ForEach(MuscleGroup.allCases, id: \.self) { group in
                    Text(verbatim: group.displayName()).tag(group)
                }
            } label: {
                Text("Muscle group", comment: "Exercise editor and library filter: the main muscle group of an exercise")
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier("exerciseEditor.muscleGroup")

            Picker(selection: $draft.equipment) {
                ForEach(Equipment.allCases, id: \.self) { kind in
                    Text(verbatim: kind.displayName()).tag(kind)
                }
            } label: {
                Text("Equipment", comment: "Exercise editor and library filter: what an exercise is done with")
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier("exerciseEditor.equipment")
        }
    }

    private var loadTypeSection: some View {
        Section {
            ForEach(LoadType.allCases, id: \.self) { loadType in
                LoadTypeRow(loadType: loadType, isSelected: draft.loadType == loadType) {
                    draft.loadType = loadType
                }
            }
        } header: {
            Text("How the weight is counted", comment: "Exercise editor: header of the load type choices")
        }
    }

    private var repsSection: some View {
        Section {
            ExerciseStepperRow(
                title: Text("Minimum reps", comment: "Exercise editor: lowest reps of the rep range"),
                value: "\(draft.repMin)",
                spokenValue: RepsText.count(draft.repMin),
                identifier: "exerciseEditor.repMin"
            ) {
                Stepper(value: $draft.repMin, in: ExerciseDraft.Limits.reps) {
                    Text("Minimum reps", comment: "Exercise editor: lowest reps of the rep range")
                }
            }
            ExerciseStepperRow(
                title: Text("Maximum reps", comment: "Exercise editor: highest reps of the rep range"),
                value: "\(draft.repMax)",
                spokenValue: RepsText.count(draft.repMax),
                identifier: "exerciseEditor.repMax"
            ) {
                Stepper(value: $draft.repMax, in: ExerciseDraft.Limits.reps) {
                    Text("Maximum reps", comment: "Exercise editor: highest reps of the rep range")
                }
            }
            if problems.contains(.repRange) {
                problemLine(.repRange)
            }
        } header: {
            Text("Rep range", comment: "Exercise detail: label of the target rep range")
        }
    }

    private var stepSection: some View {
        Section {
            LabeledContent {
                HStack(spacing: Theme.Spacing.xs) {
                    TextField(text: $draft.stepText, prompt: Text(verbatim: Formatting.blank)) {
                        Text("Weight step", comment: "Exercise editor: the smallest change in weight of an exercise")
                    }
                    .focused(focus, equals: .step)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.numberBody)
                    .frame(minWidth: Theme.Size.minHitTarget, minHeight: Theme.Size.minHitTarget)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("exerciseEditor.step")
                    Text(verbatim: unit.symbol)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Text(unit.localizedName))
                }
                .numbersLeftToRight()
            } label: {
                Text("Weight step", comment: "Exercise editor: the smallest change in weight of an exercise")
            }
            if problems.contains(.step) {
                problemLine(.step)
            }
        } footer: {
            Text(
                "The smallest change in weight this exercise allows. Suggestions move by this step.",
                comment: "Exercise editor: explanation below the weight step"
            )
        }
    }

    private var restSection: some View {
        Section {
            ExerciseStepperRow(
                title: Text("Rest", comment: "Exercise detail: label of the rest time between sets"),
                value: LibraryText.rest(seconds: draft.restSeconds),
                spokenValue: LibraryText.spokenRest(seconds: draft.restSeconds),
                identifier: "exerciseEditor.rest"
            ) {
                Stepper(
                    value: $draft.restSeconds,
                    in: ExerciseDraft.Limits.restSeconds,
                    step: ExerciseDraft.Limits.restStep
                ) {
                    Text("Rest", comment: "Exercise detail: label of the rest time between sets")
                }
            }
        }
    }

    private var floorSection: some View {
        Section {
            Toggle(isOn: $draft.isFloorExercise) {
                Text("Floor exercise", comment: "Exercise editor: switch for an exercise done lying on the floor")
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier("exerciseEditor.floor")
        } footer: {
            Text(
                "Done lying on the floor. Hidden while a workout is marked as not feeling well.",
                comment: "Exercise editor: explanation below the floor exercise switch"
            )
        }
    }

    private var machineSection: some View {
        Section {
            TextField(
                text: $draft.machineSetting,
                prompt: Text("For example: seat 4", comment: "Exercise editor: placeholder of the machine or seat setting")
            ) {
                Text("Machine or seat setting", comment: "Exercise editor: header and label of the remembered machine name or seat setting")
            }
            .typedTextFollowsLayout()
            .focused(focus, equals: .machine)
            .submitLabel(.done)
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier("exerciseEditor.machine")
        } header: {
            Text("Machine or seat setting", comment: "Exercise editor: header and label of the remembered machine name or seat setting")
        } footer: {
            Text(
                "Remembered for next time. It also keeps two machines with the same name apart.",
                comment: "Exercise editor: explanation below the machine or seat setting"
            )
        }
    }

    private var formSection: some View {
        Section {
            TextField(
                text: $draft.formNotes,
                prompt: Text("Short cues for good form", comment: "Exercise editor: placeholder of the form notes"),
                axis: .vertical
            ) {
                Text("Form notes", comment: "Exercise editor: header and label of the notes about how to do the exercise")
            }
            .typedTextFollowsLayout()
            .focused(focus, equals: .notes)
            .lineLimit(1...6)
            .frame(minHeight: Theme.Size.minHitTarget)
            .accessibilityIdentifier("exerciseEditor.notes")
        } header: {
            Text("Form notes", comment: "Exercise editor: header and label of the notes about how to do the exercise")
        }
    }

    private var videoSection: some View {
        Section {
            TextField(
                text: $draft.videoLink,
                prompt: Text(verbatim: "https://")
            ) {
                Text("Video link", comment: "Exercise editor: header and label of the link to a form video")
            }
            .focused(focus, equals: .video)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .frame(minHeight: Theme.Size.minHitTarget)
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityIdentifier("exerciseEditor.video")

            if problems.contains(.videoLink) {
                problemLine(.videoLink)
            } else if let url = draft.videoURL {
                Link(destination: url) {
                    Label {
                        Text("Open video", comment: "Exercise editor: opens the video link in the browser")
                    } icon: {
                        Image(systemName: "play.rectangle")
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                }
                .accessibilityIdentifier("exerciseEditor.openVideo")
            }
        } header: {
            Text("Video link", comment: "Exercise editor: header and label of the link to a form video")
        }
    }

    private func problemLine(_ problem: ExerciseDraft.Problem) -> some View {
        ReasonLine(.warning, verbatim: LibraryText.message(for: problem))
            .accessibilityIdentifier("exerciseEditor.problem.\(problem.identifierSuffix)")
    }
}

extension View {
    /// Adds **Done** above the keyboard of a form that shows ``ExerciseFormSections``: the number pad
    /// and the notes field have no key that closes the keyboard.
    ///
    /// Identifier for UI tests: `exerciseEditor.keyboardDone`.
    /// - Parameter focus: The focus the form passes to ``ExerciseFormSections``.
    func exerciseFormKeyboard(focus: FocusState<ExerciseFormSections.Field?>.Binding) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    focus.wrappedValue = nil
                } label: {
                    Text("Done", comment: "Button: close a sheet or dismiss a message")
                }
                .accessibilityIdentifier("exerciseEditor.keyboardDone")
            }
        }
    }
}

/// A row with a title, the current value and a stepper that changes it. At large text sizes the
/// stepper moves below the title.
///
/// Title and value are one element for VoiceOver and UI tests (`<identifier>.value`); the stepper
/// carries the title and the value as well.
private struct ExerciseStepperRow<Control: View>: View {
    private let title: Text
    private let value: String
    private let spokenValue: String
    private let identifier: String
    private let control: Control

    /// - Parameters:
    ///   - title: What the number is.
    ///   - value: The number as shown.
    ///   - spokenValue: The number as VoiceOver says it.
    ///   - identifier: The accessibility identifier of the stepper.
    ///   - control: The stepper, with the title as its label.
    init(
        title: Text,
        value: String,
        spokenValue: String,
        identifier: String,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.value = value
        self.spokenValue = spokenValue
        self.identifier = identifier
        self.control = control()
    }

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.s) {
                title
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: value)
                    .font(.numberBody)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("\(identifier).value")
            control
                .labelsHidden()
                .accessibilityValue(Text(verbatim: spokenValue))
                .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: Theme.Size.minHitTarget)
    }
}

/// One way of counting the weight, with a line that explains it and a mark when it is the one chosen.
private struct LoadTypeRow: View {
    let loadType: LoadType
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(verbatim: loadType.displayName())
                        .font(.body)
                        .foregroundStyle(.primary)
                    Text(verbatim: LibraryText.explanation(of: loadType))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
                    .foregroundStyle(isSelected ? Theme.ink : Color.secondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Theme.Size.minHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("exerciseEditor.loadType.\(loadType.rawValue)")
    }
}

/// The form with two problems, for the preview.
private struct ExerciseFormPreview: View {
    @State private var draft = ExerciseDraft(unit: .kg, name: "Leg Press")
    @FocusState private var focus: ExerciseFormSections.Field?

    var body: some View {
        Form {
            ExerciseFormSections(
                draft: $draft,
                problems: [.duplicate(isArchived: false), .repRange],
                unit: .kg,
                focus: $focus
            )
        }
        .exerciseFormKeyboard(focus: $focus)
    }
}

#Preview("Exercise form") {
    ExerciseFormPreview()
}
