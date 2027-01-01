import Foundation

/// What the widgets know about the training: a small file the app writes into the App Group after each change.
///
/// The widget extension never opens the database. It reads this value and asks ``WidgetDay`` what a given day looks
/// like, so that it can turn the page at midnight without the app. Nothing in here depends on the day it was written:
/// a week is worked out from the workouts and their dates.
public struct WidgetSnapshot: Codable, Hashable, Sendable {
    /// The version of the file's layout. A file of another version counts as not there.
    public static let currentVersion = 1

    /// How many days back finished workouts are kept: more than a week, which is all any later day can ask for.
    public static let historyDays = 14

    /// A workout day of the active plan.
    public struct Day: Codable, Hashable, Sendable {
        public var id: UUID
        /// Data: shown as entered.
        public var name: String
        public var colorHex: String
        /// 1 = Sunday … 7 = Saturday; `nil` for "any day".
        public var weekday: Int?
        public var sortOrder: Int
        public var exercises: Int
        public var sets: Int
        /// The usual or estimated length; `nil` when nothing can be said.
        public var minutes: Int?
        /// The name of the picture of its first exercise, without the ending for light or dark.
        public var picture: String?

        public init(
            id: UUID, name: String, colorHex: String, weekday: Int?, sortOrder: Int, exercises: Int, sets: Int,
            minutes: Int?, picture: String?
        ) {
            self.id = id
            self.name = name
            self.colorHex = colorHex
            self.weekday = weekday
            self.sortOrder = sortOrder
            self.exercises = exercises
            self.sets = sets
            self.minutes = minutes
            self.picture = picture
        }
    }

    /// A workout that was finished.
    public struct Finished: Codable, Hashable, Sendable {
        public var planDayID: UUID?
        public var name: String
        public var colorHex: String
        public var startedAt: Date
        /// Working sets done.
        public var sets: Int
        /// `nil` when the length is not known.
        public var minutes: Int?

        public init(planDayID: UUID?, name: String, colorHex: String, startedAt: Date, sets: Int, minutes: Int?) {
            self.planDayID = planDayID
            self.name = name
            self.colorHex = colorHex
            self.startedAt = startedAt
            self.sets = sets
            self.minutes = minutes
        }
    }

    /// The workout that is open.
    public struct Open: Codable, Hashable, Sendable {
        public var planDayID: UUID?
        public var name: String
        public var colorHex: String
        public var startedAt: Date
        public var setsDone: Int
        public var setsAll: Int
        /// The picture of the exercise that goes on.
        public var picture: String?

        public init(
            planDayID: UUID?, name: String, colorHex: String, startedAt: Date, setsDone: Int, setsAll: Int, picture: String?
        ) {
            self.planDayID = planDayID
            self.name = name
            self.colorHex = colorHex
            self.startedAt = startedAt
            self.setsDone = setsDone
            self.setsAll = setsAll
            self.picture = picture
        }
    }

    public var version: Int
    /// The language chosen inside the app, "en" or "he"; `nil`: as the iPhone.
    public var language: String?
    public var firstWeekday: Int
    /// The workout days of the active plan; empty without a plan.
    public var days: [Day]
    public var finished: [Finished]
    public var open: Open?
    /// The picture for "no plan".
    public var idlePicture: String?
    /// `true` only when no workout was ever finished. A file without it (an older one) means "has trained".
    public var neverTrained: Bool?
    /// When the first finished workout started; days before it are not "not done yet". `nil` when unknown.
    public var firstWorkoutAt: Date?

    public init(
        language: String?, firstWeekday: Int, days: [Day], finished: [Finished], open: Open?, idlePicture: String? = nil,
        neverTrained: Bool? = nil, firstWorkoutAt: Date? = nil
    ) {
        version = Self.currentVersion
        self.language = language
        self.firstWeekday = firstWeekday
        self.days = days
        self.finished = finished
        self.open = open
        self.idlePicture = idlePicture
        self.neverTrained = neverTrained
        self.firstWorkoutAt = firstWorkoutAt
    }

    /// Whether the Week widget would look different for `other`: it shows no set count and no person of the
    /// open workout.
    public func changesWeek(comparedWith other: WidgetSnapshot) -> Bool {
        func reduced(_ value: WidgetSnapshot) -> WidgetSnapshot {
            var value = value
            value.open?.setsDone = 0
            value.open?.setsAll = 0
            value.open?.picture = nil
            value.idlePicture = nil
            value.days = value.days.map {
                var day = $0
                day.picture = nil
                day.exercises = 0
                day.sets = 0
                day.minutes = nil
                return day
            }
            value.finished = value.finished.map {
                var workout = $0
                workout.sets = 0
                workout.minutes = nil
                return workout
            }
            return value
        }
        return reduced(self) != reduced(other)
    }

    // MARK: File form

    /// The bytes of the file. The same value gives the same bytes, so that an unchanged snapshot is not written twice.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// `nil` for bytes that are not a snapshot of this version.
    public static func decode(_ data: Data) -> WidgetSnapshot? {
        guard let value = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
              value.version == currentVersion
        else { return nil }
        return value
    }
}
