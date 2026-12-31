import ActivityKit
import Foundation
import LiftCore
import LiftData

/// The Live Activity of the rest timer: what the Lock Screen and the Dynamic Island show while a rest
/// runs (docs/SPEC.md, "Rest timer").
///
/// This file is compiled into the app (which starts, updates and ends the activity) and into the widget
/// extension (which draws it: `RestTimerLiveActivity`).
///
/// The activity has no fixed attributes: everything it shows can change (+30 s, a new rest for another
/// exercise) and therefore lives in ``ContentState``.
struct RestTimerAttributes: ActivityAttributes {
    /// What the activity shows at one moment.
    ///
    /// Like `RestTimerState` it holds the instant the rest ends, never a running count: the countdown
    /// on the Lock Screen is drawn by the system from ``endDate`` (`Text(timerInterval:)`), so it is
    /// right without the app running.
    struct ContentState: Codable, Hashable, Sendable {
        /// When the rest started (the start of the progress bar).
        var startDate: Date
        /// When the rest ends.
        var endDate: Date
        /// The exercise the rest belongs to, as the user named it. Empty when unknown.
        var exerciseName: String
        /// `true` once the app has said that the rest is over. Without the app running, the activity
        /// learns the same from its stale date (see ``isFinished(isStale:at:)``).
        var isOver: Bool

        /// The set that comes after the rest; `nil` when the app did not say.
        var next: NextSet?

        /// The language chosen inside the app ("en", "he"); `nil`: as the iPhone. The widget extension is
        /// another process: this is how the activity is written again when the choice changes.
        var language: String?

        /// What the Lock Screen shows of the set that is next.
        struct NextSet: Codable, Hashable, Sendable {
            /// The exercise, as the user named it.
            var exerciseName: String
            /// The number of the set, warm-ups not counted.
            var number: Int
            /// Weight and reps, "45 kg × 11"; "–" for what is not known.
            var values: String
            /// The colour of the workout, as stored.
            var colorHex: String
            /// The file of the rendered picture in ``pictureFolder``; `nil` when there is none.
            var picture: String?
        }

        /// Where the app puts the pictures the activity shows: in the App Group, which the widget
        /// extension reads too.
        static var pictureFolder: URL? {
            AppGroup.containerURL?.appendingPathComponent("LiveActivity", isDirectory: true)
        }

        /// Creates a content state from its values. A start after the end is moved to the end.
        init(startDate: Date, endDate: Date, exerciseName: String, isOver: Bool = false) {
            self.startDate = min(startDate, endDate)
            self.endDate = endDate
            self.exerciseName = exerciseName
            self.isOver = isOver
        }

        /// The content for a timer of the app.
        /// - Parameters:
        ///   - timer: The rest timer (`SharedSettings.restTimerState`).
        ///   - isOver: Whether the rest ran to its end.
        init(_ timer: RestTimerState, isOver: Bool = false) {
            self.init(
                startDate: timer.startDate,
                endDate: timer.endDate,
                exerciseName: timer.exerciseName,
                isOver: isOver
            )
        }

        /// The interval the countdown and the progress bar run over. Never an invalid range.
        var countdownRange: ClosedRange<Date> {
            min(startDate, endDate)...endDate
        }

        /// Whether the activity shows "Rest over" instead of the countdown.
        /// - Parameters:
        ///   - isStale: `ActivityViewContext.isStale`: the system sets it at the stale date, which the
        ///     app sets to ``endDate``.
        ///   - now: The moment the view is drawn.
        func isFinished(isStale: Bool, at now: Date) -> Bool {
            isOver || isStale || now >= endDate
        }
    }

    /// Creates the (empty) attributes of a rest timer activity.
    init() {}
}
