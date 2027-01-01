import LiftCore
import LiftData
import SwiftUI

/// A workout: the open one to log in, or the end of one that is finished.
struct WorkoutRootView: View {
    let workoutID: UUID

    @Environment(AppServices.self) private var services
    @Environment(ActiveWorkoutCoordinator.self) private var coordinator: ActiveWorkoutCoordinator?
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(\.dismiss) private var dismiss
    @State private var model: WorkoutModel?

    init(workoutID: UUID) {
        self.workoutID = workoutID
    }

    var body: some View {
        Group {
            if let model, model.workoutID == workoutID {
                content(model)
            } else {
                Theme.page.ignoresSafeArea()
            }
        }
        .statusBar(on: statusInk)
        // Reads the workout when the screen appears and again whenever the store changed: an undo, a restore, a change
        // made on another screen.
        .task(id: trigger) {
            let current: WorkoutModel
            if let model, model.workoutID == workoutID {
                current = model
            } else {
                current = WorkoutModel(workoutID: workoutID, services: services)
                model = current
            }
            current.load()
            if let coordinator, coordinator.opensLibraryNext {
                coordinator.opensLibraryNext = false
                if current.workout != nil { current.openPage(.addExercise) }
            }
        }
        .onChange(of: model?.phase) { _, phase in
            if phase == .gone { close() }
        }
    }

    /// With everything done the colour stays over the whole screen, and the time and the battery stand on it.
    private var statusInk: ColorPair? {
        guard let model, model.finished == nil, !model.isListOpen, model.failure == nil, case .full = model.printPhase else { return nil }
        return PrintColors(WorkoutColors(hex: model.workout?.colorHex ?? "")).onBrightPair
    }

    @ViewBuilder
    private func content(_ model: WorkoutModel) -> some View {
        if model.phase == .failed {
            VStack {
                EmptyHint("The workout did not open", more: "Your data was not changed.", action: "Try again") { model.load() }
                TextButton("Close", kind: .neutral) { close() }
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .frame(maxHeight: .infinity)
            .screenBackground()
        } else if let finished = model.finished {
            FinishedView(finished: finished) {
                // Back to where it began: Today, which now says "done".
                router?.selectedTab = .today
                router?.popToRoot(.today)
                close()
            }
                .transition(.opacity)
        } else if model.workout != nil {
            WorkoutScreen(model: model)
        } else {
            Theme.page.ignoresSafeArea()
        }
    }

    private func close() {
        if let coordinator, coordinator.openWorkoutID == workoutID {
            coordinator.close()
        } else {
            dismiss()
        }
    }

    private var trigger: Trigger {
        Trigger(
            workoutID: workoutID,
            openWorkout: services.changes.openWorkout,
            history: services.changes.history,
            exercises: services.changes.exercises
        )
    }

    private struct Trigger: Equatable {
        var workoutID: UUID
        var openWorkout: Int
        var history: Int
        var exercises: Int
    }
}
