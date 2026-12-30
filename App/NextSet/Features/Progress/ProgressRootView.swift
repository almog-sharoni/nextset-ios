import LiftCore
import LiftData
import SwiftUI

/// Root screen of the Progress tab (docs/DESIGN.md 4.4): the records of the last weeks and the
/// exercises that have history, each with its last top set, the day and a trend.
///
/// The shell shows this view inside the tab's `NavigationStack`. A row pushes `ExerciseDetailView`.
///
/// Identifiers for UI tests: `screen.progress` (the list, or the empty state),
/// `progress.record.<row>` (row from 0), `progress.records.none`, `progress.filter.all`,
/// `progress.filter.<muscle group>`, `progress.exercise.<exercise UUID>` (its label holds the name, the
/// last top set, the day and the trend), `progress.noResults`, and in test builds `progress.samples`.
struct ProgressRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var overview: ProgressOverview?
    @State private var failure: (any Error)?
    @State private var search = ""
    @State private var muscleGroup: MuscleGroup?

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let overview {
                if overview.rows.isEmpty {
                    EmptyState(
                        systemImage: "chart.line.uptrend.xyaxis",
                        title: "No history yet",
                        message: "Finish a workout and your exercises appear here with charts and records."
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .screenBackground()
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AppTab.progress.screenAccessibilityIdentifier)
                } else {
                    list(overview)
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(Text(AppTab.progress.title))
        .toolbar {
            // Until Progress is rebuilt with its rows (docs/DESIGN.md 6.3) the two screens below it open from here.
            ToolbarItemGroup(placement: .topBarLeading) {
                DestinationLink(destination: .history)
                DestinationLink(destination: .body)
            }
            if LaunchEnvironment.options.showsGallery {
                ToolbarItem(placement: .topBarTrailing) {
                    // Test builds only: charts of made-up histories.
                    NavigationLink {
                        ProgressSamplesView()
                    } label: {
                        Image(systemName: "testtube.2")
                            .accessibilityLabel(Text(verbatim: "Chart samples"))
                    }
                    .accessibilityIdentifier("progress.samples")
                }
            }
        }
        // Reads when the screen appears and again when the history or the library changed.
        .task(id: Trigger(history: services.changes.history, library: services.changes.exercises)) {
            load()
        }
    }

    // MARK: List

    private func list(_ overview: ProgressOverview) -> some View {
        let now = services.now()
        let isSearching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        // A group that no longer has an exercise (the last one was deleted) filters nothing.
        let group = muscleGroup.flatMap { overview.muscleGroups.contains($0) ? $0 : nil }
        let rows = overview.rows(search: search, muscleGroup: group)
        return List {
            if !isSearching {
                Section {
                    if overview.recentRecords.isEmpty {
                        Text(
                            "No new records in the last \(ProgressOverview.recentDays) days",
                            comment: "Progress: the section of recent records has nothing to show; the number is 30"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("progress.records.none")
                    } else {
                        ForEach(Array(overview.recentRecords.enumerated()), id: \.element.id) { index, record in
                            recordRow(record, now: now)
                                .accessibilityIdentifier("progress.record.\(index)")
                        }
                    }
                } header: {
                    Text("Recent records", comment: "Progress: heading of the personal records of the last weeks")
                }
            }

            Section {
                if overview.muscleGroups.count > 1 {
                    filter(overview.muscleGroups, selected: group)
                        .listRowInsets(EdgeInsets())
                }
                if rows.isEmpty {
                    noResults(isSearching: isSearching)
                } else {
                    ForEach(rows) { row in
                        exerciseRow(row, now: now)
                    }
                }
            } header: {
                Text("Exercises", comment: "Progress: heading of the exercises that have history")
            }
        }
        .accessibilityIdentifier(AppTab.progress.screenAccessibilityIdentifier)
        .searchable(
            text: $search,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text("Search exercises", comment: "Prompt of the search field of the exercise picker")
        )
    }

    /// The muscle groups that have an exercise with history, and "All".
    private func filter(_ groups: [MuscleGroup], selected: MuscleGroup?) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Spacing.xs) {
                Chip("All", isSelected: selected == nil) {
                    muscleGroup = nil
                }
                .accessibilityIdentifier("progress.filter.all")
                ForEach(groups, id: \.self) { group in
                    Chip(verbatim: group.displayName(), isSelected: selected == group) {
                        muscleGroup = group
                    }
                    .accessibilityIdentifier("progress.filter.\(group.rawValue)")
                }
            }
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Muscle group", comment: "Progress, VoiceOver: name of the row of muscle-group filters"))
    }

    private func noResults(isSearching: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
            Text("No exercises found", comment: "Exercise picker: the search matched nothing")
                .font(.body)
                .foregroundStyle(.primary)
            if isSearching {
                Text("Check the spelling or search for part of the name.", comment: "Exercise picker: hint under 'No exercises found'")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress.noResults")
    }

    // MARK: Rows

    /// One exercise: name, last top set, the day and how many sessions, and the trend as arrow and word.
    private func exerciseRow(_ row: ProgressListRow, now: Date) -> some View {
        let unit = settings.weightUnit
        let detail = [
            DateText.relativeDay(row.lastDate, now: now),
            ProgressText.sessionCount(row.sessionCount),
        ].joined(separator: " · ")
        return NavigationLink {
            ExerciseDetailView(exerciseID: row.exercise.id)
        } label: {
            AdaptiveStack(spacing: Theme.Spacing.xs) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    // An exercise name is data: shown as typed, in any language.
                    Text(verbatim: row.exercise.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(verbatim: ProgressText.topSet(kilograms: row.lastTopWeightKg, reps: row.lastReps, unit: unit))
                        .font(.numberBody)
                        .foregroundStyle(.primary)
                    Text(verbatim: detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let trend = row.trend {
                    trendLabel(trend)
                }
            }
            .padding(.vertical, Theme.Spacing.xxs)
        }
        .accessibilityLabel(Text(verbatim: ProgressText.spokenRow(row, unit: unit, now: now)))
        .accessibilityIdentifier("progress.exercise.\(row.exercise.id.uuidString)")
    }

    /// The trend as an arrow and a word; an improvement also has the positive colour on the arrow.
    private func trendLabel(_ trend: ProgressTrend) -> some View {
        HStack(spacing: Theme.Spacing.xxs) {
            Image(systemName: ProgressText.symbol(of: trend))
                .font(.footnote.weight(.bold))
                .foregroundStyle(trend == .improved ? Theme.positive : Color.secondary)
                .accessibilityHidden(true)
            Text(verbatim: ProgressText.name(of: trend))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        // The arrows mean the same in every language: up is better.
        .environment(\.layoutDirection, .leftToRight)
    }

    /// One recent record: the exercise, what the record is and the day.
    private func recordRow(_ record: RecentRecord, now: Date) -> some View {
        let unit = settings.weightUnit
        return NavigationLink {
            ExerciseDetailView(exerciseID: record.exercise.id)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
                Image(systemName: Theme.Symbol.record)
                    .font(.footnote)
                    .foregroundStyle(Theme.positive)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    // An exercise name is data: shown as typed, in any language.
                    Text(verbatim: record.exercise.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(verbatim: ProgressText.line(for: record, unit: unit))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(verbatim: DateText.relativeDay(record.date, now: now))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Theme.Spacing.xxs)
        }
        .accessibilityLabel(Text(verbatim: ProgressText.spokenLine(for: record, unit: unit, now: now)))
    }

    // MARK: Data

    /// Reads the history and the library (archived exercises too: their history stays).
    static func overview(
        exercises: ExerciseStore,
        workouts: WorkoutStore,
        now: Date
    ) throws(StoreError) -> ProgressOverview {
        ProgressOverview(history: try workouts.history(), exercises: try exercises.exercisesByID(), now: now)
    }

    private func load() {
        do {
            overview = try Self.overview(exercises: services.exercises, workouts: services.workouts, now: services.now())
            failure = nil
        } catch {
            failure = error
        }
    }

    /// What the screen depends on.
    private struct Trigger: Equatable {
        var history: Int
        var library: Int
    }
}

#Preview {
    NavigationStack {
        ProgressRootView()
    }
    .shellPreviewEnvironment()
}
