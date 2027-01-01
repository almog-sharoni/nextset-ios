import Foundation
import LiftCore
import Observation
import SwiftData

/// What a delete removed, kept as LiftCore records so that it can be put back with the same UUIDs.
public enum UndoSnapshot: Hashable, Sendable {
    /// A set and where it was.
    case set(SetRecord, workoutExerciseID: UUID, workoutID: UUID)
    /// An exercise of a workout, with its sets, and the workout it was in.
    case workoutExercise(WorkoutExerciseRecord, workoutID: UUID)
    /// A workout with its exercises, sets and cardio.
    case workout(WorkoutRecord)
    /// A cardio entry; ``CardioRecord/workoutID`` says where it was.
    case cardio(CardioRecord)
    /// An item of a plan day and the day it was in.
    case planItem(PlanItemRecord, planDayID: UUID)
    /// A plan day with its items, and the plan it was in.
    case planDay(PlanDayRecord, planID: UUID)
    /// A plan with its days and items.
    case plan(PlanRecord)
    /// An exercise of the library as it was before it was deleted or archived.
    case exercise(ExerciseRecord)
    /// A body measurement.
    case bodyMeasurement(BodyMeasurementRecord)

    /// The UUID of the record the snapshot holds.
    public var recordID: UUID {
        switch self {
        case .set(let record, _, _): return record.id
        case .workoutExercise(let record, _): return record.id
        case .workout(let record): return record.id
        case .cardio(let record): return record.id
        case .planItem(let record, _): return record.id
        case .planDay(let record, _): return record.id
        case .plan(let record): return record.id
        case .exercise(let record): return record.id
        case .bodyMeasurement(let record): return record.id
        }
    }
}

/// The kinds of delete that can be undone. Each has the text the undo toast shows.
public enum UndoKind: String, CaseIterable, Hashable, Sendable {
    /// A set was removed from a workout.
    case set
    /// An exercise was removed from a workout.
    case workoutExercise
    /// A finished workout was deleted.
    case workout
    /// The open workout was discarded.
    case discardedWorkout
    /// A cardio entry was deleted.
    case cardio
    /// An exercise was removed from a plan day.
    case planItem
    /// A workout day was deleted from a plan.
    case planDay
    /// A plan was deleted.
    case plan
    /// An exercise without history was deleted from the library.
    case exercise
    /// An exercise with history was archived.
    case archivedExercise
    /// A body measurement was deleted.
    case bodyMeasurement
    /// The rest time of an exercise was changed for good.
    case restTime

    /// The key of the toast text in the app's String Catalog. Following the project rule, the key
    /// is the English text. LiftData has no String Catalog: the app shows it with
    /// `Text(LocalizedStringKey(kind.messageKey))` and holds the Hebrew translation.
    public var messageKey: String {
        switch self {
        case .set: return "Set deleted"
        case .workoutExercise: return "Exercise removed"
        case .workout: return "Workout deleted"
        case .discardedWorkout: return "Workout discarded"
        case .cardio: return "Cardio deleted"
        case .planItem: return "Exercise removed from the plan"
        case .planDay: return "Workout removed from the plan"
        case .plan: return "Plan deleted"
        case .exercise: return "Exercise deleted"
        case .archivedExercise: return "Exercise archived"
        case .bodyMeasurement: return "Measurement deleted"
        case .restTime: return "Rest changed"
        }
    }
}

/// The delete that can be undone right now: what the undo toast shows.
public struct PendingUndo: Identifiable, Hashable, Sendable {
    /// Identifies this registration. A new delete gets a new id, so a toast can restart its
    /// animation and its VoiceOver announcement with `.task(id:)` or `.id(_:)`.
    public let id: UUID
    /// What kind of delete it was.
    public let kind: UndoKind
    /// What was removed, as records.
    public let snapshots: [UndoSnapshot]
    /// When the delete happened.
    public let registeredAt: Date
    /// When the offer to undo ends.
    public let expiresAt: Date

    /// The String Catalog key of the toast text (see ``UndoKind/messageKey``).
    public var messageKey: String { kind.messageKey }

    /// Whether the offer has ended at `now`.
    public func isExpired(at now: Date = Date()) -> Bool {
        now >= expiresAt
    }
}

/// Keeps the last delete so that it can be undone.
///
/// The app creates one service, puts it in the environment and passes it to every delete of the
/// stores (their `undo:` parameter). The store removes the records, then registers what it removed
/// together with the way to put it back. `UndoToast` shows ``pending`` and calls
/// ``performUndo()``. Undo re-inserts the records with the same UUIDs.
///
/// Only the last delete is kept: a new one replaces it. The offer ends by itself after
/// ``duration`` seconds (at least 5, SPEC; not between ``hold()`` and ``release(now:)``), when ``dismiss()`` is called, or with the first undo.
@MainActor
@Observable
public final class UndoService {
    /// The shortest time an undo stays on offer, in seconds.
    public nonisolated static let minimumDuration: TimeInterval = 5

