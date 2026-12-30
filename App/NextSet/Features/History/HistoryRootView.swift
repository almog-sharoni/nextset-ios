import LiftCore
import LiftData
import SwiftUI

/// How the History tab shows the past workouts.
enum HistoryMode: String, CaseIterable, Sendable {
    /// One row per workout, grouped by month.
    case list
    /// A month grid with a marker on every day that has a workout.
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

/// The value a row of the History tab pushes on the tab's `NavigationStack`: one finished workout.
struct HistoryRoute: Hashable, Sendable {
    /// The workout (`WorkoutRecord.id`).
    let workoutID: UUID
}

/// Root screen of the History tab (docs/DESIGN.md 4.3): the finished workouts as a list grouped by
/// month, or as a calendar.
///
/// The screen reads the history once per change of the store (`StoreChanges.history`, `.cardio`,
/// `.exercises`) into a ``HistoryIndex``; rows and days only read that index. A row pushes a
/// ``HistoryRoute``, which this view maps to `WorkoutDetailView`.
///
/// Identifiers for UI tests: `screen.history` (the list, or the empty or error state), `history.mode`
/// (the segmented control), `history.workout.<workout UUID>` and `history.cardio.<cardio UUID>` (rows);
/// the calendar's are listed at ``HistoryCalendarView``.
struct HistoryRootView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings

