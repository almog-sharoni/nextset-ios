import LiftCore
import LiftData
import SwiftUI
import UIKit

/// Reminders (behind the settings): training days and weigh-ins, both off until the person turns them on.
/// The permission is asked at the first switch. When it is refused the switch stays on, one row says so and
/// leads to iPhone Settings.
///
/// Identifiers for UI tests: `screen.reminders`, `reminders.training`, `reminders.training.time`,
/// `reminders.training.next`, `reminders.training.note`, `reminders.weighIn`, `reminders.weighIn.time`,
/// `reminders.day.<weekday>`, `reminders.weighIn.note`, `reminders.notificationsOff`,
/// `reminders.openSettings`.
struct RemindersView: View {
    @Environment(AppServices.self) private var services
    @Environment(SharedSettings.self) private var settings
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var reminders: ReminderController { services.reminders }
    private var choices: ReminderChoices { reminders.choices }
    private var isDenied: Bool { reminders.permission == .denied }

    var body: some View {
        Form {
            if let failure = reminders.failure {
                Section {
                    ErrorState(failure) { reminders.refresh(services) }
                }
                .listRowBackground(Theme.surface)
            }
            training
            weighIn
        }
        .typeStyle(.body)
        .foregroundStyle(Theme.ink)
        .workoutColors(.plain)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, Theme.Spacing.xs, for: .scrollContent)
        .screenBackground()
        .accessibilityIdentifier(AppDestination.reminders.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppDestination.reminders.title))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reminders.refresh(services) }
    }

    // MARK: Training days

    private var training: some View {
        Section {
            Toggle(isOn: Binding(
                get: { choices.trainingOn },
                set: { reminders.setTrainingOn($0, services: services) }
            )) {
                Text("Training days", comment: "Reminders: the switch of the reminder on the days of the plan")
            }
            // Without fixed days there is nothing to turn on; a switch that is on can still be turned off.
            .disabled(!reminders.hasFixedDays && !choices.trainingOn)
            .toggleStyle(.nextSet)
            .accessibilityIdentifier("reminders.training")

            if choices.trainingOn {
                if isDenied {
                    notificationsOff
                }
                if reminders.hasFixedDays {
                    time(
                        minutes: choices.trainingMinutes, identifier: "reminders.training.time"
                    ) { reminders.setTrainingMinutes($0, services: services) }
                    // Nothing comes while notifications are refused: no date is promised.
                    if !isDenied {
                        next
                    }
                }
            }
        } footer: {
            note(
                reminders.hasFixedDays
                    ? Text("Only on the days of your plan. Never after you have started.", comment: "Reminders: below the training switch")
                    : Text("Your plan has no fixed days.", comment: "Reminders: why the training reminder cannot be turned on"),
                identifier: "reminders.training.note"
            )
        }
        .listRowBackground(Theme.surface)
    }

    @ViewBuilder
    private var next: some View {
        if let reminder = reminders.planned.first(where: { $0.kind == .training }), let planDay = reminder.planDay {
            HStack(spacing: Theme.Spacing.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next reminder", comment: "Reminders: the day of the next training reminder")
                    Text(verbatim: "\(dayName(reminder)), \u{2068}\(planDay.name)\u{2069}")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                WeekPlate(.waiting)
                    .workoutColors(WorkoutColors(hex: planDay.colorHex))
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("reminders.training.next")
        }
    }

    private func dayName(_ reminder: PlannedReminder) -> String {
        let today = DayKey(services.now(), calendar: .current)
        switch today.days(to: reminder.day) {
        case 0: return String(localized: "Today", bundle: .appLanguage)
        case 1: return String(localized: "Tomorrow", bundle: .appLanguage)
        case 2...6: return DateText.weekdayName(reminder.day.weekday)
        default: return DateText.day(reminder.date, relativeTo: services.now(), includesWeekday: true)
        }
    }

    // MARK: Weigh-in

    private var weighIn: some View {
        Section {
            Toggle(isOn: Binding(
                get: { choices.weighInOn },
                set: { reminders.setWeighInOn($0, services: services) }
            )) {
                Text("Weigh-in", comment: "Reminder and settings: stepping on the scale")
            }
            .toggleStyle(.nextSet)
            .accessibilityIdentifier("reminders.weighIn")

            if choices.weighInOn {
                // Once, below the first switch that is on.
                if isDenied, !choices.trainingOn {
                    notificationsOff
                }
                time(
                    minutes: choices.weighInMinutes, identifier: "reminders.weighIn.time"
                ) { reminders.setWeighInMinutes($0, services: services) }
                weekdays
            }
        } footer: {
            note(
                ReminderText.isMorning(choices.weighInMinutes)
                    ? Text("Two mornings a week are enough to see the trend.", comment: "Reminders: below the weigh-in switch")
                    : Text("Two weigh-ins a week are enough to see the trend.", comment: "Reminders: below the weigh-in switch, when its time is after noon"),
                identifier: "reminders.weighIn.note"
            )
        }
        .listRowBackground(Theme.surface)
    }

    @ViewBuilder
    private var weekdays: some View {
        let ordered = DateText.orderedWeekdays(firstWeekday: settings.firstWeekday)
        if dynamicTypeSize.isAccessibilitySize {
            ForEach(ordered, id: \.self) { weekday in
                dayButton(weekday) { isChosen in
                    HStack {
                        Text(verbatim: DateText.weekdayName(weekday))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                            .foregroundStyle(WorkoutColors.plain.text)
                            .opacity(isChosen ? 1 : 0)
                    }
                    .frame(minHeight: Theme.Size.minHitTarget)
                }
            }
        } else {
            HStack(spacing: 0) {
                ForEach(ordered, id: \.self) { weekday in
                    dayButton(weekday) { isChosen in
                        Text(verbatim: DateText.weekdayName(weekday, style: .veryShort))
                            .fontWeight(isChosen ? .semibold : .regular)
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                            .foregroundStyle(isChosen ? WorkoutColors.plain.text : Theme.sub)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(isChosen ? WorkoutColors.plain.tint : Color.clear))
                            .overlay(
                                Circle().strokeBorder(
                                    isChosen ? WorkoutColors.plain.edge : Theme.soft2,
                                    lineWidth: isChosen ? 2 : 1.5
                                )
                            )
                            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget)
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: Theme.Spacing.xs, leading: Theme.Spacing.xxs, bottom: Theme.Spacing.xs, trailing: Theme.Spacing.xxs))
        }
    }

    private func dayButton(_ weekday: Int, @ViewBuilder label: (Bool) -> some View) -> some View {
        let isChosen = choices.weighInWeekdays.contains(weekday)
        return Button {
            reminders.toggleWeighInWeekday(weekday, services: services)
        } label: {
            label(isChosen)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Theme.ink)
        .accessibilityLabel(Text(verbatim: DateText.weekdayName(weekday)))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("reminders.day.\(weekday)")
    }

    // MARK: Parts

    private func time(minutes: Int, identifier: String, set: @escaping (Int) -> Void) -> some View {
        DatePicker(
            selection: Binding(
                get: { Self.date(minutes: minutes) },
                set: { set(Self.minutes(of: $0)) }
            ),
            displayedComponents: .hourAndMinute
        ) {
            Text("Time", comment: "Reminders: the time of day of a reminder")
        }
        .accessibilityIdentifier(identifier)
    }

    /// One row: what is wrong and the way to iPhone Settings below it.
    private var notificationsOff: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Theme.destructive)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text("Notifications are off", comment: "Settings: hint that the app may not show notifications")
                    Text("Reminders wait until you allow them.", comment: "Reminders: notifications are refused")
                        .typeStyle(.second)
                        .foregroundStyle(Theme.sub)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("reminders.notificationsOff")

                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("Turn on in iPhone Settings", comment: "Button: opens the system settings of the app")
                        .fontWeight(.semibold)
                        .foregroundStyle(WorkoutColors.plain.text)
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
                        .contentShape(.rect)
                }
                // A button of its own in the row: the rest of the row does nothing.
                .buttonStyle(.borderless)
                .accessibilityHint(Text("Opens the system settings", comment: "VoiceOver hint of the language row"))
                .accessibilityIdentifier("reminders.openSettings")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func note(_ text: Text, identifier: String) -> some View {
        text
            .typeStyle(.small)
            .foregroundStyle(Theme.sub)
            .accessibilityIdentifier(identifier)
    }

    /// A time of day as the date a `DatePicker` wants: on a day without a clock change.
    static func date(minutes: Int, calendar: Calendar = .current) -> Date {
        var components = DateComponents()
        components.year = 2001
        components.month = 1
        components.day = 15
        components.hour = minutes / 60
        components.minute = minutes % 60
        return calendar.date(from: components) ?? Date(timeIntervalSinceReferenceDate: 0)
    }

    static func minutes(of date: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}

#Preview("Reminders") {
    NavigationStack {
        RemindersView()
    }
    .shellPreviewEnvironment()
}
