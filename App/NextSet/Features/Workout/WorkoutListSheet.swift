import LiftCore
import LiftData
import SwiftUI

/// The list of exercises with its pages: the one sheet of the workout screen (contract 6). The screen shows it with
/// `.sheet(isPresented: $model.isListOpen) { WorkoutListSheet(model: model) }`.
///
/// For now it shows the sheets that are there already; the list and its pages are still to be built.
struct WorkoutListSheet: View {
    @Bindable var model: WorkoutModel

    var body: some View {
        NavigationStack(path: $model.listPath) {
            WorkoutExercisesSheet(model: model)
                .navigationDestination(for: WorkoutPage.self) { page in
                    destination(page).toolbar(.hidden, for: .navigationBar)
                }
        }
        .workoutColors(WorkoutColors(hex: model.workout?.colorHex ?? ""))
        .onAppear { model.services.undo.hold() }
        .onDisappear { model.services.undo.release(now: model.services.now()) }
    }

    @ViewBuilder
    private func destination(_ page: WorkoutPage) -> some View {
        switch page {
        case .swap(let entryID), .swapAll(let entryID): SwapSheet(model: model, entryID: entryID)
        case .addExercise: ExercisePickerSheet(title: "Add exercise") { model.addExercise($0.id) }
        case .note(let entryID): NoteAndSeatSheet(model: model, entryID: entryID)
        case .howTo(let exerciseID): ExerciseDetailView(exerciseID: exerciseID)
        case .changeSet, .setKind: ChangeSetView(model: model)
        case .cardio(let cardioID):
            WalkRunSheet(workoutID: model.workoutID, editing: model.workout?.cardio.first { $0.id == cardioID }) { model.load() }
        case .end: EndSheet(model: model)
        }
    }
}