    /// The index of the history; `nil` until it was read.
    @State private var index: HistoryIndex?
    /// Why the history could not be read; `nil` when it could.
    @State private var failure: (any Error)?
    /// The mode chosen in this launch; `nil` while the stored choice applies.
    @State private var chosenMode: HistoryMode?
    /// The month the calendar shows; `nil` for the month of today.
    @State private var shownMonth: HistoryMonth?
    /// The day selected in the calendar; `nil` for today.
    @State private var selectedDay: DayKey?
    /// Why a delete failed; `nil` when none did. Shown in an alert.
    @State private var actionFailure: String?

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
            .navigationTitle(Text(AppDestination.history.title))
            .navigationDestination(for: HistoryRoute.self) { route in
                WorkoutDetailView(workoutID: route.workoutID)
            }
            // Reads when the screen appears and again when workouts, cardio or the library changed.
            .task(id: Trigger(
                history: services.changes.history,
                cardio: services.changes.cardio,
                library: services.changes.exercises
            )) {
                load()
            }
            .alert(
                Text("Something went wrong", comment: "Title shown when data could not be read or saved"),
                isPresented: Binding(
                    get: { actionFailure != nil },
                    set: { isShown in
                        if !isShown {
                            actionFailure = nil
                        }
                    }
                )
            ) {
                Button(role: .cancel) {} label: {
                    Text("OK", comment: "Button: dismiss an alert")
                }
            } message: {
                Text(verbatim: actionFailure ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let failure {
            ErrorState(failure) { load() }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
        } else if let index {
            if index.isEmpty {
                EmptyState(
                    systemImage: "calendar",
                    title: "No workouts yet",
                    message: "Workouts you finish appear here."
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .screenBackground()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
            } else {
                list(index)
            }
        } else {
            ProgressView()
                .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
        }
    }

    // MARK: List

    private func list(_ index: HistoryIndex) -> some View {
        let now = services.now()
        let calendar = Calendar.current
        return List {
            Section {
                Picker(selection: modeBinding) {
                    Text("List", comment: "History: the segment that shows the workouts as a list").tag(HistoryMode.list)
                    Text("Calendar", comment: "History: the segment that shows the workouts in a month calendar")
                        .tag(HistoryMode.calendar)
                } label: {
                    Text("History view", comment: "VoiceOver: the control that switches History between list and calendar")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("history.mode")
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            switch mode {
            case .list:
                ForEach(index.sections) { section in
                    Section {
                        ForEach(section.items) { item in
                            row(item, now: now, calendar: calendar)
                        }
                    } header: {
                        Text(verbatim: HistoryText.monthTitle(section.month))
                            .textCase(nil)
                    }
                }
            case .calendar:
                calendarSections(index, now: now, calendar: calendar)
            }
        }
        .accessibilityIdentifier(AppDestination.history.screenAccessibilityIdentifier)
    }

    @ViewBuilder
    private func row(_ item: HistoryItem, now: Date, calendar: Calendar) -> some View {
        switch item {
        case .workout(let workout):
            NavigationLink(value: HistoryRoute(workoutID: workout.id)) {
                HistoryWorkoutRow(workout: workout, now: now, unit: settings.weightUnit, calendar: calendar)
            }
            .accessibilityLabel(Text(verbatim: HistoryText.spoken(workout, unit: settings.weightUnit, calendar: calendar)))
            .accessibilityIdentifier("history.workout.\(workout.id.uuidString)")
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    deleteWorkout(workout.id)
                } label: {
                    Label {
                        Text("Delete", comment: "Button: delete the item, with Undo")
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
            }
        case .cardio(let entry):
            HistoryCardioRow(cardio: entry, now: now, calendar: calendar)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: HistoryText.spoken(entry, calendar: calendar)))
                .accessibilityIdentifier("history.cardio.\(entry.id.uuidString)")
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        deleteCardio(entry.id)
                    } label: {
                        Label {
                            Text("Delete", comment: "Button: delete the item, with Undo")
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }
        }
    }

    // MARK: Calendar

    @ViewBuilder
    private func calendarSections(_ index: HistoryIndex, now: Date, calendar: Calendar) -> some View {
        let today = DayKey(now, calendar: calendar)
        let months = index.calendarMonths(current: HistoryMonth(containing: today))
        let month = Self.monthShown(shownMonth, in: months, today: today)
        // The selected day is always a day of the month on screen.
        let selected = selectedDay.flatMap { month.contains($0) ? $0 : nil }
            ?? Self.daySelected(whenShowing: month, index: index, today: today)
        let entries = index.day(selected)

        Section {
            HistoryCalendarView(
                months: months,
                month: month,
                firstWeekday: settings.firstWeekday,
                index: index,
                today: today,
                selectedDay: selected,
                onSelect: { day in selectedDay = day },
                onShow: { newMonth in show(newMonth, index: index, today: today) }
            )
            .listRowInsets(EdgeInsets(
                top: Theme.Spacing.s, leading: Theme.Spacing.xs, bottom: Theme.Spacing.s, trailing: Theme.Spacing.xs
            ))
        }

        Section {
            if let entries {
                ForEach(entries.items) { item in
                    row(item, now: now, calendar: calendar)
                }
            } else {
                Text("No workouts on this day", comment: "History calendar: the selected day has no workout")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("history.day.empty")
            }
        } header: {
            Text(verbatim: HistoryText.dayTitle(selected))
                .textCase(nil)
                .accessibilityIdentifier("history.selectedDay")
        }
    }

    /// Shows another month and selects a day in it: today in the current month, otherwise the last
    /// day that has a workout, otherwise the first day.
    private func show(_ month: HistoryMonth, index: HistoryIndex, today: DayKey) {
        shownMonth = month
        selectedDay = Self.daySelected(whenShowing: month, index: index, today: today)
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

    /// Reads everything the tab shows.
    /// - Parameters:
    ///   - workouts: The workout store.
    ///   - exercises: The exercise library, for the load types (volume and records).
    ///   - calendar: The user's calendar; its time zone decides the day of a workout.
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

    private func deleteWorkout(_ id: UUID) {
        do {
            try services.workouts.deleteWorkout(id, now: services.now(), undo: services.undo)
        } catch {
            actionFailure = String(describing: error)
        }
    }

    private func deleteCardio(_ id: UUID) {
        do {
            try services.workouts.removeCardio(id, now: services.now(), undo: services.undo)
        } catch {
            actionFailure = String(describing: error)
        }
    }

    /// What the screen depends on.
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

#Preview("History, Hebrew") {
    NavigationStack {
        HistoryRootView()
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
