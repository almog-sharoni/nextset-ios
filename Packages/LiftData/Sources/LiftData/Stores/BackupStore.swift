import Foundation
import LiftCore
import SwiftData

/// Exports the whole store as a LiftCore `BackupDocument` and restores one.
///
/// A restore has two steps, so that the app can show what will happen before anything is written:
/// ``mergePlan(for:)`` compares the document with the store and changes nothing;
/// ``apply(_:)`` writes the plan in one save.
@MainActor
public struct BackupStore {
    /// The context the store reads and writes.
    public var context: ModelContext { StoreChanges.shared(for: given.container).current(given) }
    private let given: ModelContext

    /// The settings that are exported with the records and set by a restore; `nil` to leave
    /// settings out (the export then has no settings and a restore changes none).
    public let settings: SharedSettings?

    /// Creates a backup store.
    /// - Parameters:
    ///   - context: The context to read and write, normally the container's `mainContext`.
    ///   - settings: The settings to export and restore; `nil` (the default) for records only.
    public init(context: ModelContext, settings: SharedSettings? = nil) {
        given = context
        self.settings = settings
    }

    /// Everything in the store, plus the settings snapshot, in normal form.
    public func contents() throws -> BackupContents {
        try RecordStore(context: context).contents(settings: settings?.snapshot() ?? [:])
    }

    /// Everything in the store as a backup document.
    /// - Parameters:
    ///   - now: The time written as `exportedAt`.
    ///   - appVersion: The version written into the header; by default the running app's
    ///     (see ``appVersion(bundle:)``).
    public func exportDocument(now: Date = Date(), appVersion: String? = nil) throws -> BackupDocument {
        try BackupDocument(
            exportedAt: now,
            appVersion: appVersion ?? Self.appVersion(),
            contents: contents()
        )
    }

    /// Everything in the store as the JSON of a backup file (`BackupCoder.encode`).
    /// - Parameters:
    ///   - now: The time written as `exportedAt`.
    ///   - appVersion: The version written into the header; by default the running app's.
    public func exportData(now: Date = Date(), appVersion: String? = nil) throws -> Data {
        try BackupCoder.encode(exportDocument(now: now, appVersion: appVersion))
    }

    /// What restoring `document` would do: the counts to confirm and the records to write.
    /// Nothing is changed.
    ///
    /// After a restore at most one plan is active and at most one workout is open. The plans the
    /// merge switches off and the workouts it closes for that are named in
    /// `MergePlan.deactivatedPlanIDs` and `MergePlan.closedWorkoutIDs` (to tell the user) and are
    /// already among `MergePlan.upserts`, so ``apply(_:)`` needs no extra step for them.
    public func mergePlan(for document: BackupDocument) throws -> MergePlan {
        try MergePlan.make(document: document, existing: contents())
    }

    /// Writes a merge plan: every record of `plan.upserts` is inserted or updated by UUID with its
    /// children (children that are not listed are deleted), the cardio entries of
    /// `plan.deletedStandaloneCardioIDs` that still stand on their own are deleted, and the
    /// settings of the plan are set. `updatedAt` values are written as given. The upserts include
    /// the store's own plans and workouts that the merge switched off or closed
    /// (`plan.deactivatedPlanIDs`, `plan.closedWorkoutIDs`).
    ///
    /// The plan is written in one `save()`. Changes the context held before the call are saved
    /// first, in a save of their own, so that they do not depend on the restore. When writing or
    /// saving the plan fails, the context is rolled back to that point: nothing of the plan is
    /// kept and nothing else is lost. Settings are only set after the save succeeded.
    ///
    /// The plan holds whole records and replaces what the store has under the same UUIDs, so it
    /// must be applied to the store it was made against. When anything may have been written since
    /// (the confirmation screen stayed open, a widget or an intent logged something), call
    /// ``restore(_:)`` instead, which makes the plan again.
    /// - Parameter plan: A plan made by ``mergePlan(for:)`` against the current store.
    /// - Throws: The SwiftData error of a failed lookup or save.
    public func apply(_ plan: MergePlan) throws {
        let upserts = plan.upserts
        // Unrelated unsaved edits must not be part of the restore's all-or-nothing save.
        try context.saveOrForget()
        let context = context
        do {
            let session = UpsertSession(context: context)
            try session.preload()
            for record in upserts.exercises {
                try session.upsert(Exercise.self, record)
            }
            for record in upserts.plans {
                try session.upsert(Plan.self, record)
            }
            for record in upserts.workouts {
                try session.upsert(Workout.self, record)
            }
            for uuid in plan.deletedStandaloneCardioIDs {
                if let entry = try session.find(CardioEntry.self, uuid: uuid), entry.workout == nil {
                    session.deleteTree(entry)
                }
            }
            for record in upserts.cardio {
                try session.upsertCardio(record)
            }
            for record in upserts.bodyMeasurements {
                try session.upsert(BodyMeasurement.self, record)
            }
            for record in upserts.dailyNutrition {
                try session.upsert(DailyNutrition.self, record)
            }
            for record in upserts.savedFoods {
                try session.upsert(SavedFood.self, record)
            }
            for record in upserts.goals {
                try session.upsert(Goal.self, record)
            }
            try session.finish()
            try context.save()
        } catch {
            context.forget()
            throw error
        }
        if !upserts.settings.isEmpty {
            settings?.apply(snapshot: upserts.settings)
        }
    }

    /// Restores a document in one call: makes the merge plan and applies it.
    /// - Returns: The plan that was applied, for its summary.
    @discardableResult
    public func restore(_ document: BackupDocument) throws -> MergePlan {
        let plan = try mergePlan(for: document)
        try apply(plan)
        return plan
    }

    /// The version text for the header of a backup: `"<version> (<build>)"` from the Info.plist of
    /// `bundle`, for example `"1.0 (12)"`. Parts that are missing are left out; `""` when both are.
    public nonisolated static func appVersion(bundle: Bundle = .main) -> String {
        let version = AppGroup.infoString("CFBundleShortVersionString", in: bundle)
        let build = AppGroup.infoString("CFBundleVersion", in: bundle)
        switch (version, build) {
        case let (version?, build?): return "\(version) (\(build))"
        case let (version?, nil): return version
        case let (nil, build?): return "(\(build))"
        case (nil, nil): return ""
        }
    }
}
