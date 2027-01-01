import Foundation
import LiftCore
import LiftData
import Observation
import SwiftData

/// Finds the workout that is open in the store.
///
/// The seam between the app shell and the workout store: the shell only needs the id of the open workout.
/// `WorkoutStore` is the implementation the app uses; tests pass their own.
@MainActor
protocol OpenWorkoutFinding {
    /// The id of the open workout; `nil` when no workout is open. With more than one open workout
    /// (which a restore prevents), the one started last.
    func openWorkoutID() throws -> UUID?
}

extension WorkoutStore: OpenWorkoutFinding {
    /// The id of ``WorkoutStore/openWorkout()``.
    func openWorkoutID() throws -> UUID? {
        try openWorkout()?.id
    }
}

/// The one open workout of the app and whether its screen is in front (ARCHITECTURE section 5,
/// docs/DESIGN.md section 3).
///
/// An open workout is global: it is presented as a full-screen cover over the tabs and can be minimised
/// to a mini bar above the tab bar. The coordinator holds only that state; the workout itself lives in
/// the store and is read by the workout screens through its id.
///
/// How the features use it (`@Environment(ActiveWorkoutCoordinator.self)`):
/// - Today, after `services.workouts.start(planDay:)`: `coordinator.open(workoutID:)`.
/// - The logging screen's minimise button: `coordinator.minimise()`.
/// - After finishing or discarding the workout (and after the brief success state of the finish):
///   `coordinator.close()`.
/// - The mini bar (owned by the shell) calls `restore()`.
///
/// The coordinator also follows the store, so it cannot hold a workout the store does not have:
/// - At launch the shell calls ``restoreOpenWorkout(using:)``: an open workout found in the store is
///   presented immediately (crash recovery).
/// - Whenever `StoreChanges.openWorkout` moves, the shell calls ``followStore(using:)``: a workout that
///   became open without the coordinator knowing (an undone discard, a restored backup, a start the
///   feature did not report) is presented; a minimised workout that is no longer open (deleted from
///   History, closed by a restore) loses its mini bar. A workout whose screen is in front is left to
///   that screen: it shows its own end and then calls ``close()``.
@MainActor
@Observable
final class ActiveWorkoutCoordinator {
    /// The id (`WorkoutRecord.id`, `Workout.uuid`) of the open workout; `nil` when none is open.
    private(set) var openWorkoutID: UUID?

    /// Whether the workout screen covers the tabs. The shell binds its full-screen cover to this;
    /// features change it through ``minimise()`` and ``restore()``.
    var isPresented = false

    /// Whether the workout screen is still on the display: until its cover has slid away nothing else can be
    /// presented. The shell reports both ends.
    private(set) var isCoverOnScreen = false

    func coverAppeared() {
        isCoverOnScreen = true
    }

    func coverDismissed() {
        isCoverOnScreen = false
    }

    /// The next workout screen opens the exercise library at once: a workout without a plan has nothing to do yet.
    var opensLibraryNext = false

    /// Creates a coordinator with no open workout.
    init() {}

    /// `true` while a workout is open, in front or minimised.
    var hasOpenWorkout: Bool {
        openWorkoutID != nil
    }

    /// `true` while a workout is open and its screen is minimised: the mini bar is shown.
    var isMinimised: Bool {
        openWorkoutID != nil && !isPresented
    }

    /// Makes `workoutID` the open workout and presents its screen.
    func open(workoutID: UUID) {
        openWorkoutID = workoutID
        isPresented = true
    }

    /// Hides the workout screen and shows the mini bar. The workout stays open.
    func minimise() {
        isPresented = false
    }

    /// Brings the workout screen back in front. Does nothing when no workout is open.
    func restore() {
        guard openWorkoutID != nil else { return }
        isPresented = true
    }

    /// Forgets the open workout after it was finished or discarded: the cover and the mini bar go away.
    func close() {
        isPresented = false
        openWorkoutID = nil
    }

    /// Looks for an open workout in the store and presents it (crash recovery at launch). When the
    /// store has none, a workout the coordinator still holds is closed. When the store cannot be read,
    /// nothing changes.
    /// - Parameter finder: Where to look.
    /// - Returns: `true` when an open workout was found.
    @discardableResult
    func restoreOpenWorkout(using finder: any OpenWorkoutFinding) -> Bool {
        let found: UUID?
        do {
            found = try finder.openWorkoutID()
        } catch {
            return false
        }
        guard let id = found else {
            close()
            return false
        }
        if openWorkoutID != id {
            open(workoutID: id)
        }
        return true
    }

    /// Brings the coordinator in line with the store after the open workout changed there.
    ///
    /// - The store has an open workout the coordinator does not hold: it is presented.
    /// - The store has none and the coordinator's workout is minimised: it is closed.
    /// - The store has none and the workout screen is in front: nothing changes; the screen closes
    ///   itself with ``close()`` when it is done (the finish flow shows a success state first).
    /// - The store cannot be read: nothing changes.
    /// - Parameter finder: Where to look; the app passes `WorkoutStore`.
    func followStore(using finder: any OpenWorkoutFinding) {
        let found: UUID?
        do {
            found = try finder.openWorkoutID()
        } catch {
            return
        }
        if let id = found {
            if openWorkoutID != id {
                open(workoutID: id)
            }
        } else if isMinimised {
            close()
        }
    }
}
