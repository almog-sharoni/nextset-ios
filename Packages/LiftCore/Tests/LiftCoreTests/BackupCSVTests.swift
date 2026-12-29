import Foundation
import Testing
@testable import LiftCore

/// A strict RFC 4180 reader, written for the tests only: what a spreadsheet would make of the text.
private enum CSVReader {
    /// The rows of `text`, or `nil` when the text breaks the rules (a quote in an unquoted field, text
    /// after a closing quote, a quoted field that never ends).
    static func rows(_ text: String) -> [[String]]? {
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var index = text.unicodeScalars.startIndex
        let scalars = text.unicodeScalars
        let end = scalars.endIndex
        var atFieldStart = true
        var pendingRow = false

        func endField() {
            row.append(String(field))
            field = String.UnicodeScalarView()
            atFieldStart = true
        }
        func endRow() {
            endField()
            rows.append(row)
            row = []
            pendingRow = false
        }

        while index < end {
            let scalar = scalars[index]
            if atFieldStart, scalar == "\"" {
                // Quoted field.
                index = scalars.index(after: index)
                var closed = false
                while index < end {
                    let inner = scalars[index]
                    index = scalars.index(after: index)
                    if inner == "\"" {
                        if index < end, scalars[index] == "\"" {
                            field.append("\"")
                            index = scalars.index(after: index)
                        } else {
                            closed = true
                            break
                        }
                    } else {
                        field.append(inner)
                    }
                }
                guard closed else { return nil }
                // Only a comma or a line ending may follow.
                if index < end, scalars[index] != ",", scalars[index] != "\r", scalars[index] != "\n" { return nil }
                atFieldStart = false
                pendingRow = true
                continue
            }
            switch scalar {
            case ",":
                endField()
                pendingRow = true
                index = scalars.index(after: index)
            case "\r":
                let next = scalars.index(after: index)
                guard next < end, scalars[next] == "\n" else { return nil }
                endRow()
                index = scalars.index(after: next)
            case "\n":
                endRow()
                index = scalars.index(after: index)
            case "\"":
                return nil
            default:
                field.append(scalar)
                atFieldStart = false
                pendingRow = true
                index = scalars.index(after: index)
            }
        }
        if pendingRow { endRow() }
        return rows
    }
}

@Suite("Backup: CSV writer")
struct CSVWriterTests {
    @Test(arguments: [
        ("", ""),
        ("plain", "plain"),
        ("two words", "two words"),
        ("42.5", "42.5"),
        ("אימון טוב", "אימון טוב"),
        ("a,b", "\"a,b\""),
        ("הערה, עם פסיק", "\"הערה, עם פסיק\""),
        ("say \"hi\"", "\"say \"\"hi\"\"\""),
        ("\"", "\"\"\"\""),
        ("\"\"", "\"\"\"\"\"\""),
        ("line\nbreak", "\"line\nbreak\""),
        ("carriage\rreturn", "\"carriage\rreturn\""),
        ("windows\r\nbreak", "\"windows\r\nbreak\""),
        ("\n", "\"\n\""),
        (",", "\",\""),
        (" leading", "\" leading\""),
        ("trailing ", "\"trailing \""),
        ("\ttab first", "\"\ttab first\""),
        ("tab last\t", "\"tab last\t\""),
        ("tab\tinside", "tab\tinside"),
        (" ", "\" \""),
        ("semi;colon", "semi;colon"),
        ("it's", "it's"),
        ("=SUM(A1:A2)", "=SUM(A1:A2)"),
        ("-5", "-5"),
        ("+972", "+972"),
        ("@home", "@home"),
        ("שורה \"שנייה\", עם פסיק\nושבירה", "\"שורה \"\"שנייה\"\", עם פסיק\nושבירה\""),
    ])
    func fieldQuoting(value: String, expected: String) {
        #expect(Array(CSVWriter.field(value).unicodeScalars) == Array(expected.unicodeScalars))
    }

