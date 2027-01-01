import Foundation
import LiftCore

/// The words of the reminders, in the language the app is shown in.
enum ReminderText {
    /// Whether a time of day is still before noon: only then do the words speak of the morning.
    static func isMorning(_ minutes: Int) -> Bool { minutes < 12 * 60 }

    static func words(
        for reminder: PlannedReminder, history: [WorkoutRecord], now: Date, language: DisplayLanguage = .app
    ) -> (title: String, body: String) {
        let bundle = language.bundle
        guard reminder.kind == .training, let planDay = reminder.planDay else {
            return (
                String(localized: "Weigh-in", bundle: bundle, comment: "Reminder and settings: stepping on the scale"),
                isMorning(reminder.hour * 60 + reminder.minute)
                    ? String(localized: "Before breakfast is easiest to compare.", bundle: bundle, comment: "Text of the weigh-in reminder")
                    : String(localized: "The same time each day is easiest to compare.", bundle: bundle, comment: "Text of the weigh-in reminder when its time is after noon")
            )
        }
        // In Hebrew the system isolates the name, so that it keeps its own direction.
        let name = planDay.name.isEmpty ? String(localized: "Workout", bundle: bundle) : planDay.name
        let title = String(localized: "Today: \(name)", bundle: bundle, comment: "Title of the training reminder: the workout's name. English reads \"<name> today\".")
        let minutes = UsualDuration.of(planDay: planDay, history: history, now: now)?.minutes
        var body = TodayText.daySentence(exercises: planDay.items.count, minutes: minutes, language: language)
        if reminder.isDeload {
            body = String(localized: "\(body), a lighter week", bundle: bundle, comment: "Text of the training reminder in a lighter week")
        }
        return (title, body)
    }

    static func request(
        for reminder: PlannedReminder, history: [WorkoutRecord], now: Date, language: DisplayLanguage = .app
    ) -> ReminderRequest {
        let words = words(for: reminder, history: history, now: now, language: language)
        return ReminderRequest(
            identifier: reminder.identifier, title: words.title, body: words.body,
            year: reminder.day.year, month: reminder.day.month, day: reminder.day.day,
            hour: reminder.hour, minute: reminder.minute
        )
    }
}
