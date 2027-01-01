import LiftCore
import LiftData
import SwiftUI

/// Note and seat of an exercise and the note of the workout; with no exercise only the latter. The fields save while typing.
struct NotePage: View {
    let model: WorkoutModel
    let entryID: UUID?

    @Environment(\.dismiss) private var dismiss
    @State private var seat = ""
    @State private var note = ""
    @State private var workoutNote = ""
    @State private var isLoaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if let entry {
                    if let exercise = model.exercise(entry) {
                        Text(verbatim: LTR.isolate(exercise.name)).typeStyle(.sentence).foregroundStyle(Theme.sub)
                    }
                    field("Seat or pin", hint: "Shown every time you do this exercise.", text: $seat, prompt: "", id: "notes.seat")
                        .onChange(of: seat) { _, text in if isLoaded { model.setSeat(text, of: entry.id) } }
                    field("Note for this exercise", text: $note, prompt: "", lines: 2...6, id: "notes.exercise")
                        .onChange(of: note) { _, text in if isLoaded { model.setNotes(text, of: entry.id) } }
                }
                field("Note for the workout", text: $workoutNote, prompt: String(localized: "How did it go?", bundle: .appLanguage, comment: "Shown in the empty field for the note of a workout"), lines: 3...8, id: "notes.workout")
                    .onChange(of: workoutNote) { _, text in if isLoaded { model.setWorkoutNotes(text) } }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.top, Theme.Spacing.s)
            .padding(.bottom, Theme.Spacing.l)
        }
        .screenBackground()
        .navigationTitle(Text(verbatim: entry == nil ? WorkoutText.workoutNote() : WorkoutText.noteAndSeat()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { dismiss() } label: {
                    Text("Done", comment: "Button: close a sheet or dismiss a message")
                }
                .accessibilityIdentifier("notes.done")
            }
        }
        .onAppear {
            guard !isLoaded else { return }
            seat = entry.flatMap { $0.machine } ?? ""
            note = entry?.notes ?? ""
            workoutNote = model.workout?.notes ?? ""
            Task { isLoaded = true }
        }
    }

    private var entry: WorkoutExerciseRecord? { model.entries.first { $0.id == entryID } }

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
