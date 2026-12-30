import LiftCore
import LiftData
import SwiftUI

// MARK: - Entries

/// One stored measurement: the value, "Approximate" with a hollow circle (the same sign as in the
/// chart), the note, and when it was measured.
struct BodyEntryRow: View {
    let measurement: BodyMeasurementRecord
    let unit: WeightUnit
    let now: Date

    private var note: String {
        measurement.note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        AdaptiveStack(spacing: Theme.Spacing.xs, rowAlignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: BodyText.value(of: measurement, unit: unit))
                    .font(.numberBody)
                if measurement.isApproximate {
                    HStack(spacing: Theme.Spacing.xxs) {
                        Image(systemName: "circle")
                            .font(.caption2.weight(.bold))
                            .accessibilityHidden(true)
                        Text("Approximate", comment: "Body measurement: the value is not exact")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                if !note.isEmpty {
                    // A note is data: shown as typed, in any language.
                    Text(verbatim: note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: Theme.Spacing.xs)
            Text(verbatim: Self.when(measurement.date, now: now))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    /// Day and time of a measurement: "Fri, 13 Mar · 07:15". Several weigh-ins on one day are allowed,
    /// so the time is part of it.
    static func when(_ date: Date, now: Date, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        let day = DateText.relativeDay(date, now: now, calendar: calendar, includesWeekday: true, language: language)
        let time = LTR.isolate(DateText.time(date, calendar: calendar, language: language))
        return "\(day) · \(time)"
    }
}

/// A button around ``BodyEntryRow``: a tap opens the measurement to change or delete it; the context
/// menu and the VoiceOver actions do the same without opening it.
struct BodyEntryButton: View {
    let measurement: BodyMeasurementRecord
    let unit: WeightUnit
    let now: Date
    let onEdit: (BodyMeasurementRecord) -> Void
    let onDelete: (BodyMeasurementRecord) -> Void

    var body: some View {
        Button {
            onEdit(measurement)
        } label: {
            HStack(spacing: Theme.Spacing.xs) {
                BodyEntryRow(measurement: measurement, unit: unit, now: now)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onEdit(measurement)
            } label: {
                Label {
                    Text("Edit", comment: "Button: open an item to change it")
                } icon: {
                    Image(systemName: "pencil")
                }
            }
            Button(role: .destructive) {
                onDelete(measurement)
            } label: {
                Label {
                    Text("Delete", comment: "Button: delete the item")
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
        .accessibilityLabel(Text(verbatim: BodyText.spokenEntry(measurement, unit: unit, now: now)))
        .accessibilityHint(Text("Opens the measurement to change or delete it", comment: "VoiceOver hint of a row in the list of body measurements"))
        .accessibilityAction(named: Text("Delete", comment: "Button: delete the item")) {
            onDelete(measurement)
        }
        .accessibilityIdentifier("body.entry.\(measurement.id.uuidString)")
    }
}

/// The latest measurements of one kind in a card, with "See all" when there are more.
struct BodyEntriesCard: View {
    let measurements: [BodyMeasurementRecord]
    /// How many are stored in all.
    let total: Int
    let kind: MeasurementKind
    let unit: WeightUnit
    let now: Date
    let onEdit: (BodyMeasurementRecord) -> Void
    let onDelete: (BodyMeasurementRecord) -> Void

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(measurements.enumerated()), id: \.element.id) { index, measurement in
                    if index > 0 {
                        Divider()
                            .padding(.leading, Theme.Spacing.m)
                    }
                    BodyEntryButton(measurement: measurement, unit: unit, now: now, onEdit: onEdit, onDelete: onDelete)
                        .padding(.horizontal, Theme.Spacing.m)
                        .padding(.vertical, Theme.Spacing.xs)
                }
                if total > measurements.count {
                    Divider()
                        .padding(.leading, Theme.Spacing.m)
                    NavigationLink(value: BodyRoute.entries(kind)) {
                        HStack(spacing: Theme.Spacing.xs) {
                            Text("See all", comment: "Button: show the whole list")
                            Spacer(minLength: Theme.Spacing.xs)
                            Text(verbatim: LTR.isolate(String(total)))
                                .font(.numberBody)
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, Theme.Spacing.xs)
                    .accessibilityIdentifier(kind == .weight ? "body.entries.all" : "body.waist.all")
                }
            }
        }
    }
}

// MARK: - Waist

/// The waist (docs/DESIGN.md 4.5): the latest value and its change since the measurement before, a
/// hint when the weekly measurement is due, **Log waist**, and the latest values.
struct BodyWaistSection: View {
    let waist: WaistSummary
    /// The latest measurements, newest first.
    let measurements: [BodyMeasurementRecord]
    /// How many are stored in all.
    let total: Int
    let unit: WeightUnit
    let now: Date
    let onLog: () -> Void
    let onEdit: (BodyMeasurementRecord) -> Void
    let onDelete: (BodyMeasurementRecord) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            SectionHeader("Waist")
            Card {
                if let latest = waist.latest {
                    AdaptiveStack(spacing: Theme.Spacing.m, rowAlignment: .top) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                            Text(verbatim: BodyText.centimetres(latest.value))
                                .font(.numberL)
                            Text(verbatim: DateText.relativeDay(latest.date, now: now))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: MeasurementKind.waist.displayName()))
                        .accessibilityValue(Text(verbatim: [
                            BodyText.spokenCentimetres(latest.value),
                            DateText.relativeDay(latest.date, now: now),
                        ].joined(separator: ", ")))
                        .accessibilityIdentifier("body.waist.latest")

                        change
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    Text("Measure your waist once a week, at the same place and the same time of day.", comment: "Body: shown while no waist measurement is stored")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("body.waist.empty")
                }

                if waist.isDue {
                    HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                        Image(systemName: "calendar.badge.clock")
                            .foregroundStyle(Theme.warning)
                            .accessibilityHidden(true)
                        Text("Due this week", comment: "Body: the weekly waist measurement has not been taken in the last 7 days")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.subheadline.weight(.medium))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("body.waist.due")
                }

                SecondaryButton("Log waist", systemImage: "plus", action: onLog)
                    .accessibilityIdentifier("body.waist.log")
            }

            if !measurements.isEmpty {
                BodyEntriesCard(
                    measurements: measurements,
                    total: total,
                    kind: .waist,
                    unit: unit,
                    now: now,
                    onEdit: onEdit,
                    onDelete: onDelete
                )
            }
        }
    }

    @ViewBuilder private var change: some View {
        if let changeCm = waist.changeCm, let previous = waist.previous {
            let day = DateText.relativeDay(previous.date, now: now)
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(verbatim: BodyText.signedCentimetres(changeCm))
                    .font(.numberL)
                Text("Since \(day)", comment: "Body: caption of the change of the waist; the placeholder is the day of the measurement before")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("body.waist.change")
        } else {
            Text("No earlier measurement to compare with", comment: "Body: the waist has only one measurement, so no change can be shown")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("body.waist.change")
        }
    }
}

