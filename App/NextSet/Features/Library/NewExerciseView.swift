import LiftCore
import LiftData
import SwiftUI

/// The form that creates a custom exercise (docs/DESIGN.md 4.6).
///
/// The view has no `NavigationStack` of its own: it is pushed (the exercise picker does that) or
/// wrapped in a sheet (``NewExerciseSheet``). **Add** stores the exercise at once
/// (`ExerciseStore.create`) and calls `onCreated`; whoever shows the view closes it then. While
/// something is wrong with the draft, **Add** stores nothing and the form says what is wrong under the
/// field it belongs to.
///
/// Identifiers for UI tests: `exerciseEditor` (the form), `exerciseEditor.add`, and those of
/// ``ExerciseFormSections``.
struct NewExerciseView: View {
    private let onCreated: (ExerciseRecord) -> Void
    private let initialName: String
    private let initialMuscleGroup: MuscleGroup?

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var draft: ExerciseDraft?
    @State private var problems: [ExerciseDraft.Problem] = []
    @State private var hasTriedToAdd = false
    @State private var failure: (any Error)?
    @FocusState private var focus: ExerciseFormSections.Field?

    /// Creates the form.
    /// - Parameters:
    ///   - name: A name to start with, such as the text that was searched for.
    ///   - muscleGroup: The muscle group to start with, such as the one the list is filtered by.
    ///   - onCreated: Called with the stored exercise after **Add**.
    init(
        name: String = "",
        muscleGroup: MuscleGroup? = nil,
        onCreated: @escaping (ExerciseRecord) -> Void
    ) {
        self.initialName = name
        self.initialMuscleGroup = muscleGroup
        self.onCreated = onCreated
    }

    /// The problems to show: a missing name only after **Add** was tried, so that an untouched form
    /// does not open with a warning.
    private var shownProblems: [ExerciseDraft.Problem] {
        hasTriedToAdd ? problems : problems.filter { $0 != .nameMissing }
    }

    var body: some View {
        Form {
            if let failure {
                Section {
                    ReasonLine(.warning, verbatim: LibraryText.saveFailure(failure))
                        .accessibilityIdentifier("exerciseEditor.error")
                }
            }
            if draft != nil {
                ExerciseFormSections(
                    draft: Binding(
                        get: { draft ?? ExerciseDraft(unit: settings.weightUnit) },
                        set: { draft = $0 }
                    ),
                    problems: shownProblems,
                    unit: settings.weightUnit,
                    focus: $focus,
                    focusesName: true
                )
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .exerciseFormKeyboard(focus: $focus)
        .accessibilityIdentifier("exerciseEditor")
        .navigationTitle(Text("New exercise", comment: "Title of the form that creates a custom exercise, and of the button that opens it"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    add()
                } label: {
                    Text("Add", comment: "Button: add the new exercise to the library")
                }
                .accessibilityIdentifier("exerciseEditor.add")
            }
        }
        .onAppear {
            if draft == nil {
                draft = ExerciseDraft(unit: settings.weightUnit, name: initialName, muscleGroup: initialMuscleGroup)
                check()
            }
        }
        .onChange(of: draft) { _, _ in
            check()
        }
        .onChange(of: settings.weightUnit) { old, new in
            draft?.showStep(in: new, insteadOf: old)
        }
    }

    /// Reads what is wrong with the draft.
    private func check() {
        guard let draft else { return }
        do {
            problems = try draft.problems(in: services.exercises, excluding: nil, unit: settings.weightUnit)
            failure = nil
        } catch {
            failure = error
        }
    }

    private func add() {
        guard let draft else { return }
        hasTriedToAdd = true
        do {
            if let created = try draft.create(in: services.exercises, unit: settings.weightUnit, now: services.now()) {
                failure = nil
                onCreated(created)
            } else {
                check()
                if let first = shownProblems.first {
                    AccessibilityNotification.Announcement(LibraryText.message(for: first)).post()
                }
            }
        } catch {
            failure = error
        }
    }
}

/// ``NewExerciseView`` as a sheet, with **Cancel**. The sheet closes itself after **Add**.
///
/// ```swift
/// .sheet(isPresented: $isCreating) {
///     NewExerciseSheet(muscleGroup: filter.muscleGroup) { exercise in … }
/// }
/// ```
///
/// Identifier for UI tests: `exerciseEditor.cancel`.
struct NewExerciseSheet: View {
    private let name: String
    private let muscleGroup: MuscleGroup?
    private let onCreated: (ExerciseRecord) -> Void

    @Environment(\.dismiss) private var dismiss

    /// Creates the sheet.
    /// - Parameters:
    ///   - name: A name to start with.
    ///   - muscleGroup: The muscle group to start with.
    ///   - onCreated: Called with the stored exercise, before the sheet closes.
    init(
        name: String = "",
        muscleGroup: MuscleGroup? = nil,
        onCreated: @escaping (ExerciseRecord) -> Void = { _ in }
    ) {
        self.name = name
        self.muscleGroup = muscleGroup
        self.onCreated = onCreated
    }

    var body: some View {
        NavigationStack {
            NewExerciseView(name: name, muscleGroup: muscleGroup) { exercise in
                onCreated(exercise)
                dismiss()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel", comment: "Button: close a sheet without changing anything")
                    }
                    .accessibilityIdentifier("exerciseEditor.cancel")
                }
            }
        }
    }
}

#Preview("New exercise") {
    NewExerciseSheet()
        .shellPreviewEnvironment()
}
