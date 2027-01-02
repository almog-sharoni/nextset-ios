import Foundation
import LiftCore
import Observation
import SwiftData

/// Change counters for one `ModelContainer`, and the cache of its workout history.
///
/// The stores hand out records (values), so a screen cannot observe the models. It observes these
/// counters instead: each one moves when the data it stands for changed, whoever changed it.
///
/// ```swift
/// let changes = StoreChanges.shared(for: context.container)
/// // in a view:
/// .task(id: changes.plans) { reload() }
/// ```
///
/// ``WorkoutStore``, ``PlanStore``, ``ExerciseStore`` and ``BodyStore`` move exactly the counters
/// their change concerns. A save made by anything else on the same container (``BackupStore``,
/// ``SeedStore``, ``RecordStore`` used directly) is seen through the `ModelContext.didSave`
/// notification and moves **all** counters, because nothing says what it changed. Changes that
/// arrive without a save in this process (iCloud sync) are not seen: call ``invalidateAll()``.
@MainActor
@Observable
public final class StoreChanges {
    /// Moves when the open workout was started, edited, finished or discarded.
    public private(set) var openWorkout = 0
    /// Moves when a finished workout was added, edited or deleted: when ``WorkoutStore/history()``
    /// returns something new.
    public private(set) var history = 0
    /// Moves when a cardio entry that is not part of a workout was added, edited or deleted.
    public private(set) var cardio = 0
    /// Moves when a plan, a plan day or a plan item changed.
    public private(set) var plans = 0
    /// Moves when the exercise library changed (also when a finished workout stored a machine
    /// setting on an exercise).
    public private(set) var exercises = 0
    /// Moves when a body measurement or the goal changed.
    public private(set) var body = 0

    @ObservationIgnored private weak var container: ModelContainer?
    @ObservationIgnored private var cachedHistory: [WorkoutRecord]?
    @ObservationIgnored private var ownSaveDepth = 0
    @ObservationIgnored private var observation: ObservationToken?

    private init(container: ModelContainer) {
        self.container = container
        let containerID = ObjectIdentifier(container)
        let token = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            guard let context = notification.object as? ModelContext,
                  ObjectIdentifier(context.container) == containerID
            else { return }
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    self?.foreignSaveHappened()
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.invalidateAll()
                }
            }
        }
        observation = ObservationToken(token)
    }

    // MARK: Shared instances

    private struct Entry {
        weak var container: ModelContainer?
        let changes: StoreChanges
    }

    private static var entries: [ObjectIdentifier: Entry] = [:]

    /// The counters of a container. Every store on a context of the container uses the same
    /// instance, so a change made on one screen is seen on all of them.
    public static func shared(for container: ModelContainer) -> StoreChanges {
        let key = ObjectIdentifier(container)
        if let entry = entries[key], entry.container === container {
            return entry.changes
        }
        // Containers that are gone (tests make many) take their counters with them.
        entries = entries.filter { $0.value.container != nil }
        let changes = StoreChanges(container: container)
        entries[key] = Entry(container: container, changes: changes)
        return changes
    }

    // MARK: The context after a failure

    private struct Successor {
        weak var old: ModelContext?
        var new: ModelContext
    }

    @ObservationIgnored private var successors: [Successor] = []

    /// The context that stands for `context` now: itself, or a new one when a save of it failed.
    public func current(_ context: ModelContext) -> ModelContext {
        successors.first { $0.old === context }?.new ?? context
    }

    /// From now on a new context stands for `context`: it reads what the file holds.
    func replace(_ context: ModelContext) {
        let new = ModelContext(context.container)
        successors.removeAll { $0.old == nil }
        for index in successors.indices where successors[index].new === context { successors[index].new = new }
        successors.append(Successor(old: context, new: new))
        cachedHistory = nil
    }

    // MARK: Invalidation

    /// Moves every counter and drops the cached workout history, so that everything is read again.
    /// Call it after data changed in a way these stores cannot see (a sync that brought records in).
    public func invalidateAll() {
        cachedHistory = nil
        openWorkout += 1
        history += 1
        cardio += 1
        plans += 1
        exercises += 1
        body += 1
    }

    private func foreignSaveHappened() {
        guard ownSaveDepth == 0 else { return }
        invalidateAll()
    }

    // MARK: For the stores

    /// Runs a save that belongs to a change these stores account for themselves.
    func performOwnSave(_ save: () throws -> Void) throws {
        ownSaveDepth += 1
        defer { ownSaveDepth -= 1 }
        do {
            try save()
        } catch {
            // What the context holds now may differ from the cache; read again next time.
            cachedHistory = nil
            throw error
        }
    }

    /// The cached history, loading it with `load` when there is none.
    func history(load: () throws -> [WorkoutRecord]) throws -> [WorkoutRecord] {
        if let cachedHistory {
            return cachedHistory
        }
        let loaded = try load()
        cachedHistory = loaded
        return loaded
    }

    /// Whether the history is in memory. For tests.
    var isHistoryCached: Bool { cachedHistory != nil }

    /// Accounts for a workout that was written (`new`) in place of what was stored (`old`, `nil`
    /// for a new workout).
    func workoutWritten(_ new: WorkoutRecord, replacing old: WorkoutRecord?) {
        if new.isOpen || old?.isOpen == true {
            openWorkout += 1
        }
        guard new.isDone || old?.isDone == true else { return }
        if var cached = cachedHistory {
            cached.removeAll { $0.id == new.id }
            if new.isDone {
                let index = cached.firstIndex { History.isOrderedBefore(new, $0) } ?? cached.endIndex
                cached.insert(new, at: index)
            }
            cachedHistory = cached
        }
        history += 1
    }

    /// Accounts for a workout that was deleted.
    func workoutDeleted(_ old: WorkoutRecord) {
        if old.isOpen {
            openWorkout += 1
        }
        if old.isDone {
            cachedHistory?.removeAll { $0.id == old.id }
            history += 1
        }
    }

    /// Accounts for a change of stand-alone cardio.
    func cardioChanged() {
        cardio += 1
    }

    /// Accounts for a change of plans, plan days or plan items.
    func plansChanged() {
        plans += 1
    }

    /// Accounts for a change of the exercise library.
    func exercisesChanged() {
        exercises += 1
    }

    /// Accounts for a change of body measurements or the goal.
    func bodyChanged() {
        body += 1
    }
}

/// Removes a notification observer when the last reference to it goes away.
private final class ObservationToken: @unchecked Sendable {
    private let token: any NSObjectProtocol

    init(_ token: any NSObjectProtocol) {
        self.token = token
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
    }
}
