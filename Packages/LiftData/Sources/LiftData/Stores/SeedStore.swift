import Foundation
import LiftCore
import SwiftData

/// What a ``SeedStore`` call added to the store.
public struct SeedResult: Hashable, Sendable {
    /// The number of library exercises that were inserted (0 when all were there already).
    public var insertedExercises: Int
    /// `true` when the example plan was inserted.
    public var insertedExamplePlan: Bool

    /// Creates a result.
    public init(insertedExercises: Int = 0, insertedExamplePlan: Bool = false) {
        self.insertedExercises = insertedExercises
        self.insertedExamplePlan = insertedExamplePlan
    }
}

/// Installs the built-in data of LiftCore's `SeedData`: the exercise library and, when the user
/// chose it, the example plan.
///
/// Seeding only ever **adds** what is missing, matched by UUID. An exercise or plan that is
/// already in the store is left exactly as it is, so edits made after the first install are never
/// overwritten and calling the same method twice changes nothing.
///
/// Call it when the first-launch choice is made, not on every launch: a seeded exercise that the
/// user deleted later would come back.
@MainActor
public struct SeedStore {
    /// The `updatedAt` given to seeded records: LiftCore's `SeedData.seedUpdatedAt`, 1 January 1970.
    ///
    /// Seeded records are not edits. With a date older than any edit, anything the user changes
    /// later and anything a restored backup holds is newer and wins a merge.
    public nonisolated static let seedDate = SeedData.seedUpdatedAt

    /// The context the store reads and writes.
    public var context: ModelContext { StoreChanges.shared(for: given.container).current(given) }
    private let given: ModelContext

    /// Creates a seed store on a context, normally the container's `mainContext`.
    public init(context: ModelContext) {
        given = context
    }

    /// Inserts the exercises of `SeedData.exerciseLibrary` that are not in the store yet.
    /// - Parameter save: `false` to leave saving to the caller.
    /// - Returns: The number of exercises inserted.
    @discardableResult
    public func installExerciseLibrary(save: Bool = true) throws -> Int {
        let session = UpsertSession(context: context)
        try session.preload()
        let inserted = try installExerciseLibrary(in: session)
        try session.finish()
        if save {
            try context.saveOrForget()
        }
        return inserted
    }

    /// Inserts `SeedData.examplePlan` when no plan with its UUID is in the store, after making sure
    /// the exercise library is installed. Other plans are not touched; when the example plan is
    /// inserted as the active one, making the others inactive is the caller's job.
    /// - Parameters:
    ///   - isActive: Whether the inserted plan is the active one.
    ///   - sortOrder: The position of the inserted plan among the saved plans.
    ///   - save: `false` to leave saving to the caller.
    /// - Returns: What was inserted.
    @discardableResult
    public func installExamplePlan(
        isActive: Bool = true,
        sortOrder: Int = 0,
        save: Bool = true
    ) throws -> SeedResult {
        let session = UpsertSession(context: context)
        try session.preload()
        var result = SeedResult()
        result.insertedExercises = try installExerciseLibrary(in: session)
        let plan = SeedData.examplePlan(isActive: isActive, sortOrder: sortOrder, updatedAt: Self.seedDate)
        if try session.find(Plan.self, uuid: plan.id) == nil {
            try session.upsert(Plan.self, plan)
            result.insertedExamplePlan = true
        }
        try session.finish()
        if save {
            try context.saveOrForget()
        }
        return result
    }

    /// Installs the exercise library and, when asked, the example plan as the active plan.
    /// - Parameters:
    ///   - examplePlan: `true` for "start with the example plan", `false` for "build my own".
    ///   - save: `false` to leave saving to the caller.
    /// - Returns: What was inserted.
    @discardableResult
    public func install(examplePlan: Bool, save: Bool = true) throws -> SeedResult {
        if examplePlan {
            return try installExamplePlan(save: save)
        }
        return try SeedResult(insertedExercises: installExerciseLibrary(save: save))
    }

    /// Sets up the plan a new user chose, or changes the choice: installs the exercise library and
    /// applies `SeedData.exampleSetup` to the store, in one save. Nothing of the user's own is
    /// removed, and asking twice changes nothing the second time.
    ///
    /// Unlike ``installExamplePlan(isActive:sortOrder:save:)`` it may remove an example plan that
    /// was never touched, and it keeps at most one plan active.
    /// - Parameters:
    ///   - choice: The example plan wanted; `nil` for "build my own".
    ///   - firstWeekday: The first day of the user's week, 1 = Sunday … 7 = Saturday.
    ///   - ownPlanName: The name of the empty plan for "build my own".
    ///   - now: The `updatedAt` of what counts as an edit.
    /// - Returns: The changes that were made to the plans.
    @discardableResult
    public func setUpPlan(
        example choice: SeedData.ExampleChoice?,
        firstWeekday: Int,
        ownPlanName: String,
        now: Date = Date()
    ) throws -> SeedData.ExampleSetupChange {
        try installExerciseLibrary()
        let context = context
        let records = RecordStore(context: context)
        let change = try SeedData.exampleSetup(
            choosing: choice,
            firstWeekday: firstWeekday,
            plans: records.planRecords(),
            hasWorkouts: records.count(Workout.self) > 0,
            ownPlanName: ownPlanName,
            now: now
        )
        guard !change.isEmpty else { return change }
        do {
            for id in change.removedPlanIDs {
                try records.delete(Plan.self, uuid: id, now: now, save: false)
            }
            for plan in change.upserts {
                try records.upsert(plan, save: false)
            }
            try context.save()
        } catch {
            context.forget()
            throw error
        }
        return change
    }

    private func installExerciseLibrary(in session: UpsertSession) throws -> Int {
        var inserted = 0
        for record in SeedData.exerciseLibrary(updatedAt: Self.seedDate) {
            if try session.find(Exercise.self, uuid: record.id) == nil {
                try session.upsert(Exercise.self, record)
                inserted += 1
            }
        }
        return inserted
    }
}