    @Test func aQuoteFollowedByACombiningMarkIsStillDoubled() {
        // "\"\u{301}" is a single character; the quote inside must not be missed.
        let value = "a\"\u{301}b"
        let field = CSVWriter.field(value)
        #expect(Array(field.unicodeScalars) == Array("\"a\"\"\u{301}b\"".unicodeScalars))
        #expect(CSVReader.rows(field + "\r\n") == [[value]])
    }

    @Test func rowJoinsFieldsWithCommas() {
        #expect(CSVWriter.row([]) == "")
        #expect(CSVWriter.row(["a"]) == "a")
        #expect(CSVWriter.row(["a", "", "c"]) == "a,,c")
        #expect(CSVWriter.row(["", "", ""]) == ",,")
        #expect(CSVWriter.row(["a,b", "c\"d", "ה"]) == "\"a,b\",\"c\"\"d\",ה")
    }

    @Test func everyRowEndsWithTheLineEnding() {
        let rows = [["a", "b"], ["c", "d"]]
        #expect(Array(CSVWriter.text(rows: rows).utf8) == Array("a,b\r\nc,d\r\n".utf8))
        #expect(CSVWriter.text(rows: rows, lineEnding: .lf) == "a,b\nc,d\n")
        #expect(CSVWriter.text(rows: []) == "")
        #expect(CSVLineEnding.crlf.rawValue == "\r\n")
        #expect(CSVLineEnding.lf.rawValue == "\n")
        #expect(CSVLineEnding.allCases.count == 2)
    }

    @Test func byteOrderMarkIsOptional() {
        let rows = [["שלום", "a"]]
        let withMark = CSVWriter.data(rows: rows)
        let without = CSVWriter.data(rows: rows, includeByteOrderMark: false)
        #expect(Array(withMark.prefix(3)) == [0xEF, 0xBB, 0xBF])
        #expect(withMark.dropFirst(3) == without)
        #expect(Array(without) == Array("שלום,a\r\n".utf8))
        #expect(CSVWriter.byteOrderMark == [0xEF, 0xBB, 0xBF])
        // An empty export with a mark is just the mark.
        #expect(Array(CSVWriter.data(rows: [])) == [0xEF, 0xBB, 0xBF])
        #expect(CSVWriter.data(rows: [], includeByteOrderMark: false).isEmpty)
    }

    @Test func hebrewIsWrittenAsUTF8() {
        let data = CSVWriter.data(rows: [["אימון"]], lineEnding: .lf, includeByteOrderMark: false)
        #expect(Array(data) == [0xD7, 0x90, 0xD7, 0x99, 0xD7, 0x9E, 0xD7, 0x95, 0xD7, 0x9F, 0x0A])
    }

    @Test func aStrictReaderGetsBackEveryAwkwardValue() throws {
        let values = BackupFixtures.awkwardNotes + ["\"", "\"\"", ",", "\r", "\n", "\r\n", ",\",\n", "a\"\u{301}", "\u{FEFF}bom inside", "👨‍👩‍👧"]
        let rows = values.map { [$0, "x", $0] } + [values]
        for lineEnding in CSVLineEnding.allCases {
            let parsed = try #require(CSVReader.rows(CSVWriter.text(rows: rows, lineEnding: lineEnding)))
            #expect(parsed.count == rows.count)
            for (parsedRow, row) in zip(parsed, rows) {
                #expect(parsedRow.map { Array($0.unicodeScalars) } == row.map { Array($0.unicodeScalars) })
            }
        }
    }

    @Test func aStrictReaderGetsBackRandomText() throws {
        let alphabet: [String] = ["a", "b", " ", ",", "\"", "\n", "\r", "\r\n", "\t", "א", "ב", ";", "'", "=", "1", "\u{301}"]
        var random = SyntheticRandom(seed: 31)
        var rows: [[String]] = []
        for _ in 0..<400 {
            rows.append((0..<random.int(1...6)).map { _ in
                (0..<random.int(0...8)).map { _ in random.pick(alphabet) }.joined()
            })
        }
        // A row with one empty cell reads back as an empty line; the reader gives one empty cell too.
        let parsed = try #require(CSVReader.rows(CSVWriter.text(rows: rows)))
        #expect(parsed.count == rows.count)
        var mismatches = 0
        for (parsedRow, row) in zip(parsed, rows)
            where parsedRow.map({ Array($0.unicodeScalars) }) != row.map({ Array($0.unicodeScalars) }) {
            mismatches += 1
        }
        #expect(mismatches == 0)
    }
}