// MARK: - Goal

/// The goal (docs/DESIGN.md 4.5): target range, target date, start and how far the seven-day average
/// is from the range, with the button that opens the editor.
struct BodyGoalSection: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let goal: GoalRecord?
    let summary: WeightTrendSummary
    let unit: WeightUnit
    let now: Date
    let onEdit: () -> Void

    /// Whether the goal holds anything this screen shows.
    private var hasGoal: Bool {
        guard let goal else { return false }
        return goal.targetMinKg != nil || goal.targetMaxKg != nil || goal.targetDate != nil
            || goal.startWeightKg != nil || goal.startDate != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            SectionHeader("Goal")
            Card {
                if hasGoal, let goal {
                    row(
                        Text("Target weight", comment: "Goal: the target range of the body weight"),
                        value: BodyText.goalRange(minKg: summary.goalMinKg, maxKg: summary.goalMaxKg, unit: unit),
                        identifier: "body.goal.range"
                    )
                    Divider()
                    row(
                        Text("Target date", comment: "Goal: the date by which the target range should be reached"),
                        value: targetDateText(goal),
                        identifier: "body.goal.date"
                    )
                    if let toGo = summary.kgToGoal {
                        Divider()
                        row(
                            Text("To the goal range", comment: "Goal: how far the 7-day average is from the target range"),
                            value: toGo == 0
                                ? TrendPresenter.line(for: .inRange)
                                : WeightDisplay.signedChange(toGo, unit: unit),
                            identifier: "body.goal.toGo"
                        )
                    }
                    if goal.startWeightKg != nil || goal.startDate != nil {
                        Divider()
                        row(
                            Text("Start", comment: "Goal editor: heading of the start weight and start date"),
                            value: startText(goal),
                            identifier: "body.goal.start"
                        )
                    }
                } else {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text("No goal yet", comment: "Body: no weight goal is set")
                            .font(.headline)
                        Text("A target range and a target date show the weekly rate you need.", comment: "Body: explains what a goal is for, shown while none is set")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("body.goal.empty")
                }
                if hasGoal {
                    SecondaryButton("Edit goal", systemImage: "target", action: onEdit)
                        .accessibilityIdentifier("body.goal.edit")
                } else {
                    SecondaryButton("Set goal", systemImage: "target", action: onEdit)
                        .accessibilityIdentifier("body.goal.edit")
                }
            }
        }
    }

    private func row(_ caption: Text, value: String, identifier: String) -> some View {
        AdaptiveStack(spacing: Theme.Spacing.xs, rowAlignment: .firstTextBaseline) {
            caption
                .foregroundStyle(.secondary)
            Spacer(minLength: Theme.Spacing.xs)
            Text(verbatim: value)
                .font(.numberBody)
                .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func targetDateText(_ goal: GoalRecord) -> String {
        guard let date = goal.targetDate else { return Formatting.blank }
        var parts = [DateText.day(date, relativeTo: now)]
        if let left = BodyText.daysLeft(summary.daysToTargetDate) {
            parts.append(left)
        }
        return parts.joined(separator: " · ")
    }

    private func startText(_ goal: GoalRecord) -> String {
        var parts: [String] = []
        if let weight = goal.startWeightKg {
            parts.append(BodyText.weight(weight, unit: unit))
        }
        if let date = goal.startDate {
            parts.append(DateText.day(date, relativeTo: now))
        }
        return parts.isEmpty ? Formatting.blank : parts.joined(separator: " · ")
    }
}

// MARK: - All entries

/// Every stored measurement of one kind, newest first, by month. A tap opens a measurement to change
/// or delete it; a swipe deletes it (Undo).
///
/// Identifiers for UI tests: `screen.body.entries` (the list), `body.entry.<UUID>` per row,
/// `body.entries.empty`.
struct BodyEntriesView: View {
    let kind: MeasurementKind

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var measurements: [BodyMeasurementRecord]?
    @State private var failure: (any Error)?
    @State private var actionFailure: String?
    @State private var sheet: BodySheet?

    /// The measurements of one month.
    struct Month: Identifiable, Equatable {
        /// The first moment of the month.
        let start: Date
        let measurements: [BodyMeasurementRecord]

        var id: Date { start }
    }

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let measurements {
                if measurements.isEmpty {
                    EmptyState(
                        systemImage: "list.bullet",
                        title: "Nothing logged yet"
                    )
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("body.entries.empty")
                } else {
                    list(Self.months(of: measurements, calendar: .current))
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(kind == .weight
            ? Text("Weigh-ins", comment: "Body: heading of the list of logged body weights")
            : Text(verbatim: MeasurementKind.waist.displayName()))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: services.changes.body) {
            load()
        }
        .bodySheet($sheet)
        .alert(
            Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
            isPresented: Binding(get: { actionFailure != nil }, set: { if !$0 { actionFailure = nil } })
        ) {
            Button {
                actionFailure = nil
            } label: {
                Text("OK", comment: "Button: dismiss a message")
            }
        } message: {
            Text(verbatim: actionFailure ?? "")
        }
    }

    private func list(_ months: [Month]) -> some View {
        List {
            ForEach(months) { month in
                Section {
                    ForEach(month.measurements) { measurement in
                        BodyEntryButton(
                            measurement: measurement,
                            unit: settings.weightUnit,
                            now: services.now(),
                            onEdit: { sheet = .edit($0) },
                            onDelete: { delete($0) }
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                delete(measurement)
                            } label: {
                                Label {
                                    Text("Delete", comment: "Button: delete the item")
                                } icon: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    Text(verbatim: Self.title(of: month, calendar: .current))
                }
            }
        }
        .accessibilityIdentifier("screen.body.entries")
    }

    /// The measurements grouped by calendar month, in the order given.
    static func months(of measurements: [BodyMeasurementRecord], calendar: Calendar) -> [Month] {
        var months: [Month] = []
        var current: (start: Date, items: [BodyMeasurementRecord])?
        for measurement in measurements {
            let start = calendar.dateInterval(of: .month, for: measurement.date)?.start
                ?? calendar.startOfDay(for: measurement.date)
            if let open = current, open.start == start {
                current?.items.append(measurement)
            } else {
                if let open = current {
                    months.append(Month(start: open.start, measurements: open.items))
                }
                current = (start, [measurement])
            }
        }
        if let open = current {
            months.append(Month(start: open.start, measurements: open.items))
        }
        return months
    }

    /// The name of a month with its year: "March 2026".
    static func title(of month: Month, calendar: Calendar, language: DisplayLanguage = .app) -> String {
        month.start.formatted(
            Date.FormatStyle(locale: language.locale, calendar: calendar, timeZone: calendar.timeZone)
                .month(.wide)
                .year()
        )
    }

    private func load() {
        do {
            measurements = Array(try services.body.measurements(kind: kind).reversed())
            failure = nil
        } catch {
            failure = error
        }
    }

    private func delete(_ measurement: BodyMeasurementRecord) {
        do {
            try services.body.delete(measurement.id, now: services.now(), undo: services.undo)
            Haptics.play(.destructiveConfirm, settings: settings)
        } catch {
            actionFailure = MeasurementInput.deleteMessage(for: error)
        }
    }
}
