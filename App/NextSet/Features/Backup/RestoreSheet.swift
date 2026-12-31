import LiftCore
import LiftData
import SwiftUI

/// The restore flow (docs/DESIGN.md 6.4): what would change, to confirm; then that it is back.
struct RestoreSheet: View {
    let model: RestoreModel
    /// Called when the sheet is closed after the store has what the copy holds.
    var onRestored: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(AppServices.self) private var services
    @State private var showsDetails = false

    var body: some View {
        content
            .screenBackground()
            .workoutColors(.petrol)
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled(model.phase == .applying)
            .task { await model.load() }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .reading:
            progress(Text("Reading the backup…", comment: "Restore progress"))
        case .applying:
            progress(Text("Restoring…", comment: "Restore progress"))
        case let .summary(summary, exportedAt):
            if summary.hasChanges {
                summaryPage(summary, exportedAt: exportedAt)
            } else {
                resultPage(
                    title: String(localized: "Everything in this copy is already here.", bundle: .appLanguage, comment: "Restore: nothing changes"),
                    sentence: nil, identifier: "restore.nothingToChange", button: "OK", summary: summary
                )
            }
        case let .done(summary):
            resultPage(
                title: String(localized: "All back", bundle: .appLanguage, comment: "Restore: finished"),
                sentence: RestoreText.done(summary), identifier: "restore.result", button: "Done", summary: summary
            )
        case let .failed(failure):
            failurePage(failure)
        }
    }

    private func progress(_ text: Text) -> some View {
        ProgressView { text }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: What would change

    private func summaryPage(_ summary: RestoreSummary, exportedAt: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetHeader(
                    verbatim: String(localized: "Restore this copy?", bundle: .appLanguage, comment: "Restore: title"),
                    second: String(
                        localized: "From \(Self.longDate(exportedAt)). Nothing is saved yet.", bundle: .appLanguage,
                        comment: "Restore: when the copy was made"
                    )
                ) { dismiss() }
                VStack(spacing: 0) {
                    let order: [MergeEntity] = [.workout, .exercise, .plan, .bodyMeasurement]
                    let rows = summary.rows
                        .filter { RestoreText.title(of: $0.entity) != nil }
                        .sorted { (order.firstIndex(of: $0.entity) ?? order.count) < (order.firstIndex(of: $1.entity) ?? order.count) }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { RowLine() }
                        countRow(row)
                    }
                }
                .padding(.top, Theme.Spacing.l)
                notes(summary, exportedAt: exportedAt)
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.m)
        }
        .accessibilityIdentifier("restore.summary")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Theme.Spacing.s) {
                MainButton("Restore") { Task { await model.apply() } }
                    .accessibilityIdentifier("restore.confirm")
                QuietButton("Leave everything as it is") { dismiss() }
                    .accessibilityIdentifier("restore.cancel")
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.page)
        }
    }

    private func countRow(_ row: RestoreSummary.Row) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.s) {
            Text(RestoreText.title(of: row.entity) ?? row.entity.backupTitle)
                .typeStyle(.body)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: RestoreText.counts(row.counts, of: row.entity))
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
        .frame(minHeight: 54)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("restore.row.\(row.entity.rawValue)")
    }

    private func notes(_ summary: RestoreSummary, exportedAt: Date) -> some View {
        var lines: [String] = []
        let newer = (try? services.workouts.history())?.filter { $0.startedAt > exportedAt }.count ?? 0
        let date = DateText.day(exportedAt, relativeTo: services.now())
        if newer == 1 {
            lines.append(String(
                localized: "Newer things on this iPhone stay. Your workout since \(date) is kept.", bundle: .appLanguage,
                comment: "Restore: one workout is newer than the copy"
            ))
        } else if newer > 1 {
            lines.append(String(
                localized: "Newer things on this iPhone stay. Your \(newer) workouts since \(date) are kept.", bundle: .appLanguage,
                comment: "Restore: what is newer than the copy"
            ))
        } else if summary.total.skippedLocalNewer > 0 {
            lines.append(String(localized: "Newer things on this iPhone stay.", bundle: .appLanguage, comment: "Restore: note"))
        }
        if summary.total.removed > 0 {
            lines.append(String(
                localized: "Removed records are deleted because the newer version in the backup no longer has them.", bundle: .appLanguage
            ))
        }
        if !summary.deactivatedPlans.isEmpty {
            lines.append(String(localized: "Only one plan can be active. These plans are switched off:", bundle: .appLanguage)
                + " " + summary.deactivatedPlans.map(LTR.isolate).joined(separator: ", "))
        }
        if !summary.closedWorkouts.isEmpty {
            lines.append(String(localized: "Only one workout can be open. These workouts are marked as finished:", bundle: .appLanguage)
                + " " + summary.closedWorkouts.map(LTR.isolate).joined(separator: ", "))
        }
        return Group {
            if !lines.isEmpty {
                HStack(alignment: .top, spacing: Theme.Spacing.s) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(WorkoutColors.petrol.text)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        ForEach(lines, id: \.self) { Text(verbatim: $0) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .typeStyle(.second)
                .foregroundStyle(Theme.ink)
                .padding(18)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: Theme.Radius.form, style: .continuous))
                .padding(.top, Theme.Spacing.l)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("restore.notes")
            }
        }
    }

    // MARK: The end

    private func resultPage(
        title: String, sentence: String?, identifier: String, button: LocalizedStringResource, summary: RestoreSummary
    ) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                circle("checkmark")
                    .padding(.top, 44)
                Text(verbatim: title)
                    .typeStyle(.largeSheetTitle)
                    .foregroundStyle(Theme.ink)
                    .balanced()
                    .padding(.top, 18)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
                if let sentence {
                    Text(verbatim: sentence)
                        .typeStyle(.sentence)
                        .foregroundStyle(Theme.sub)
                        .balanced()
                        .padding(.top, 6)
                        .accessibilityIdentifier("restore.added")
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Spacing.margin)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MainButton(button) {
                dismiss()
                onRestored()
            }
            .accessibilityIdentifier("restore.done")
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.vertical, Theme.Spacing.xs)
        }
        .presentationDetents([.medium, .large])
    }

    private func failurePage(_ failure: RestoreFailure) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetHeader(verbatim: failure.message.inAppLanguage) { dismiss() }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("restore.error")
                Text("Your data was not changed.", comment: "Shown under the title when data could not be read")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .padding(.top, Theme.Spacing.xs)
                if let details = failure.details {
                    TextButton("Technical details", kind: .neutral) { showsDetails.toggle() }
                        .accessibilityIdentifier("restore.details")
                        .padding(.top, Theme.Spacing.l)
                    if showsDetails {
                        Text(verbatim: details)
                            .font(.footnote.monospaced())
                            .foregroundStyle(Theme.sub)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.margin)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MainButton("OK") { dismiss() }
                .accessibilityIdentifier("restore.done")
                .padding(.horizontal, Theme.Spacing.margin)
                .padding(.vertical, Theme.Spacing.xs)
                .background(Theme.page)
        }
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 34, weight: .bold))
            .foregroundStyle(WorkoutColors.petrol.text)
            .frame(width: 76, height: 76)
            .background(WorkoutColors.petrol.disc, in: Circle())
            .accessibilityHidden(true)
    }

    private static func longDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: DisplayLanguage.app.locale).day().month(.wide).year())
    }
}