@Suite("Backup: sets CSV")
struct SetsCSVTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func calendar(_ zone: String, identifier: Calendar.Identifier = .gregorian) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private let press = ExerciseRecord(
        id: Fixed.uuid(500), name: "Synthetic Press", muscleGroup: .chest, equipment: .machine, loadType: .total,
        repMin: 10, repMax: 12, stepKg: 2.5, restSeconds: 150, updatedAt: Fixed.now
    )

    private func set(_ number: Int, order: Int, type: SetType = .working, weight: Double? = 40, reps: Int? = 10, rir: Double? = 2, done: TimeInterval? = 300) -> SetRecord {
        SetRecord(
            id: Fixed.uuid(number), order: order, type: type, weightKg: weight, reps: reps, rir: rir,
            completedAt: done.map { Fixed.time($0) }, updatedAt: Fixed.now
        )
    }

    private func workout(
        _ number: Int = 1,
        name: String = "Day A",
        start: Date = Fixed.now,
        notes: String = "",
        exerciseID: UUID = Fixed.uuid(500),
        exerciseNotes: String = "",
        machine: String? = nil,
        sets: [SetRecord]
    ) -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(number), name: name, colorHex: "#000000", startedAt: start, status: .done, notes: notes,
            exercises: [
                WorkoutExerciseRecord(
                    id: Fixed.uuid(number + 1000), exerciseID: exerciseID, order: 0, notes: exerciseNotes, machine: machine,
                    plannedSets: 3, repMin: 10, repMax: 12, restSeconds: 150, stepKg: 2.5, isFromPlan: true, sets: sets,
                    updatedAt: Fixed.now
                ),
            ],
            updatedAt: Fixed.now
        )
    }

    // MARK: Columns

    @Test func headerNamesTheTwelveColumns() {
        #expect(SetsCSV.defaultHeader == [
            "Workout date", "Workout", "Exercise", "Set", "Type", "Weight (kg)", "Reps", "RIR",
            "Completed at", "Exercise notes", "Workout notes", "Machine",
        ])
        let text = SetsCSV.text(workouts: [], exercises: [], calendar: utc)
        #expect(text == "Workout date,Workout,Exercise,Set,Type,Weight (kg),Reps,RIR,Completed at,Exercise notes,Workout notes,Machine\r\n")
    }

    @Test func oneFullRow() {
        let source = workout(
            notes: "Felt strong", exerciseNotes: "Slow negatives", machine: "Seat 4",
            sets: [set(1, order: 0, weight: 42.5, reps: 11, rir: 2.5, done: 305.9)]
        )
        let rows = SetsCSV.rows(workouts: [source], exercises: [press], calendar: utc)
        #expect(rows == [[
            "2026-05-28T20:26:40", "Day A", "Synthetic Press", "1", "working", "42.5", "11", "2.5",
            "2026-05-28T20:31:45", "Slow negatives", "Felt strong", "Seat 4",
        ]])
        let text = SetsCSV.text(workouts: [source], exercises: [press], calendar: utc, header: nil)
        #expect(text == "2026-05-28T20:26:40,Day A,Synthetic Press,1,working,42.5,11,2.5,2026-05-28T20:31:45,Slow negatives,Felt strong,Seat 4\r\n")
    }

    @Test func everyRowHasTwelveCells() {
        let document = BackupFixtures.largeDocument()
        let rows = SetsCSV.rows(workouts: document.workouts, exercises: document.exercises, calendar: utc)
        #expect(rows.count == document.contents.count(of: .set))
        #expect(rows.allSatisfy { $0.count == SetsCSV.defaultHeader.count })
    }

    // MARK: Blank values

    @Test func blankRIRIsAnEmptyCellNeverZero() {
        let rows = SetsCSV.rows(
            workouts: [workout(sets: [set(1, order: 0, rir: nil), set(2, order: 1, rir: 0), set(3, order: 2, rir: 4)])],
            exercises: [press],
            calendar: utc
        )
        #expect(rows.map { $0[7] } == ["", "0", "4"])
        let text = SetsCSV.text(workouts: [workout(sets: [set(1, order: 0, rir: nil)])], exercises: [press], calendar: utc, header: nil)
        #expect(text == "2026-05-28T20:26:40,Day A,Synthetic Press,1,working,40,10,,2026-05-28T20:31:40,,,\r\n")
    }

    @Test func everyValueThatWasNotRecordedIsAnEmptyCell() {
        let empty = set(1, order: 0, weight: nil, reps: nil, rir: nil, done: nil)
        let rows = SetsCSV.rows(workouts: [workout(sets: [empty])], exercises: [], calendar: utc)
        #expect(rows == [["2026-05-28T20:26:40", "Day A", "", "1", "working", "", "", "", "", "", "", ""]])
        let text = SetsCSV.text(workouts: [workout(sets: [empty])], exercises: [], calendar: utc, header: nil)
        #expect(text == "2026-05-28T20:26:40,Day A,,1,working,,,,,,,\r\n")
    }

    @Test func aRealZeroIsWrittenAsZero() {
        let rows = SetsCSV.rows(
            workouts: [workout(sets: [set(1, order: 0, weight: 0, reps: 0, rir: 0)])],
            exercises: [press],
            calendar: utc
        )
        #expect(rows[0][5] == "0")
        #expect(rows[0][6] == "0")
        #expect(rows[0][7] == "0")
    }

    @Test(arguments: [
        (40.0, "40"), (42.5, "42.5"), (1.25, "1.25"), (0.5, "0.5"), (2.5, "2.5"), (3.5, "3.5"), (100.0, "100"),
        (0.1, "0.1"), (-0.0, "0"), (-2.5, "-2.5"), (1234567.0, "1234567"), (92.4, "92.4"),
    ])
    func numbersUseAPointAndNoTrailingZero(value: Double, expected: String) {
        #expect(SetsCSV.number(value) == expected)
    }

    @Test func numbersThatAreNotValuesAreBlank() {
        #expect(SetsCSV.number(nil) == "")
        #expect(SetsCSV.number(.nan) == "")
        #expect(SetsCSV.number(.infinity) == "")
    }

    @Test func halfStepRIRKeepsItsHalf() {
        let rows = SetsCSV.rows(
            workouts: [workout(sets: [set(1, order: 0, rir: 2.5), set(2, order: 1, rir: 3.5), set(3, order: 2, rir: 0.5)])],
            exercises: [press],
            calendar: utc
        )
        #expect(rows.map { $0[7] } == ["2.5", "3.5", "0.5"])
    }

    // MARK: Text

    @Test func hebrewCommasQuotesAndLineBreaksAreQuotedCorrectly() throws {
        let hebrew = ExerciseRecord(
            id: Fixed.uuid(501), name: "לחיצת חזה, במכונה", muscleGroup: .chest, equipment: .machine, loadType: .total,
            repMin: 10, repMax: 12, stepKg: 2.5, restSeconds: 150, updatedAt: Fixed.now
        )
        let source = workout(
            name: "יום א׳ \"כבד\"",
            notes: "שורה ראשונה\nשורה שנייה",
            exerciseID: hebrew.id,
            exerciseNotes: "מושב 4, ידית \"רחבה\"",
            machine: "מכונה 3",
            sets: [set(1, order: 0)]
        )
        let text = SetsCSV.text(workouts: [source], exercises: [hebrew], calendar: utc, header: nil)
        let expected = "2026-05-28T20:26:40,\"יום א׳ \"\"כבד\"\"\",\"לחיצת חזה, במכונה\",1,working,40,10,2,2026-05-28T20:31:40,"
            + "\"מושב 4, ידית \"\"רחבה\"\"\",\"שורה ראשונה\nשורה שנייה\",מכונה 3\r\n"
        #expect(Array(text.unicodeScalars) == Array(expected.unicodeScalars))

        let parsed = try #require(CSVReader.rows(text))
        #expect(parsed == SetsCSV.rows(workouts: [source], exercises: [hebrew], calendar: utc))
        #expect(parsed.first?[1] == "יום א׳ \"כבד\"")
        #expect(parsed.first?[10] == "שורה ראשונה\nשורה שנייה")
    }

    @Test func aStrictReaderGetsBackTheWholeExport() throws {
        let document = BackupFixtures.largeDocument()
        let jerusalem = calendar("Asia/Jerusalem")
        let rows = SetsCSV.rows(workouts: document.workouts, exercises: document.exercises, calendar: jerusalem)
        for lineEnding in CSVLineEnding.allCases {
            let text = SetsCSV.text(workouts: document.workouts, exercises: document.exercises, calendar: jerusalem, lineEnding: lineEnding)
            let parsed = try #require(CSVReader.rows(text))
            #expect(parsed.count == rows.count + 1)
            #expect(parsed.first == SetsCSV.defaultHeader)
            var mismatches = 0
            for (parsedRow, row) in zip(parsed.dropFirst(), rows)
                where parsedRow.map({ Array($0.unicodeScalars) }) != row.map({ Array($0.unicodeScalars) }) {
                mismatches += 1
            }
            #expect(mismatches == 0)
        }
        // The synthetic notes really contain what needs quoting.
        #expect(rows.contains { $0[9].contains(",") || $0[10].contains(",") })
        #expect(rows.contains { $0[9].contains("\"") || $0[10].contains("\"") })
        #expect(rows.contains { $0[9].contains("\n") || $0[10].contains("\n") })
        #expect(rows.contains { $0[9].contains("הערה") || $0[10].contains("הערה") })
        #expect(rows.contains { $0[7].isEmpty })
    }

    @Test func everySetOfTheLargeDocumentIsInItsRow() {
        let document = BackupFixtures.largeDocument()
        let rows = SetsCSV.rows(workouts: document.workouts, exercises: document.exercises, calendar: utc)
        let names = Dictionary(uniqueKeysWithValues: document.exercises.map { ($0.id, $0.name) })
        var expected: [[String]] = []
        for workout in document.workouts.sorted(by: { $0.startedAt < $1.startedAt }) {
            for exercise in workout.orderedExercises {
                for (index, set) in exercise.orderedSets.enumerated() {
                    expected.append([
                        workout.name, names[exercise.exerciseID] ?? "?", String(index + 1), set.type.rawValue,
                        set.weightKg.map { SetsCSV.number($0) } ?? "", set.reps.map(String.init) ?? "",
                        set.rir.map { SetsCSV.number($0) } ?? "", exercise.notes, workout.notes, exercise.machine ?? "",
                    ])
                }
            }
        }
        #expect(rows.map { [$0[1], $0[2], $0[3], $0[4], $0[5], $0[6], $0[7], $0[9], $0[10], $0[11]] } == expected)
        // No blank RIR became a number and no number became blank.
        let blankInData = document.contents.allSets.filter { $0.rir == nil }.count
        #expect(rows.filter { $0[7].isEmpty }.count == blankInData)
        #expect(blankInData > 0)
    }

    // MARK: Dates

    @Test func timesAreLocalToTheCalendarsTimeZone() {
        let source = workout(sets: [set(1, order: 0)])
        func dates(_ calendar: Calendar) -> [String] {
            let row = SetsCSV.rows(workouts: [source], exercises: [press], calendar: calendar)[0]
            return [row[0], row[8]]
        }
        #expect(dates(utc) == ["2026-05-28T20:26:40", "2026-05-28T20:31:40"])
        #expect(dates(calendar("Asia/Jerusalem")) == ["2026-05-28T23:26:40", "2026-05-28T23:31:40"])
        #expect(dates(calendar("America/Los_Angeles")) == ["2026-05-28T13:26:40", "2026-05-28T13:31:40"])
        #expect(dates(calendar("Asia/Tokyo")) == ["2026-05-29T05:26:40", "2026-05-29T05:31:40"])
    }

    @Test func winterAndSummerTimeInIsrael() throws {
        let winter = try #require(BackupDate.date(from: "2026-01-15T18:00:00Z"))
        let summer = try #require(BackupDate.date(from: "2026-07-15T18:00:00Z"))
        let rows = SetsCSV.rows(
            workouts: [
                workout(1, start: winter, sets: [set(1, order: 0, done: nil)]),
                workout(2, start: summer, sets: [set(2, order: 0, done: nil)]),
            ],
            exercises: [press],
            calendar: calendar("Asia/Jerusalem")
        )
        #expect(rows.map { $0[0] } == ["2026-01-15T20:00:00", "2026-07-15T21:00:00"])
    }

    @Test func datesAreGregorianWhateverTheCalendar() {
        let source = workout(sets: [set(1, order: 0)])
        for identifier in [Calendar.Identifier.hebrew, .buddhist, .islamicCivil, .japanese] {
            let row = SetsCSV.rows(workouts: [source], exercises: [press], calendar: calendar("Asia/Jerusalem", identifier: identifier))[0]
            #expect(row[0] == "2026-05-28T23:26:40")
        }
    }

    @Test func aSetThatIsNotDoneHasNoCompletionTime() {
        let rows = SetsCSV.rows(
            workouts: [workout(sets: [set(1, order: 0, done: 60), set(2, order: 1, done: nil)])],
            exercises: [press],
            calendar: utc
        )
        #expect(rows.count == 2)
        #expect(rows.map { $0[8] } == ["2026-05-28T20:27:40", ""])
    }

    // MARK: Order and lookup

    @Test func workoutsAreListedOldestFirst() {
        let rows = SetsCSV.rows(
            workouts: [
                workout(3, name: "Third", start: Fixed.time(3000), sets: [set(1, order: 0)]),
                workout(1, name: "First", start: Fixed.time(1000), sets: [set(2, order: 0)]),
                workout(2, name: "Second", start: Fixed.time(2000), sets: [set(3, order: 0)]),
            ],
            exercises: [press],
            calendar: utc
        )
        #expect(rows.map { $0[1] } == ["First", "Second", "Third"])
    }

    @Test func workoutsThatStartedTogetherAreListedByUUID() {
        let first = workout(1, name: "One", sets: [set(1, order: 0)])
        let second = workout(2, name: "Two", sets: [set(2, order: 0)])
        let forward = SetsCSV.rows(workouts: [first, second], exercises: [press], calendar: utc)
        let backward = SetsCSV.rows(workouts: [second, first], exercises: [press], calendar: utc)
        #expect(forward == backward)
        #expect(forward.map { $0[1] } == ["One", "Two"])
    }

    @Test func setsAreNumberedByTheirPlaceNotTheirStoredOrder() {
        let rows = SetsCSV.rows(
            workouts: [workout(sets: [
                set(1, order: 7, reps: 9), set(2, order: 3, reps: 12), set(3, order: 5, reps: 10),
            ])],
            exercises: [press],
            calendar: utc
        )
        #expect(rows.map { $0[3] } == ["1", "2", "3"])
        #expect(rows.map { $0[6] } == ["12", "10", "9"])
    }

    @Test func exercisesFollowTheirOrderInTheWorkout() {
        let other = ExerciseRecord(
            id: Fixed.uuid(501), name: "Synthetic Row", muscleGroup: .back, equipment: .cable, loadType: .total,
            repMin: 10, repMax: 12, stepKg: 2.5, restSeconds: 150, updatedAt: Fixed.now
        )
        func entry(_ number: Int, _ exerciseID: UUID, order: Int) -> WorkoutExerciseRecord {
            WorkoutExerciseRecord(
                id: Fixed.uuid(number), exerciseID: exerciseID, order: order, plannedSets: 3, repMin: 10, repMax: 12,
                restSeconds: 150, stepKg: 2.5, isFromPlan: true, sets: [set(number + 100, order: 0)], updatedAt: Fixed.now
            )
        }
        let source = WorkoutRecord(
            id: Fixed.uuid(1), name: "Day A", colorHex: "#000000", startedAt: Fixed.now, status: .done,
            exercises: [entry(11, press.id, order: 1), entry(12, other.id, order: 0)], updatedAt: Fixed.now
        )
        let rows = SetsCSV.rows(workouts: [source], exercises: [press, other], calendar: utc)
        #expect(rows.map { $0[2] } == ["Synthetic Row", "Synthetic Press"])
    }

    @Test func anExerciseThatIsNotInTheLibraryHasABlankName() {
        let rows = SetsCSV.rows(workouts: [workout(exerciseID: Fixed.uuid(404), sets: [set(1, order: 0)])], exercises: [press], calendar: utc)
        #expect(rows[0][2] == "")
        #expect(rows[0][5] == "40")
    }

    @Test func setTypesAreWrittenAsTheirRawValues() {
        let rows = SetsCSV.rows(
            workouts: [workout(sets: SetType.allCases.enumerated().map { set($0.offset + 1, order: $0.offset, type: $0.element) })],
            exercises: [press],
            calendar: utc
        )
        #expect(rows.map { $0[4] } == ["warmup", "working", "drop", "failure"])
    }

    @Test func cardioAndWorkoutsWithoutSetsGiveNoRows() {
        var source = workout(sets: [])
        source.cardio = [CardioRecord(id: Fixed.uuid(9), workoutID: source.id, date: Fixed.now, type: CardioType.walk, minutes: 30, updatedAt: Fixed.now)]
        #expect(SetsCSV.rows(workouts: [source], exercises: [press], calendar: utc).isEmpty)
    }

    // MARK: Header and bytes

    @Test func headerCanBeTranslatedOrLeftOut() {
        let source = workout(sets: [set(1, order: 0)])
        let hebrew = ["תאריך", "אימון", "תרגיל", "סט", "סוג", "משקל (ק\"ג)", "חזרות", "RIR", "הושלם", "הערות תרגיל", "הערות אימון", "מכונה"]
        let translated = SetsCSV.text(workouts: [source], exercises: [press], calendar: utc, header: hebrew, lineEnding: .lf)
        let lines = translated.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines.first == "תאריך,אימון,תרגיל,סט,סוג,\"משקל (ק\"\"ג)\",חזרות,RIR,הושלם,הערות תרגיל,הערות אימון,מכונה")

        let bare = SetsCSV.text(workouts: [source], exercises: [press], calendar: utc, header: nil, lineEnding: .lf)
        #expect(bare.split(separator: "\n").count == 1)
        #expect(bare.hasPrefix("2026-05-28T20:26:40,"))
    }

    @Test func dataStartsWithAByteOrderMarkUnlessToldNotTo() {
        let source = workout(notes: "אימון", sets: [set(1, order: 0)])
        let text = SetsCSV.text(workouts: [source], exercises: [press], calendar: utc)
        let marked = SetsCSV.data(workouts: [source], exercises: [press], calendar: utc)
        let plain = SetsCSV.data(workouts: [source], exercises: [press], calendar: utc, includeByteOrderMark: false)
        #expect(Array(marked.prefix(3)) == [0xEF, 0xBB, 0xBF])
        #expect(Array(marked.dropFirst(3)) == Array(text.utf8))
        #expect(Array(plain) == Array(text.utf8))
        #expect(String(data: plain, encoding: .utf8)?.contains("אימון") == true)
    }

    @Test func outputIsTheSameWhateverTheOrderOfTheInput() {
        let document = BackupFixtures.largeDocument(workoutCount: 30)
        var random = SyntheticRandom(seed: 41)
        let shuffled = document.contents.shuffled(using: &random)
        let first = SetsCSV.data(workouts: document.workouts, exercises: document.exercises, calendar: utc)
        let second = SetsCSV.data(workouts: shuffled.workouts, exercises: shuffled.exercises, calendar: utc)
        #expect(first == second)
    }

    @Test func exportAfterABackupRoundTripIsIdentical() throws {
        let document = BackupFixtures.largeDocument(workoutCount: 30)
        let restored = try BackupCoder.decode(try BackupCoder.encode(document))
        let before = SetsCSV.data(workouts: document.workouts, exercises: document.exercises, calendar: utc)
        let after = SetsCSV.data(workouts: restored.workouts, exercises: restored.exercises, calendar: utc)
        #expect(before == after)
    }
}
