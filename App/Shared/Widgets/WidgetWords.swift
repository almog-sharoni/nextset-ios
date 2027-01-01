import Foundation
import LiftCore
import SwiftUI

/// The words of the widgets, in the language chosen inside the app (the extension is another process: the choice
/// travels in the snapshot).
struct WidgetWords: Sendable {
    /// "en" or "he".
    let code: String
    let bundle: Bundle

    /// - Parameter language: The choice of the app; `nil` follows the iPhone.
    init(language: String?) {
        if let language, let path = Bundle.main.path(forResource: language, ofType: "lproj"),
           let chosen = Bundle(path: path) {
            code = language
            bundle = chosen
        } else {
            code = language ?? Bundle.main.preferredLocalizations.first ?? "en"
            bundle = .main
        }
    }

    /// For the tests, which compare the words of the two String Catalogs.
    init(code: String, bundle: Bundle) {
        self.code = code
        self.bundle = bundle
    }

    var locale: Locale { Locale(identifier: code) }
    var isRightToLeft: Bool { code.hasPrefix("he") }
    var direction: LayoutDirection { isRightToLeft ? .rightToLeft : .leftToRight }

    /// A name the user typed: it keeps its own direction inside a sentence.
    func name(_ text: String) -> String {
        text.isEmpty ? workout : "\u{2068}\(text)\u{2069}"
    }

    var workout: String { String(localized: "Workout", bundle: bundle) }
    var restDay: String { String(localized: "Rest day", bundle: bundle) }
    var doneForToday: String { String(localized: "Done for today", bundle: bundle) }
    var weekDone: String { String(localized: "Week done", bundle: bundle) }
    var noPlan: String { String(localized: "No plan yet", bundle: bundle, comment: "Widget: there is no plan") }
    var chooseOne: String { String(localized: "Choose one", bundle: bundle, comment: "Widget: below No plan yet") }
    var whatTraining: String { String(localized: "What are we training?", bundle: bundle) }
    var choosePlan: String { String(localized: "Choose a plan", bundle: bundle) }
    var start: String { String(localized: "Start", bundle: bundle) }
    var carryOn: String { String(localized: "Continue", bundle: bundle) }
    var thisWeek: String { String(localized: "this week", bundle: bundle) }
    /// The state of a finished workout, in the words of the Today screen. ("Done" alone is a button of the alarm.)
    var done: String { String(localized: "Workout or set is done", bundle: bundle, comment: "State, not a button") }
    var notDoneYet: String { String(localized: "Not done yet", bundle: bundle) }
    var todaysWorkout: String { String(localized: "Today's workout", bundle: bundle) }
    var yourWeek: String { String(localized: "Your week", bundle: bundle) }
    var today: String { String(localized: "Today", bundle: bundle) }
    var openNow: String { String(localized: "Open", bundle: bundle) }
    var anyDay: String { String(localized: "Any day", bundle: bundle) }
    var openApp: String { String(localized: "Open NextSet", bundle: bundle, comment: "Widget: the app has to be opened once") }
    var unlock: String {
        String(localized: "Unlock your iPhone", bundle: bundle, comment: "Widget: nothing can be read before the first unlock")
    }

    func exercises(_ count: Int) -> String {
        count == 1
            ? String(localized: "1 exercise", bundle: bundle)
            : String(localized: "\(count) exercises", bundle: bundle, locale: locale)
    }

    func sets(_ count: Int) -> String {
        count == 1
            ? String(localized: "1 set", bundle: bundle)
            : String(localized: "\(count) sets", bundle: bundle, locale: locale)
    }

    func minutes(_ count: Int) -> String {
        count == 1
            ? String(localized: "1 minute", bundle: bundle)
            : String(localized: "\(count) minutes", bundle: bundle, locale: locale)
    }

    /// "about 50 minutes"
    func aboutMinutes(_ count: Int) -> String {
        String(localized: "about \(minutes(count))", bundle: bundle, comment: "Widget: the usual length of a workout")
    }

    /// "7 exercises, about 50 minutes"; without minutes only the exercises.
    func size(exercises count: Int, minutes usual: Int?) -> String {
        guard let usual else { return exercises(count) }
        return String(localized: "\(exercises(count)), about \(minutes(usual))", bundle: bundle)
    }

    func setsOf(_ done: Int, _ all: Int) -> String {
        String(localized: "\(done) of \(all) sets", bundle: bundle, locale: locale)
    }

    func setsOfDone(_ done: Int, _ all: Int) -> String {
        String(localized: "\(done) of \(all) sets done", bundle: bundle, locale: locale)
    }

    func setNumber(_ number: Int, _ all: Int) -> String {
        String(localized: "Set \(number) of \(all)", bundle: bundle, locale: locale)
    }

    func count(_ done: Int, _ all: Int) -> String {
        String(localized: "\(done) of \(all)", bundle: bundle, locale: locale)
    }

    func countThisWeek(_ done: Int, _ all: Int) -> String {
        String(localized: "\(done) of \(all) this week", bundle: bundle, locale: locale)
    }

    func nameToday(_ text: String) -> String {
        String(localized: "\(name(text)) today", bundle: bundle, comment: "Widget above the clock: the workout of today")
    }

    /// "Upper B tomorrow", "Upper A on Sunday"; the name alone for a workout for any day.
    func next(_ next: WidgetDay.Next) -> String {
        let title = name(next.day.name)
        guard let weekday = next.weekday else { return title }
        if next.isTomorrow {
            return String(localized: "\(title) tomorrow", bundle: bundle)
        }
        return String(localized: "\(title) on \(weekdayName(weekday))", bundle: bundle)
    }

    /// "Upper A, 17 sets in 48 minutes"; the time only when it is known.
    func finished(_ workout: WidgetSnapshot.Finished) -> String {
        let title = name(workout.name)
        guard let time = workout.minutes else {
            return String(localized: "\(title), \(sets(workout.sets))", bundle: bundle)
        }
        return String(localized: "\(title), \(sets(workout.sets)) in \(minutes(time))", bundle: bundle)
    }

    func weekdayName(_ weekday: Int, short: Bool = false) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let names = short ? calendar.shortStandaloneWeekdaySymbols : calendar.standaloneWeekdaySymbols
        guard (1...names.count).contains(weekday) else { return "" }
        return names[weekday - 1]
    }

    /// What stands for a workout in place of its weekday, as on the Today screen.
    private func word(_ item: WidgetDay.WeekItem) -> String? {
        if item.isOpen { return openNow }
        if item.isDone { return done }
        if item.isToday { return today }
        return item.isMissed ? notDoneYet : nil
    }

    /// The word at the end of a row of the week.
    func note(_ item: WidgetDay.WeekItem) -> String {
        word(item) ?? item.day.weekday.map { weekdayName($0, short: true) } ?? anyDay
    }

    /// "Upper A, done" and the like, for VoiceOver.
    func spoken(_ item: WidgetDay.WeekItem) -> String {
        let note = word(item) ?? item.day.weekday.map { weekdayName($0) } ?? anyDay
        return String(localized: "\(name(item.day.name)), \(note)", bundle: bundle)
    }
}
