import Foundation
import LiftCore
import LiftData
import Observation

/// What a restore would do (or did), ready to show.
struct RestoreSummary: Equatable, Sendable {
    struct Row: Equatable, Identifiable, Sendable {
        let entity: MergeEntity
        let counts: MergeCounts
        var id: String { entity.rawValue }
    }

    /// The kinds of record the backup says something about.
    let rows: [Row]
    let total: MergeCounts
    /// Names of the plans the merge switches off so that one plan stays active.
    let deactivatedPlans: [String]
    /// Names of the open workouts the merge closes so that one workout stays open.
    let closedWorkouts: [String]
    let hasChanges: Bool

    init(plan: MergePlan) {
        rows = MergeEntity.allCases.compactMap { entity in
            let counts = plan.summary[entity]
            return counts == MergeCounts() ? nil : Row(entity: entity, counts: counts)
        }
        total = plan.summary.total
        deactivatedPlans = plan.upserts.plans.filter { plan.deactivatedPlanIDs.contains($0.id) }.map(\.name)
        closedWorkouts = plan.upserts.workouts.filter { plan.closedWorkoutIDs.contains($0.id) }.map(\.name)
        hasChanges = plan.hasChanges
    }
}

/// One restore from a chosen file: read, compare, confirm, apply. Nothing is written before ``apply()``.
@MainActor
@Observable
final class RestoreModel: Identifiable {
    enum Phase: Equatable {
        case reading
        case summary(RestoreSummary, exportedAt: Date)
        case applying
        case done(RestoreSummary)
        case failed(RestoreFailure)
    }

    private(set) var phase: Phase = .reading
    @ObservationIgnored private let url: URL
    @ObservationIgnored private let services: AppServices
    @ObservationIgnored private var document: BackupDocument?

    init(url: URL, services: AppServices) {
        self.url = url
        self.services = services
    }

    /// Reads the file and compares it with the store. Changes nothing.
    func load() async {
        guard document == nil else { return }
        let url = url
        do {
            let document = try await Task.detached(priority: .userInitiated) {
                try BackupFileReader.read(url)
            }.value
            let existing = try services.backup.contents()
            let plan = await Task.detached(priority: .userInitiated) {
                MergePlan.make(document: document, existing: existing)
            }.value
            self.document = document
            phase = .summary(RestoreSummary(plan: plan), exportedAt: document.exportedAt)
        } catch let failure as RestoreFailure {
            phase = .failed(failure)
        } catch {
            phase = .failed(.store(String(describing: error)))
        }
    }

    /// Writes the backup in one save. The plan is made again, in case the store changed meanwhile.
    func apply() async {
        guard let document, case .summary = phase else { return }
        phase = .applying
        // Lets the progress indicator reach the screen before the main actor is busy.
        try? await Task.sleep(for: .milliseconds(100))
        do {
            let plan = try services.backup.restore(document)
            phase = .done(RestoreSummary(plan: plan))
        } catch {
            phase = .failed(.store(String(describing: error)))
        }
    }
}
