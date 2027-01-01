import LiftCore
import LiftData
import SwiftUI

/// All exercises with results, the last done first (docs/DESIGN.md 6.3, drawing 34).
///
/// Identifiers for UI tests: `screen.allExercises`, `allExercises.search`, `progress.filter.all`,
/// `progress.filter.<part of the body>`, `progress.exercise.<exercise UUID>`, `progress.noResults`.
struct AllExercisesView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var overview: ProgressOverview?
    @State private var changes: [UUID: String] = [:]
    @State private var failure: (any Error)?
    @State private var search = ""
    @State private var part: BodyPart?
    @State private var opened: UUID?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure, isWholeScreen: true) { load() }
            } else if let overview {
                list(overview)
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { id in
            ExerciseDetailView(exerciseID: id)
        }
        .task(id: services.changes.history &+ services.changes.exercises) { load() }
    }

    private func list(_ overview: ProgressOverview) -> some View {
        // A part that no longer has an exercise (the last one was deleted) filters nothing.
        let part = part.flatMap { overview.parts.contains($0) ? $0 : nil }
        let rows = overview.rows(search: search, part: part)
        let unit = settings.weightUnit
        return List {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text("All exercises", comment: "Screen title: the exercise library")
                    .typeStyle(.innerTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                searchField
                if overview.parts.count > 1 {
                    filter(overview.parts, selected: part)
                        .padding(.horizontal, -Theme.Spacing.margin)
                }
            }
            .padding(.bottom, Theme.Spacing.xs)
            .plainRow()
            if rows.isEmpty {
                EmptyHint(overview.rows.isEmpty ? "No workouts yet" : "No exercises found")
                    .padding(.top, Theme.Spacing.l)
                    .accessibilityIdentifier("progress.noResults")
                    .plainRow()
            }
            ForEach(rows) { row in
                Button { opened = row.exercise.id } label: {
                    exerciseRow(row, unit: unit)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("progress.exercise.\(row.exercise.id.uuidString)")
                .plainRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityIdentifier("screen.allExercises")
    }

    /// The last weight and how it is counted stand at the end of the row; at accessibility text sizes they join the
    /// lines under the name, which then keeps the whole width.
    private func exerciseRow(_ row: ProgressListRow, unit: WeightUnit) -> some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let weight = row.lastTopWeightKg.map { unit.measure(Formatting.weight(kilograms: $0, in: unit)) }
        let caption = weight == nil ? nil : WeightCaption.text(row.exercise.loadType)
        let change = changes[row.exercise.id]
        let second = stacked
            ? [[weight, caption].compactMap { $0 }.joined(separator: " "), change ?? ""]
                .filter { !$0.isEmpty }.joined(separator: "\n")
            : change
        return ExerciseRow(ExerciseVisual(row.exercise), name: row.exercise.name, second: second) {
            if !stacked {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(verbatim: weight ?? Formatting.blank)
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    if let caption {
                        Text(verbatim: caption)
                            .typeStyle(.small)
                            .foregroundStyle(Theme.sub)
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.sub)
                .accessibilityHidden(true)
            TextField(text: $search, prompt: Text("Search", comment: "Prompt of a search field").foregroundStyle(Theme.sub)) {
                Text("Search", comment: "Prompt of a search field")
            }
            .typeStyle(.sentence)
            .autocorrectionDisabled()
            .accessibilityIdentifier("allExercises.search")
        }
        .padding(.horizontal, Theme.Spacing.m)
        .frame(minHeight: 46)
        .background(Theme.soft, in: Capsule())
    }

    private func filter(_ parts: [BodyPart], selected: BodyPart?) -> some View {
        FilterChipRow {
            FilterChip(RangeTitle.all, isSelected: selected == nil, identifier: "progress.filter.all") { part = nil }
            ForEach(parts) { choice in
                FilterChip(
                    choice.displayName(), isSelected: selected == choice, identifier: "progress.filter.\(choice.rawValue)"
                ) {
                    part = choice
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Muscle group", comment: "Progress, VoiceOver: name of the row of muscle-group filters"))
    }

    private func load() {
        do {
            let history = try services.workouts.history()
            let exercises = try services.exercises.exercisesByID()
            let result = ProgressOverview(history: history, exercises: exercises, now: services.now())
            var lines: [UUID: String] = [:]
            for row in result.rows {
                lines[row.exercise.id] = ChangeLine.text(
                    of: row.exercise, in: history, unit: settings.weightUnit, now: services.now()
                )
            }
            overview = result
            changes = lines
            failure = nil
        } catch {
            failure = error
        }
    }
}

private enum RangeTitle {
    static var all: String { ExerciseResultsView.title(ProgressRange.all) }
}

/// "Up 2.5 kg today", "One rep more than last time", "Same as last time": the last workout of an exercise against the
/// time before of the same workout (``FairComparison/lastTime(of:in:)``).
enum ChangeLine {
    static func text(
        of exercise: ExerciseRecord, in history: [WorkoutRecord], unit: WeightUnit, now: Date,
        calendar: Calendar = .current, language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        guard let last = FairComparison.lastTime(of: exercise.id, in: history) else { return "" }
        guard last.count >= 2 else { return String(localized: "Done once", bundle: bundle) }
        let when = when(last.newest.date, now: now, calendar: calendar, language: language)
        // A lighter week, or nothing fair to compare with: only when it was.
        guard let before = last.before else { return String(localized: "Done \(when)", bundle: bundle) }
        let loadType = exercise.loadType
        let new = last.newest.topWeightKg(loadType: loadType)
        let old = before.topWeightKg(loadType: loadType)
        if let new, let old, abs(new - old) > 0.0005 {
            let amount = unit.measure(
                Formatting.number(Units.convert(abs(new - old), from: .kg, to: unit), maxDecimals: 1), in: language
            )
            let change: String
            if loadType.lessWeightIsProgress {
                change = new < old
                    ? String(localized: "\(amount) less help", bundle: bundle)
                    : String(localized: "\(amount) more help", bundle: bundle)
            } else {
                change = new > old
                    ? String(localized: "Up \(amount)", bundle: bundle)
                    : String(localized: "Down \(amount)", bundle: bundle)
            }
            return "\(change) \(when)"
        }
        let newReps = FairComparison.Strength(last.newest, loadType: loadType).totalReps
        let oldReps = FairComparison.Strength(before, loadType: loadType).totalReps
        // Without a scored set there are no reps to compare.
        guard new != nil, old != nil, newReps != oldReps else {
            return String(localized: "Same as last time", bundle: bundle)
        }
        let count = abs(newReps - oldReps)
        if count == 1 {
            return newReps > oldReps
                ? String(localized: "One rep more than last time", bundle: bundle)
                : String(localized: "One rep fewer than last time", bundle: bundle)
        }
        return newReps > oldReps
            ? String(localized: "\(count) reps more than last time", bundle: bundle, locale: language.locale)
            : String(localized: "\(count) reps fewer than last time", bundle: bundle, locale: language.locale)
    }

    /// "today", "yesterday", "on Thursday", "on Mar 2".
    private static func when(_ date: Date, now: Date, calendar: Calendar, language: DisplayLanguage) -> String {
        let bundle = language.bundle
        let days = DayKey(date, calendar: calendar).days(to: DayKey(now, calendar: calendar))
        switch days {
        case 0: return String(localized: "today", bundle: bundle)
        case 1: return String(localized: "yesterday", bundle: bundle)
        case 2...6:
            let weekday = DateText.weekdayName(DayKey(date, calendar: calendar).weekday, language: language)
            return String(localized: "on \(weekday)", bundle: bundle)
        default:
            let day = DateText.day(date, relativeTo: now, calendar: calendar, language: language)
            return String(localized: "on \(day)", bundle: bundle)
        }
    }
}
