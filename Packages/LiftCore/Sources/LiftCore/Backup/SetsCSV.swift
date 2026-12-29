import Foundation

/// The CSV export of logged sets: one row per set, for a spreadsheet.
///
/// Columns, in this order (``defaultHeader``):
///
/// | Column | Content |
/// |---|---|
/// | Workout date | Local start of the workout, `YYYY-MM-DDThh:mm:ss` |
/// | Workout | The workout's name |
/// | Exercise | The exercise's name; blank when the exercise is not in the library given |
/// | Set | The place of the set within its exercise, counted from 1 |
/// | Type | `warmup`, `working`, `drop` or `failure` |
/// | Weight (kg) | Always kg, whatever the display unit |
/// | Reps | |
/// | RIR | The stored value: `2.5` means "2 to 3", `4` means "4 or more" |
/// | Completed at | Local time the set was marked done; blank when it was not |
/// | Exercise notes | Notes of the exercise in this workout |
/// | Workout notes | Notes of the workout |
/// | Machine | Machine name or seat setting used in this workout |
///
/// A value that was not recorded is an empty cell, never `0`. Numbers use a decimal point and no
/// grouping, whatever the locale. Workouts are listed oldest first, exercises and sets in their
/// order. Every stored set is listed, also one that is not marked done in a workout still open.
/// Cardio is not part of this export.
public enum SetsCSV {
    /// The English column titles, in column order.
    public static let defaultHeader: [String] = [
        "Workout date", "Workout", "Exercise", "Set", "Type", "Weight (kg)", "Reps", "RIR",
        "Completed at", "Exercise notes", "Workout notes", "Machine",
    ]

    /// The data rows (no header), one per set.
    ///
    /// - Parameters:
    ///   - workouts: The workouts to export, in any order.
    ///   - exercises: The exercise library, used to look up exercise names.
    ///   - calendar: Its time zone gives the local wall-clock times. Dates are always written in the
    ///     Gregorian calendar, whatever `calendar.identifier` is.
    /// - Returns: One list of twelve cells per set.
    public static func rows(
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar
    ) -> [[String]] {
        let names = Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let timeZone = calendar.timeZone
        let ordered = workouts
            .map { (workout: $0, id: $0.id.uuidString) }
            .sorted { lhs, rhs in
                lhs.workout.startedAt != rhs.workout.startedAt
                    ? lhs.workout.startedAt < rhs.workout.startedAt
                    : lhs.id < rhs.id
            }
            .map(\.workout)

        var rows: [[String]] = []
        for workout in ordered {
            let workoutDate = BackupDate.localDateTimeString(from: workout.startedAt, timeZone: timeZone) ?? ""
            for exercise in workout.orderedExercises {
                let exerciseName = names[exercise.exerciseID] ?? ""
                for (index, set) in exercise.orderedSets.enumerated() {
                    rows.append([
                        workoutDate,
                        workout.name,
                        exerciseName,
                        String(index + 1),
                        set.type.rawValue,
                        number(set.weightKg),
                        set.reps.map { String($0) } ?? "",
                        number(set.rir),
                        set.completedAt.flatMap { BackupDate.localDateTimeString(from: $0, timeZone: timeZone) } ?? "",
                        exercise.notes,
                        workout.notes,
                        exercise.machine ?? "",
                    ])
                }
            }
        }
        return rows
    }

    /// The CSV text of the sets, without a byte order mark.
    ///
    /// - Parameters:
    ///   - workouts: The workouts to export, in any order.
    ///   - exercises: The exercise library, used to look up exercise names.
    ///   - calendar: Its time zone gives the local wall-clock times.
    ///   - header: The titles of the first row; pass translated titles to localize them, or `nil` to
    ///     write no header row. ``defaultHeader`` by default.
    ///   - lineEnding: The line ending; CRLF by default.
    public static func text(
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar,
        header: [String]? = SetsCSV.defaultHeader,
        lineEnding: CSVLineEnding = .crlf
    ) -> String {
        CSVWriter.text(
            rows: allRows(workouts: workouts, exercises: exercises, calendar: calendar, header: header),
            lineEnding: lineEnding
        )
    }

    /// The CSV file of the sets as UTF-8 bytes.
    ///
    /// - Parameters:
    ///   - workouts: The workouts to export, in any order.
    ///   - exercises: The exercise library, used to look up exercise names.
    ///   - calendar: Its time zone gives the local wall-clock times.
    ///   - header: The titles of the first row, or `nil` for no header row. ``defaultHeader`` by default.
    ///   - lineEnding: The line ending; CRLF by default.
    ///   - includeByteOrderMark: Start the file with the UTF-8 byte order mark so that Excel reads
    ///     Hebrew correctly; `true` by default.
    public static func data(
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar,
        header: [String]? = SetsCSV.defaultHeader,
        lineEnding: CSVLineEnding = .crlf,
        includeByteOrderMark: Bool = true
    ) -> Data {
        CSVWriter.data(
            rows: allRows(workouts: workouts, exercises: exercises, calendar: calendar, header: header),
            lineEnding: lineEnding,
            includeByteOrderMark: includeByteOrderMark
        )
    }

    private static func allRows(
        workouts: [WorkoutRecord],
        exercises: [ExerciseRecord],
        calendar: Calendar,
        header: [String]?
    ) -> [[String]] {
        let body = rows(workouts: workouts, exercises: exercises, calendar: calendar)
        return header.map { [$0] + body } ?? body
    }

    /// A number as a spreadsheet reads it: `40`, `42.5`, `2.5`. Blank when there is no value.
    static func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "" }
        if value == value.rounded(), abs(value) < 1e15 {
            return String(Int64(value))
        }
        return value.description
    }
}
