import LiftCore
import LiftData
import SwiftUI

/// The time of a measurement in the lists.
enum BodyEntryRow {
    /// Day and time of a measurement: "Fri, 13 Mar · 07:15". Several weigh-ins on one day are allowed,
    /// so the time is part of it.
    static func when(_ date: Date, now: Date, calendar: Calendar = .current, language: DisplayLanguage = .app) -> String {
        let day = DateText.relativeDay(date, now: now, calendar: calendar, includesWeekday: true, language: language)
        let time = LTR.isolate(DateText.time(date, calendar: calendar, language: language))
        return "\(day) · \(time)"
    }
}

/// Every weigh-in or waist measurement, by month (drawing 39b). A tap changes one, a swipe deletes it.
///
/// Identifiers for UI tests: `screen.entries`, `body.entry.<UUID>`, `body.entries.add`, `body.entries.empty`.
struct BodyEntriesView: View {
    let kind: MeasurementKind

    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var measurements: [BodyMeasurementRecord]?
    @State private var failure: (any Error)?
    @State private var deleteFailed = false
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
                    EmptyHint("Nothing logged yet")
                        .padding(Theme.Spacing.margin)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .accessibilityIdentifier("body.entries.empty")
                } else {
                    list(Self.months(of: measurements, calendar: .current))
                }
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .navigationTitle(Text(verbatim: ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    sheet = kind == .weight ? .logWeight : .logWaist
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("Add", comment: "VoiceOver: the plus menu"))
                .accessibilityIdentifier("body.entries.add")
            }
        }
        .task(id: services.changes.body) {
            load()
        }
        .bodySheet($sheet)
        .saveFailedAlert("Not deleted", message: "Deleting went wrong. Nothing was changed.", isPresented: $deleteFailed) {
            load()
        }
    }

    private func list(_ months: [Month]) -> some View {
        let now = services.now()
        return List {
            (kind == .weight
                ? Text("All weigh-ins", comment: "Body: title of the list of logged body weights")
                : Text(verbatim: MeasurementKind.waist.displayName()))
                .typeStyle(.innerTitle)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("body.entries.title")
                .plainRow()
            ForEach(months) { month in
                Text(verbatim: Self.header(of: month, now: now))
                    .typeStyle(.group)
                    .foregroundStyle(Theme.sub)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Theme.Spacing.m)
                    .padding(.bottom, Theme.Spacing.xxs)
                    .plainRow()
                ForEach(month.measurements) { measurement in
                    MeasurementRow(measurement: measurement, unit: settings.weightUnit, now: now) {
                        sheet = .edit(measurement)
                    }
                    .swipeActions(edge: .trailing) {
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
                    .plainRow()
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .accessibilityIdentifier("screen.entries")
    }

    private static func header(of month: Month, now: Date) -> String {
        Calendar.current.component(.year, from: month.start) == Calendar.current.component(.year, from: now)
            ? ShortDate.month(month.start, now: now)
            : title(of: month, calendar: .current)
    }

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
            load()
        } catch {
            deleteFailed = true
        }
    }
}

/// One measurement: day, time and value.
struct MeasurementRow: View {
    let measurement: BodyMeasurementRecord
    let unit: WeightUnit
    let now: Date
    let action: () -> Void

    var body: some View {
        let time = LTR.isolate(DateText.time(measurement.date))
        let second = measurement.isApproximate
            ? String(localized: "\(time), not exact", comment: "A weigh-in that is less exact")
            : time
        Button(action: action) {
            AdaptiveStack(spacing: Theme.Spacing.xxs) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: ShortDate.listDay(measurement.date, now: now))
                        .typeStyle(.body)
                        .foregroundStyle(Theme.ink)
                    Text(verbatim: second)
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                    if !measurement.note.isEmpty {
                        Text(verbatim: measurement.note)
                            .typeStyle(.second)
                            .foregroundStyle(Theme.sub)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: BodyText.value(of: measurement, unit: unit))
                    .typeStyle(.rowTitle)
                    .foregroundStyle(Theme.ink)
                RowChevron()
            }
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: BodyText.spokenEntry(measurement, unit: unit, now: now)))
        .accessibilityIdentifier("body.entry.\(measurement.id.uuidString)")
    }
}

/// The waist (drawing 41): once a week is enough.
///
/// Identifiers for UI tests: `screen.waist`, `body.waist.latest`, `body.waist.chart`, `body.waist.log`,
/// `body.entry.<UUID>`.
struct WaistView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @State private var snapshot: BodySnapshot?
    @State private var failure: (any Error)?
    @State private var sheet: BodySheet?

    var body: some View {
        Group {
            if let failure {
                ErrorState(failure) { load() }
            } else if let snapshot {
                content(snapshot)
            } else {
                Color.clear
            }
        }
        .screenBackground()
        .workoutColors(.petrol)
        .navigationTitle(Text("Waist", comment: "Body: the waist measurement"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: services.changes.body) {
            load()
        }
        .bodySheet($sheet)
    }

    private func content(_ snapshot: BodySnapshot) -> some View {
        let now = services.now()
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.xs) {
                    Text(verbatim: snapshot.waist.latestCm.map { BodyText.centimetreNumber($0) } ?? Formatting.blank)
                        .font(.system(size: 80, design: .rounded).monospacedDigit())
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if snapshot.waist.latestCm != nil {
                        Text("cm", comment: "Length unit: centimetres")
                            .typeStyle(.heading)
                            .foregroundStyle(Theme.sub)
                    }
                }
                .numbersLeftToRight()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("body.waist.latest")
                if let change = BodyWords.waistChange(snapshot.waist, now: now) {
                    Text(verbatim: change)
                        .typeStyle(.heading)
                        .foregroundStyle(Theme.ink)
                        .accessibilityIdentifier("body.waist.change")
                }
                Text("Once a week is enough.", comment: "Waist: how often to measure")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                if let data = BodyChartView.waist(snapshot.waists, now: now), snapshot.waists.count > 1 {
                    TrendChart(
                        data: data,
                        title: String(localized: "Waist", comment: "Body: the waist measurement"),
                        identifier: "body.waist.chart"
                    )
                    .padding(.top, Theme.Spacing.m)
                }
                MainButton("Measure waist", systemImage: "plus") { sheet = .logWaist }
                    .padding(.top, Theme.Spacing.l)
                    .padding(.bottom, Theme.Spacing.m)
                    .accessibilityIdentifier("body.waist.log")
                ForEach(snapshot.waists) { measurement in
                    MeasurementRow(measurement: measurement, unit: settings.weightUnit, now: now) {
                        sheet = .edit(measurement)
                    }
                    RowLine()
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xxl)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("screen.waist")
        }
    }

    private func load() {
        do {
            snapshot = try BodySnapshot.load(from: services.body, now: services.now(), calendar: .current)
            failure = nil
        } catch {
            failure = error
        }
    }
}