/// The words of the restore sheet.
enum RestoreText {
    /// The kinds a person knows; the parts of a workout or a plan are counted with it.
    static func title(of entity: MergeEntity) -> LocalizedStringResource? {
        switch entity {
        case .workout: "Workouts"
        case .exercise: "Exercises"
        case .plan: "Plans"
        case .bodyMeasurement: "Weight and waist"
        case .cardio: "Walks and runs"
        case .goal: "Goals"
        case .dailyNutrition: "Nutrition days"
        case .savedFood: "Saved foods"
        case .setting, .planDay, .planItem, .workoutExercise, .set, .nutritionItem: nil
        }
    }

    /// "1 new, 36 already here"; "23 are already here" when nothing else happens.
    static func counts(_ counts: MergeCounts, of entity: MergeEntity = .workout, language: DisplayLanguage = .app) -> String {
        let bundle = language.bundle
        let locale = language.locale
        var parts: [String] = []
        // Hebrew has a word of its own for one new workout or exercise.
        if counts.new == 1, entity == .workout || entity == .exercise {
            parts.append(String(localized: "1 new", bundle: bundle, locale: locale))
        } else if counts.new > 0 { parts.append(String(localized: "\(counts.new) new", bundle: bundle, locale: locale)) }
        if counts.updated > 0 { parts.append(String(localized: "\(counts.updated) changed", bundle: bundle, locale: locale)) }
        if counts.removed > 0 { parts.append(String(localized: "\(counts.removed) removed", bundle: bundle, locale: locale)) }
        let here = counts.unchanged + counts.skippedLocalNewer
        if here > 0 {
            if parts.isEmpty {
                return String(localized: "\(here) are already here", bundle: bundle, locale: locale)
            }
            parts.append(String(localized: "\(here) already here", bundle: bundle, locale: locale))
        }
        return parts.joined(separator: ", ")
    }

