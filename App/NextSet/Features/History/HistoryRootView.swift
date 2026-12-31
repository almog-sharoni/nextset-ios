import LiftCore
import LiftData
import SwiftUI

/// How the past workouts are shown.
enum HistoryMode: String, CaseIterable, Sendable {
    /// One row per workout, grouped by month.
    case list
    /// A month grid with a plate on every day that has a workout.
    case calendar

    /// Where the choice is kept between launches. It is a view preference of this iPhone, not part of
    /// the backed-up settings.
    static let defaultsKey = "history.viewMode"

    /// The mode that was chosen last; the list when nothing (or something unknown) is stored.
    static func stored(in defaults: UserDefaults) -> HistoryMode {
        defaults.string(forKey: defaultsKey).flatMap(HistoryMode.init(rawValue:)) ?? .list
    }

    /// Remembers this mode.
    func store(in defaults: UserDefaults) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }
}

/// The value a row pushes on the tab's `NavigationStack`: one finished workout.
struct HistoryRoute: Hashable, Sendable {
    /// The workout (`WorkoutRecord.id`).
    let workoutID: UUID
}

/// Past workouts (docs/DESIGN.md 6.3, drawings 35 and 36): a list by month or a calendar.
///
/// Identifiers for UI tests: `screen.history`, `history.mode.list|calendar`, `history.count`, `history.since`,
/// `history.workout.<workout UUID>` and `history.cardio.<cardio UUID>` (rows), `history.day.empty`,
/// `history.selectedDay`, `history.legend`; the grid's are listed at ``HistoryCalendarView``.
struct HistoryRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings

    @State private var index: HistoryIndex?
    @State private var failure: (any Error)?
    @State private var chosenMode: HistoryMode?
    @State private var shownMonth: HistoryMonth?
    @State private var selectedDay: DayKey?
    @State private var deleteFailed = false
    @State private var editedCardio: CardioRecord?

    private var mode: HistoryMode {
        chosenMode ?? HistoryMode.stored(in: settings.defaults)
    }

    private var modeBinding: Binding<HistoryMode> {
        Binding(
            get: { mode },
            set: { newValue in
                chosenMode = newValue
                newValue.store(in: settings.defaults)
            }
        )
    }

    var body: some View {
        content
            .screenBackground()
            .workoutColors(.petrol)
            .navigationTitle(Text(verbatim: ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if index?.isEmpty == false {
                    ToolbarItem(placement: .topBarTrailing) {
                        SegmentBar(
                            choices: [
                                (HistoryMode.list, String(localized: "List", bundle: .appLanguage, comment: "History: the segment that shows the workouts as a list"), "history.mode.list"),
                                (HistoryMode.calendar, String(localized: "Calendar", bundle: .appLanguage, comment: "History: the segment that shows the workouts in a month calendar"), "history.mode.calendar"),
                            ],
                            selection: modeBinding
                        )
                        .frame(width: 204)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            .navigationDestination(for: HistoryRoute.self) { route in
                WorkoutDetailView(workoutID: route.workoutID)
            }
            .task(id: Trigger(
                history: services.changes.history,
                cardio: services.changes.cardio,
                library: services.changes.exercises
            )) {
                load()
            }
            .sheet(item: $editedCardio) { entry in
                WalkRunSheet(workoutID: nil, editing: entry)
            }
            .saveFailedAlert("Not deleted", message: "Deleting went wrong. Nothing was changed.", isPresented: $deleteFailed) {
                load()
            }
    }

    @ViewBuilder
    private var content: some View {
        if let failure {
            ErrorState(failure, isWholeScreen: true) { load() }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
        } else if let index {
            if index.isEmpty {
                EmptyHint("No workouts yet", more: "Workouts you finish appear here.")
                    .padding(Theme.Spacing.margin)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
            } else {
                list(index)
            }
        } else {
            Color.clear
        }
    }

    private func list(_ index: HistoryIndex) -> some View {
        let now = services.now()
        return List {
            header(index, now: now)
                .plainRow()
            switch mode {
            case .list:
                ForEach(index.sections) { section in
                    Text(verbatim: monthName(section.month, now: now))
                        .typeStyle(.group)
                        .foregroundStyle(Theme.sub)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, Theme.Spacing.m)
                        .padding(.bottom, Theme.Spacing.xxs)
                        .plainRow()
                    ForEach(section.items) { item in
                        row(item, now: now)
                            .plainRow()
                    }
                }
            case .calendar:
                calendarRows(index, now: now)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
    }

    private func header(_ index: HistoryIndex, now: Date) -> some View {
        let workouts = index.sections.flatMap(\.items).compactMap { item in
            if case .workout(let summary) = item { summary } else { nil }
        }
        let first = index.sections.last?.items.last?.date
        return VStack(alignment: .leading, spacing: 0) {
            (workouts.count == 1
                ? Text("1 workout", comment: "Past workouts: there is one")
                : Text("\(workouts.count) workouts", comment: "Past workouts: how many there are"))
                .typeStyle(.innerTitle)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("history.count")
            if let first {
                Text("since \(sinceDay(first, now: now))", comment: "Past workouts: the day of the first one")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .accessibilityIdentifier("history.since")
            }
        }
    }

    private func sinceDay(_ date: Date, now: Date) -> String {
        var style = Date.FormatStyle(locale: DisplayLanguage.app.locale).day().month(.wide)
        if Calendar.current.component(.year, from: date) != Calendar.current.component(.year, from: now) {
            style = style.year()
        }
        return date.formatted(style)
    }

    private func monthName(_ month: HistoryMonth, now: Date) -> String {
        month.year == DayKey(now, calendar: .current).year
            ? ShortDate.month(month.firstDay.startDate(in: .current), now: now)
            : HistoryText.monthTitle(month)
    }

    @ViewBuilder
    private func row(_ item: HistoryItem, now: Date, showsDay: Bool = true) -> some View {
        let day = showsDay ? ShortDate.listDay(item.date, now: now) : nil
        switch item {
        case .workout(let workout):
            NavigationLink(value: HistoryRoute(workoutID: workout.id)) {
                PastRow(
                    title: workout.name, second: HistoryRootView.secondLine(workout),
                    trailing: day,
                    note: workout.id == index?.newestHeaviestID
                        ? String(localized: "Heaviest yet", bundle: .appLanguage, comment: "A new heaviest weight") : nil,
                    showsChevron: !showsDay
                ) {
                    WeekPlate(.done, size: 28).workoutColors(WorkoutColors(hex: workout.colorHex))
                }
            }
            .navigationLinkIndicatorVisibility(.hidden)
            .accessibilityLabel(Text(verbatim: HistoryText.spoken(workout, unit: settings.weightUnit)))
            .accessibilityIdentifier("history.workout.\(workout.id.uuidString)")
            .swipeActions(edge: .trailing) {
                deleteButton { try services.workouts.deleteWorkout(workout.id, now: services.now(), undo: services.undo) }
            }
        case .cardio(let entry):
            Button { editedCardio = entry } label: {
                PastRow(
                    title: HistoryText.cardioName(entry), second: HistoryRootView.cardioLine(entry),
                    trailing: day, showsChevron: !showsDay
                ) {
                    Image(systemName: HistoryCardioSymbol.name(for: entry))
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.sub)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: HistoryText.spoken(entry)))
            .accessibilityIdentifier("history.cardio.\(entry.id.uuidString)")
            .swipeActions(edge: .trailing) {
                deleteButton { try services.workouts.removeCardio(entry.id, now: services.now(), undo: services.undo) }
            }
        }
    }

    private func deleteButton(_ delete: @escaping () throws -> Void) -> some View {
        Button(role: .destructive) {
            do { try delete() } catch { deleteFailed = true }
        } label: {
            Label {
                Text("Delete", comment: "Button: delete the item, with Undo")
            } icon: {
                Image(systemName: "trash")
            }
        }
    }

    /// "17 sets, 48 minutes".
    static func secondLine(_ workout: HistoryWorkoutSummary, language: DisplayLanguage = .app) -> String {
        var parts = [HistoryText.sets(workout.setCount, language: language)]
        if let duration = workout.duration {
            parts.append(minutes(Double(HistoryText.minutes(duration)), language: language))
        }
        return parts.joined(separator: ", ")
    }

    /// "30 minutes, 5 km/h".
    static func cardioLine(_ entry: CardioRecord, language: DisplayLanguage = .app) -> String {
        var parts: [String] = []
        if let value = entry.minutes, value.isFinite, value >= 0 {
            parts.append(minutes(value, language: language))
        }
        if let speed = entry.speedKmh, speed.isFinite, speed >= 0 {
            let unit = String(localized: "km/h", bundle: language.bundle, comment: "Unit of speed")
            parts.append(LTR.measure(Formatting.number(speed, maxDecimals: 1), unit: unit, in: language))
        }
        if let incline = entry.inclinePercent, incline.isFinite {
            let number = LTR.isolate(Formatting.number(incline, maxDecimals: 1) + "%")
            parts.append(String(localized: "Incline \(number)", bundle: language.bundle))
        }
        return parts.isEmpty ? Formatting.blank : parts.joined(separator: ", ")
    }

    static func minutes(_ value: Double, language: DisplayLanguage) -> String {
        let count = Int(value.rounded())
        return count == 1
            ? String(localized: "1 minute", bundle: language.bundle)
            : String(localized: "\(count) minutes", bundle: language.bundle)
    }

    // MARK: Calendar

    @ViewBuilder
    private func calendarRows(_ index: HistoryIndex, now: Date) -> some View {
        let calendar = Calendar.current
        let today = DayKey(now, calendar: calendar)
        let months = index.calendarMonths(current: HistoryMonth(containing: today))
        let month = Self.monthShown(shownMonth, in: months, today: today)
        // The selected day is always a day of the month on screen.
        let selected = selectedDay.flatMap { month.contains($0) ? $0 : nil }
            ?? Self.daySelected(whenShowing: month, index: index, today: today)
        let initials = HistoryInitials(index)

        HistoryCalendarView(
            months: months,
            month: month,
            firstWeekday: settings.firstWeekday,
            index: index,
            initials: initials,
            today: today,
            selectedDay: selected,
            onSelect: { day in selectedDay = day },
            onShow: { newMonth in
                shownMonth = newMonth
                selectedDay = Self.daySelected(whenShowing: newMonth, index: index, today: today)
            }
        )
        .padding(.top, Theme.Spacing.m)
        .plainRow()

        Text(verbatim: HistoryText.dayTitle(selected))
            .typeStyle(.group)
            .foregroundStyle(Theme.sub)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("history.selectedDay")
            .padding(.top, Theme.Spacing.l)
            .plainRow()
        if let entries = index.day(selected) {
            ForEach(entries.items) { item in
                row(item, now: now, showsDay: false)
                    .plainRow()
            }
        } else {
            Text("No workouts on this day", comment: "History calendar: the selected day has no workout")
                .typeStyle(.sentence)
                .foregroundStyle(Theme.sub)
                .padding(.vertical, Theme.Spacing.s)
                .accessibilityIdentifier("history.day.empty")
                .plainRow()
        }
        if !initials.legend.isEmpty {
            ChipFlow(spacing: Theme.Spacing.m) {
                ForEach(initials.legend, id: \.name) { entry in
                    HStack(spacing: 6) {
                        Text(verbatim: entry.initials)
                            .typeStyle(.small)
                            .fontWeight(.bold)
                            .foregroundStyle(WorkoutColors(hex: entry.colorHex).text)
                        Text(verbatim: entry.name)
                            .typeStyle(.small)
                            .foregroundStyle(Theme.sub)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, Theme.Spacing.m)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("history.legend")
            .plainRow()
        }
    }

    /// The month the calendar shows: the chosen one when the calendar still holds it (a delete can
    /// remove the oldest month), otherwise the nearest month it holds; the month of today when none
    /// was chosen.
    static func monthShown(_ chosen: HistoryMonth?, in months: [HistoryMonth], today: DayKey) -> HistoryMonth {
        let current = HistoryMonth(containing: today)
        guard let chosen, let first = months.first, let last = months.last else { return current }
        return min(max(chosen, first), last)
    }

    /// The day the calendar selects when it turns to `month`.
    static func daySelected(whenShowing month: HistoryMonth, index: HistoryIndex, today: DayKey) -> DayKey {
        if month.contains(today) {
            return today
        }
        return month.days.last(where: { index.day($0) != nil }) ?? month.firstDay
    }

    // MARK: Data

    /// Reads everything the screen shows.
    static func readIndex(
        workouts: WorkoutStore,
        exercises: ExerciseStore,
        calendar: Calendar
    ) throws(StoreError) -> HistoryIndex {
        let library = try exercises.exercisesByID()
        return HistoryIndex.build(
            history: try workouts.history(),
            cardio: try workouts.standaloneCardio(),
            loadTypes: LoadType.table(for: library.values),
            calendar: calendar
        )
    }

    private func load() {
        do {
            index = try Self.readIndex(workouts: services.workouts, exercises: services.exercises, calendar: .current)
            failure = nil
        } catch {
            failure = error
        }
    }

    private struct Trigger: Equatable {
        var history: Int
        var cardio: Int
        var library: Int
    }
}

#Preview("History") {
    NavigationStack {
        HistoryRootView()
    }
    .shellPreviewEnvironment()
}
