import Foundation
import LiftCore

/// Made-up training for the places where the system shows a widget before there is anything to show: the placeholder and
/// the widget gallery. Never shown in place of the person's own data.
enum WidgetSample {
    static func snapshot(at now: Date, language: String?, calendar: Calendar = .current) -> WidgetSnapshot {
        let weekday = DayKey(now, calendar: calendar).weekday
        let names = ["Upper A", "Lower A", "Upper B", "Lower B"]
        let colors = ["#C8202F", "#1550C0", "#F4B400", "#0B7A3E"]
        let days = names.indices.map { index in
            WidgetSnapshot.Day(
                id: UUID(uuidString: "5A000000-0000-0000-0000-00000000000\(index)")!, name: names[index],
                colorHex: colors[index], weekday: (weekday - 1 + index * 2) % 7 + 1, sortOrder: index,
                exercises: 7, sets: 17, minutes: 50, picture: nil
            )
        }
        return WidgetSnapshot(language: language, firstWeekday: weekday, days: days, finished: [], open: nil)
    }
}
