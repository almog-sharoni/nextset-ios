import LiftCore
import LiftData
import SwiftUI

/// The sheet for one piece of free text of the workout: the notes of the workout, the notes of one
/// exercise, or its machine or seat setting.
///
/// What is typed is saved on every change; **Done** only closes. The text shown is the sheet's own, so
/// a change made elsewhere while the sheet is open does not move the cursor.
///
/// Identifiers: `note.field`, `note.done`.
struct WorkoutNoteSheet: View {
    /// What the text is.
    enum Kind: Sendable {
        /// The notes of the whole workout.
        case workout
        /// The notes of one exercise in this workout.
        case exercise
        /// The machine or seat setting of one exercise. The store remembers it on the exercise when the
        /// workout is finished.
        case machine
    }

    private let kind: Kind
    private let subject: String
    private let onChange: (String) -> Void

    @State private var text: String
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    /// Creates the sheet.
    /// - Parameters:
    ///   - kind: What the text is.
    ///   - subject: The name of the workout or the exercise, shown above the field.
    ///   - text: The stored text.
    ///   - onChange: Saves the text; called on every change.
    init(kind: Kind, subject: String, text: String, onChange: @escaping (String) -> Void) {
        self.kind = kind
        self.subject = subject
        self.onChange = onChange
        _text = State(initialValue: text)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $text, prompt: prompt, axis: .vertical) {
                        title
                    }
                    .lineLimit(kind == .machine ? 1...3 : 4...12)
                    .typedTextFollowsLayout()
                    .focused($isFocused)
                    .accessibilityIdentifier("note.field")
                } header: {
                    // The name of a workout or an exercise is data: shown as typed.
                    Text(verbatim: subject)
                } footer: {
                    if kind == .machine {
                        Text(
                            "Remembered for this exercise when you finish the workout.",
                            comment: "Workout: footer of the machine or seat setting"
                        )
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
                    }
                    .accessibilityIdentifier("note.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
        .onAppear { isFocused = true }
        .onChange(of: text) { _, text in
            onChange(text)
        }
    }

    private var title: Text {
        switch kind {
        case .workout:
            Text("Workout notes", comment: "Workout menu: write a note about the whole workout")
        case .exercise:
            Text("Exercise notes", comment: "Workout: title of the notes of one exercise")
        case .machine:
            Text("Machine or seat", comment: "Workout: note the machine or seat setting of an exercise")
        }
    }

    private var prompt: Text {
        switch kind {
        case .workout:
            Text("How did the workout go?", comment: "Workout notes: placeholder of the empty field")
        case .exercise:
            Text("Grip, tempo, how it felt", comment: "Exercise notes: placeholder of the empty field")
        case .machine:
            Text("Seat 4, pin 6", comment: "Machine or seat setting: placeholder that shows an example")
        }
    }
}

/// The list in which the exercises of the workout are dragged into a new order. Every move is saved at
/// once. The same can be done one step at a time with **Move up** and **Move down** in the menu of an
/// exercise, which is also the way for VoiceOver and Switch Control.
///
/// Identifiers: `reorder` (the list), `reorder.row.<index>`, `reorder.done`.
struct WorkoutReorderSheet: View {
    let model: WorkoutScreenModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let entries = model.workout?.orderedExercises ?? []
        NavigationStack {
            List {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    let progress = WorkoutLogic.progress(of: entry)
                    HStack(spacing: Theme.Spacing.xs) {
                        // An exercise name is data: shown as typed, in any language.
                        Text(verbatim: model.name(of: entry))
                            .lineLimit(2)
                        Spacer(minLength: Theme.Spacing.xs)
                        Text(verbatim: LTR.isolate("\(progress.done)/\(progress.total)"))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(Text(
                                "\(progress.done) of \(progress.total) sets done",
                                comment: "VoiceOver: progress of an exercise in the workout, for example 2 of 3 sets done"
                            ))
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("reorder.row.\(index)")
                }
                .onMove { offsets, destination in
                    model.moveExercises(fromOffsets: offsets, toOffset: destination)
                }
            }
            .environment(\.editMode, .constant(.active))
            .accessibilityIdentifier("reorder")
            .navigationTitle(Text("Reorder exercises", comment: "Workout menu: open the list in which exercises are dragged into a new order"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Done", comment: "Button: close a sheet or dismiss a message")
                    }
                    .accessibilityIdentifier("reorder.done")
                }
            }
        }
    }
}
