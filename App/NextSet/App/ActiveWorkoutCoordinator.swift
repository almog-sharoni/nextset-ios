import Foundation
import LiftCore
import LiftData
import Observation
import SwiftData

/// Finds the workout that is open in the store.
///
/// The seam between the app shell and the workout store: the shell only needs the id of the open workout
/// at launch (crash recovery).
/// TODO(stores): give `WorkoutStore` a conformance (or replace ``StoreOpenWorkoutFinder``) when it exists.
@MainActor
protocol OpenWorkoutFinding {
    /// The id of the open workout; `nil` when no workout is open. With more than one open workout
    /// (which a restore prevents), the one started last.
    func openWorkoutID() throws -> UUID?
}

/// ``OpenWorkoutFinding`` on what `main` offers today: `RecordStore.workoutRecords(status: .open)`.
@MainActor
struct StoreOpenWorkoutFinder: OpenWorkoutFinding {
    /// The context to read.
    let context: ModelContext

    func openWorkoutID() throws -> UUID? {
        try RecordStore(context: context).workoutRecords(status: .open).last?.id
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
/// - Today, after creating an open workout in the store: `coordinator.open(workoutID:)`.
/// - The logging screen's minimise button: `coordinator.minimise()`.
/// - After finishing or discarding the workout: `coordinator.close()`.
/// - The mini bar (owned by the shell) calls `restore()`.
///
/// At launch the shell calls ``restoreOpenWorkout(using:)``: an open workout found in the store is
/// presented immediately (crash recovery).
@MainActor
@Observable
final class ActiveWorkoutCoordinator {
    /// The id (`WorkoutRecord.id`, `Workout.uuid`) of the open workout; `nil` when none is open.
    private(set) var openWorkoutID: UUID?

    /// Whether the workout screen covers the tabs. The shell binds its full-screen cover to this;
    /// features change it through ``minimise()`` and ``restore()``.
    var isPresented = false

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
}