    /// "1 exercise and 4 weigh-ins were added. 1 plan was updated."; `nil` when neither can be said.
    static func done(_ summary: RestoreSummary, language: DisplayLanguage = .app) -> String? {
        let bundle = language.bundle
        let locale = language.locale
        var added: [String] = []
        var updated = 0
        for row in summary.rows {
            let new = row.counts.new
            if new > 0 {
                switch row.entity {
                case .workout: added.append(new == 1
                    ? String(localized: "1 workout", bundle: bundle)
                    : String(localized: "\(new) workouts", bundle: bundle, locale: locale))
                case .exercise: added.append(TodayText.exerciseCount(new, language: language))
                case .plan: added.append(new == 1
                    ? String(localized: "1 plan", bundle: bundle)
                    : String(localized: "\(new) plans", bundle: bundle, locale: locale))
                case .bodyMeasurement: added.append(new == 1
                    ? String(localized: "1 weigh-in", bundle: bundle)
                    : String(localized: "\(new) weigh-ins", bundle: bundle, locale: locale))
                case .cardio: added.append(new == 1
                    ? String(localized: "1 walk or run", bundle: bundle)
                    : String(localized: "\(new) walks and runs", bundle: bundle, locale: locale))
                default: break
                }
            }
            if title(of: row.entity) != nil { updated += row.counts.updated }
        }
        var sentences: [String] = []
        if !added.isEmpty {
            let list = added.formatted(.list(type: .and).locale(locale))
            sentences.append(String(localized: "Added: \(list).", bundle: bundle))
        }
        if updated > 0 {
            sentences.append(updated == 1
                ? String(localized: "1 thing was updated.", bundle: bundle)
                : String(localized: "\(updated) things were updated.", bundle: bundle, locale: locale))
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: " ")
    }
}

extension MergeEntity {
    /// The plural name of the kind, for the restore summary.
    var backupTitle: LocalizedStringResource {
        switch self {
        case .exercise: "Exercises"
        case .plan: "Plans"
        case .planDay: "Workout days"
        case .planItem: "Planned exercises"
        case .workout: "Workouts"
        case .workoutExercise: "Exercises in workouts"
        case .set: "Sets"
        case .cardio: "Cardio entries"
        case .bodyMeasurement: "Body measurements"
        case .dailyNutrition: "Nutrition days"
        case .nutritionItem: "Food entries"
        case .savedFood: "Saved foods"
        case .goal: "Goals"
        case .setting: "Settings"
        }
    }
}