    /// How long a new undo stays on offer, in seconds. Values below ``minimumDuration`` count as
    /// ``minimumDuration``. The app may raise it, for example while VoiceOver is running.
    public var duration: TimeInterval = UndoService.minimumDuration

    /// The delete that can be undone now; `nil` when there is none.
    public private(set) var pending: PendingUndo?

    /// `true` between ``hold()`` and ``release(now:)``.
    public private(set) var isHeld = false

    @ObservationIgnored private var restore: (@MainActor (Date) throws -> Void)?
    @ObservationIgnored private var expiry: Task<Void, Never>?

    /// Creates a service with nothing to undo.
    public init() {}

    /// `true` while there is something to undo.
    public var canUndo: Bool { pending != nil }

    /// Registers a delete that just happened. It replaces the one registered before.
    ///
    /// The stores call this; a feature calls it only for a delete it carries out itself.
    /// - Parameters:
    ///   - kind: What kind of delete it was.
    ///   - snapshots: What was removed, as records.
    ///   - now: The time of the delete.
    ///   - restore: Puts the records back and saves. It is given the time of the undo, for the
    ///     `updatedAt` of what it has to stamp, and runs at most once.
    /// - Returns: The registration, as ``pending`` holds it.
    @discardableResult
    public func register(
        kind: UndoKind,
        snapshots: [UndoSnapshot],
        now: Date = Date(),
        restore: @escaping @MainActor (_ now: Date) throws -> Void
    ) -> PendingUndo {
        let registration = PendingUndo(
            id: UUID(),
            kind: kind,
            snapshots: snapshots,
            registeredAt: now,
            expiresAt: now.addingTimeInterval(offerTime)
        )
        pending = registration
        self.restore = restore
        startExpiry(of: registration.id)
        return registration
    }

    /// Keeps what can be undone on offer until ``release(now:)``: the list of a workout is open, and its Undo stays for as
    /// long as the list does. A delete that is registered meanwhile replaces the one before and is held too.
    /// ``dismiss()`` and ``performUndo(now:)`` work as always.
    public func hold() {
        isHeld = true
        expiry?.cancel()
        expiry = nil
    }

    /// Ends ``hold()``: from now on the usual time runs. Without a hold it does nothing.
    /// - Parameter now: The time of the release.
    public func release(now: Date = Date()) {
        guard isHeld else { return }
        isHeld = false
        guard let held = pending else { return }
        // The same registration: a toast does not come in again.
        pending = PendingUndo(
            id: held.id, kind: held.kind, snapshots: held.snapshots, registeredAt: held.registeredAt,
            expiresAt: now.addingTimeInterval(offerTime)
        )
        startExpiry(of: held.id)
    }

    private var offerTime: TimeInterval { max(duration, Self.minimumDuration) }

    private func startExpiry(of id: UUID) {
        expiry?.cancel()
        expiry = nil
        guard !isHeld else { return }
        let seconds = offerTime
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.endOffer(id)
        }
    }

    /// Puts back what the last delete removed, with the same UUIDs, and saves.
    ///
    /// The offer ends with the call whether it succeeds or not: after a failure the data may be
    /// partly restored, and a second attempt could not tell.
    ///
    /// A record that stands on its own (a workout, a plan, an exercise, a measurement, stand-alone
    /// cardio) comes back exactly as it was, `updatedAt` included. A record that goes back into a
    /// parent (a set, an exercise of a workout, cardio of a workout, a plan day, a plan item)
    /// comes back with the same UUID and values; the parent, and where LiftCore says so the record
    /// itself, get `updatedAt = now`.
    /// - Parameter now: The time of the undo.
    /// - Returns: The registration that was undone; `nil` when there was nothing to undo.
    /// - Throws: ``StoreError`` when the records could not be put back.
    @discardableResult
    public func performUndo(now: Date = Date()) throws(StoreError) -> PendingUndo? {
        guard let registration = pending, let restore else {
            clear()
            return nil
        }
        clear()
        do {
            try restore(now)
        } catch let error as StoreError {
            throw error
        } catch {
            throw StoreError.storage(String(describing: error))
        }
        return registration
    }

    /// Ends the offer without undoing: the toast was swiped away, or the user moved on.
    public func dismiss() {
        clear()
    }

    /// Ends the offer when its time is over at `now`. The service does this by itself with a
    /// timer; the call is for code that has its own clock (and for tests). While it is held nothing ends.
    public func expire(now: Date = Date()) {
        if !isHeld, let pending, pending.isExpired(at: now) {
            clear()
        }
    }

    private func endOffer(_ id: UUID) {
        if !isHeld, pending?.id == id {
            clear()
        }
    }

    private func clear() {
        expiry?.cancel()
        expiry = nil
        pending = nil
        restore = nil
    }
}
