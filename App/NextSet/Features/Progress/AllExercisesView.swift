import LiftCore
import LiftData
import SwiftUI

/// All exercises with results, the last done first (docs/DESIGN.md 6.3, drawing 34).
///
/// Identifiers for UI tests: `screen.allExercises`, `allExercises.search`, `progress.filter.all`,
/// `progress.filter.<muscle group>`, `progress.exercise.<exercise UUID>`, `progress.noResults`.
struct AllExercisesView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var overview: ProgressOverview?
    @State private var changes: [UUID: String] = [:]
    @State private var failure: (any Error)?
    @State private var search = ""
    @State private var muscleGroup: MuscleGroup?
    @State private var opened: UUID?

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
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
        // A group that no longer has an exercise (the last one was deleted) filters nothing.
        let group = muscleGroup.flatMap { overview.muscleGroups.contains($0) ? $0 : nil }
        let rows = overview.rows(search: search, muscleGroup: group)
        let unit = settings.weightUnit
        return List {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text("All exercises", comment: "Screen title: the exercise library")
                    .typeStyle(.innerTitle)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                searchField
                if overview.muscleGroups.count > 1 {
                    filter(overview.muscleGroups, selected: group)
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
                    ExerciseRow(
                        ExerciseVisual(row.exercise), name: row.exercise.name, second: changes[row.exercise.id]
                    ) {
                        Text(verbatim: row.lastTopWeightKg.map {
                            LTR.isolate("\(Formatting.weight(kilograms: $0, in: unit)) \(unit.symbol)")
                        } ?? Formatting.blank)
                            .typeStyle(.body)
                            .foregroundStyle(Theme.ink)
                    }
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

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.sub)
                .accessibilityHidden(true)
            TextField(text: $search) {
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

    private func filter(_ groups: [MuscleGroup], selected: MuscleGroup?) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Spacing.xs) {
                chip(RangeTitle.all, isOn: selected == nil, identifier: "progress.filter.all") { muscleGroup = nil }
                ForEach(groups, id: \.self) { group in
                    chip(group.displayName(), isOn: selected == group, identifier: "progress.filter.\(group.rawValue)") {
                        muscleGroup = group
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Muscle group", comment: "Progress, VoiceOver: name of the row of muscle-group filters"))
    }

    private func chip(_ title: String, isOn: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .typeStyle(.second)
                .fontWeight(.medium)
                .foregroundStyle(isOn ? Theme.page : Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(isOn ? Theme.ink : Theme.soft, in: Capsule())
                .frame(minHeight: Theme.Size.minHitTarget)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func load() {
        do {
            let history = try services.workouts.history()
            let exercises = try services.exercises.exercisesByID()
            let result = ProgressOverview(history: history, exercises: exercises, now: services.now())
            var lines: [UUID: String] = [:]
            for row in result.rows {
                let series = History.series(of: row.exercise.id, loadType: row.exercise.loadType, in: history)
                lines[row.exercise.id] = ChangeLine.text(
                    series, loadType: row.exercise.loadType, unit: settings.weightUnit, now: services.now()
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

/// "Up 2.5 kg today", "One rep more on Thursday", "Same as last time": the last workout against the one before.
enum ChangeLine {
    static func text(
        _ series: [ExerciseSeriesPoint], loadType: LoadType, unit: WeightUnit, now: Date,
        calendar: Calendar = .current, language: DisplayLanguage = .app
    ) -> String {
        let bundle = language.bundle
        guard let last = series.last else { return "" }
        guard series.count >= 2 else { return String(localized: "Done once", bundle: bundle) }
        let before = series[series.count - 2]
        let change: String
        if let new = last.topWeightKg, let old = before.topWeightKg, abs(new - old) > 0.0005 {
            let amount = LTR.isolate(
                "\(Formatting.number(Units.convert(abs(new - old), from: .kg, to: unit), maxDecimals: 1)) \(unit.symbol)"
            )
            if loadType.lessWeightIsProgress {
                change = new < old
                    ? String(localized: "\(amount) less help", bundle: bundle)
                    : String(localized: "\(amount) more help", bundle: bundle)
            } else {
                change = new > old
                    ? String(localized: "Up \(amount)", bundle: bundle)
                    : String(localized: "Down \(amount)", bundle: bundle)
            }
        } else if let new = last.totalRepsAtTopWeight, let old = before.totalRepsAtTopWeight, new != old {
            let count = abs(new - old)
            if count == 1 {
                change = new > old
                    ? String(localized: "One rep more", bundle: bundle)
                    : String(localized: "One rep fewer", bundle: bundle)
            } else {
                change = new > old
                    ? String(localized: "\(count) reps more", bundle: bundle)
                    : String(localized: "\(count) reps fewer", bundle: bundle)
            }
        } else {
            return String(localized: "Same as last time", bundle: bundle)
        }
        let days = DayKey(last.date, calendar: calendar).days(to: DayKey(now, calendar: calendar))
        let when: String
        switch days {
        case 0: when = String(localized: "today", bundle: bundle)
        case 1: when = String(localized: "yesterday", bundle: bundle)
        case 2...6:
            let weekday = DateText.weekdayName(
                DayKey(last.date, calendar: calendar).weekday, language: language
            )
            when = String(localized: "on \(weekday)", bundle: bundle)
        default:
            let date = DateText.day(last.date, relativeTo: now, calendar: calendar, language: language)
            when = String(localized: "on \(date)", bundle: bundle)
        }
        return "\(change) \(when)"
    }
}
