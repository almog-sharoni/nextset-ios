import LiftCore
import LiftData
import SwiftUI

/// The restore flow: the summary to confirm, then the result.
struct RestoreSheet: View {
    let model: RestoreModel
    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("Restore", comment: "Restore sheet title"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if isFinished {
                            Button { dismiss() } label: { Text("Done") }
                                .accessibilityIdentifier("restore.done")
                        } else if model.phase != .applying {
                            Button { dismiss() } label: { Text("Cancel") }
                                .accessibilityIdentifier("restore.cancel")
                        }
                    }
                }
        }
        .interactiveDismissDisabled(model.phase == .applying)
        .task { await model.load() }
    }

    private var isFinished: Bool {
        switch model.phase {
        case .done, .failed: true
        case let .summary(summary, _): !summary.hasChanges
        case .reading, .applying: false
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .reading:
            ProgressView { Text("Reading the backup…", comment: "Restore progress") }
        case .applying:
            ProgressView { Text("Restoring…", comment: "Restore progress") }
        case let .summary(summary, exportedAt):
            summaryList(summary, exportedAt: exportedAt)
        case let .done(summary):
            resultList(summary)
        case let .failed(failure):
            failureList(failure)
        }
    }

    private func summaryList(_ summary: RestoreSummary, exportedAt: Date) -> some View {
        List {
            Section {
                if summary.hasChanges {
                    ReasonLine(.info, text: "Nothing has been saved yet. Check what will change, then confirm.")
                } else {
                    ReasonLine(.positive, text: "Nothing to change")
                        .accessibilityIdentifier("restore.nothingToChange")
                    Text("Everything in this backup is already in the app, or the app has a newer version of it.", comment: "Restore: explains Nothing to change")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                LabeledContent {
                    Text(verbatim: DateText.day(exportedAt, relativeTo: services.now(), calendar: .current))
                } label: {
                    Text("Backup date", comment: "Restore summary: when the file was made")
                }
            }
            notes(summary)
            rows(summary)
        }
        .accessibilityIdentifier("restore.summary")
        .safeAreaInset(edge: .bottom) {
            if summary.hasChanges {
                PrimaryButton("Restore this backup", systemImage: "arrow.down.doc") {
                    Task { await model.apply() }
                }
                .accessibilityIdentifier("restore.confirm")
                .padding(Theme.Spacing.m)
                // Opaque: on a material the ink fill of the button turns into a washed-out grey.
                .background(Theme.background)
            }
        }
    }

    private func resultList(_ summary: RestoreSummary) -> some View {
        List {
            Section {
                ReasonLine(.positive, text: "Backup restored")
                    .accessibilityIdentifier("restore.result")
            }
            notes(summary)
            rows(summary)
        }
    }

    private func failureList(_ failure: RestoreFailure) -> some View {
        List {
            Section {
                ReasonLine(.warning, text: failure.message)
                    .accessibilityIdentifier("restore.error")
                Text("Your data was not changed.", comment: "Shown under the title when data could not be read")
                    .foregroundStyle(.secondary)
            }
            Section {
                Text(verbatim: failure.details)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            } header: {
                Text("Details", comment: "Restore error: heading of the technical text")
            }
        }
    }

    @ViewBuilder private func notes(_ summary: RestoreSummary) -> some View {
        if summary.total.removed > 0 || !summary.deactivatedPlans.isEmpty || !summary.closedWorkouts.isEmpty
            || summary.total.skippedLocalNewer > 0 {
            Section {
                if summary.total.removed > 0 {
                    ReasonLine(.warning, text: "Removed records are deleted because the newer version in the backup no longer has them.")
                }
                if summary.total.skippedLocalNewer > 0 {
                    ReasonLine(.info, text: "Skipped records are kept as they are because the app has a newer version.")
                }
                if !summary.deactivatedPlans.isEmpty {
                    ReasonLine(.warning, text: "Only one plan can be active. These plans are switched off:")
                    names(summary.deactivatedPlans)
                }
                if !summary.closedWorkouts.isEmpty {
                    ReasonLine(.warning, text: "Only one workout can be open. These workouts are marked as finished:")
                    names(summary.closedWorkouts)
                }
            } header: {
                Text("Notes", comment: "Restore summary: heading of the remarks")
            }
        }
    }

    private func names(_ names: [String]) -> some View {
        ForEach(Array(names.enumerated()), id: \.offset) { _, name in
            Text(verbatim: name)
        }
    }

    @ViewBuilder private func rows(_ summary: RestoreSummary) -> some View {
        if !summary.rows.isEmpty {
            Section {
                ForEach(summary.rows) { row in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text(row.entity.backupTitle)
                            .font(.headline)
                        Group {
                            if row.counts.new > 0 { Text("New: \(row.counts.new)", comment: "Restore count") }
                            if row.counts.updated > 0 { Text("Updated: \(row.counts.updated)", comment: "Restore count") }
                            if row.counts.removed > 0 { Text("Removed: \(row.counts.removed)", comment: "Restore count") }
                            if row.counts.unchanged > 0 { Text("Unchanged: \(row.counts.unchanged)", comment: "Restore count") }
                            if row.counts.skippedLocalNewer > 0 {
                                Text("Skipped, newer in the app: \(row.counts.skippedLocalNewer)", comment: "Restore count")
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("restore.row.\(row.entity.rawValue)")
                }
            } header: {
                Text("In this backup", comment: "Restore summary: heading of the counts")
            }
        }
    }
}

extension MergeEntity {
    /// The plural name of the kind, for the restore summary.
    var backupTitle: LocalizedStringResource {
        switch self {
        case .exercise: LocalizedStringResource("Exercises", comment: "Restore summary: kind of record")
        case .plan: LocalizedStringResource("Plans", comment: "Restore summary: kind of record")
        case .planDay: LocalizedStringResource("Workout days", comment: "Restore summary: kind of record")
        case .planItem: LocalizedStringResource("Planned exercises", comment: "Restore summary: kind of record")
        case .workout: LocalizedStringResource("Workouts", comment: "Restore summary: kind of record")
        case .workoutExercise: LocalizedStringResource("Exercises in workouts", comment: "Restore summary: kind of record")
        case .set: LocalizedStringResource("Sets", comment: "Restore summary: kind of record")
        case .cardio: LocalizedStringResource("Cardio entries", comment: "Restore summary: kind of record")
        case .bodyMeasurement: LocalizedStringResource("Body measurements", comment: "Restore summary: kind of record")
        case .dailyNutrition: LocalizedStringResource("Nutrition days", comment: "Restore summary: kind of record")
        case .nutritionItem: LocalizedStringResource("Food entries", comment: "Restore summary: kind of record")
        case .savedFood: LocalizedStringResource("Saved foods", comment: "Restore summary: kind of record")
        case .goal: LocalizedStringResource("Goals", comment: "Restore summary: kind of record")
        case .setting: LocalizedStringResource("Settings", comment: "More tab row and screen title")
        }
    }
}
