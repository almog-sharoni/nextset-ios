import Foundation
import Testing
@testable import LiftCore

/// Reads `docs/SPEC.md` from the repository and pulls out the tables the seed is built from, so that
/// the seed is compared with the spec file itself and not only with a transcription of it.
///
/// The file is found relative to this source file. Where the sources are not on disk next to the
/// test binary (a device or simulator run), the tests of this file are skipped.
enum SeedSpecDocument {
    static let url: URL = {
        var url = URL(fileURLWithPath: #filePath)
        // …/Packages/LiftCore/Tests/LiftCoreTests/<this file> → repository root
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("docs").appendingPathComponent("SPEC.md")
    }()

    static let text: String? = try? String(contentsOf: url, encoding: .utf8)

    static var isAvailable: Bool { text != nil }

    static var lines: [String] { (text ?? "").components(separatedBy: "\n") }

    /// The cells of a Markdown table row, trimmed.
    static func cells(_ line: String) -> [String] {
        line.split(separator: "|", omittingEmptySubsequences: false)
            .dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// The body rows of the table whose header row is exactly `header`.
    static func tableRows(header: [String]) -> [[String]] {
        guard let start = lines.firstIndex(where: { cells($0) == header }) else { return [] }
        var rows: [[String]] = []
        // Skip the header and the |---| separator.
        for line in lines.dropFirst(start + 2) {
            guard line.hasPrefix("|") else { break }
            rows.append(cells(line))
        }
        return rows
    }

    struct ExerciseRow: Equatable {
        var name: String
        var repMin: Int
        var repMax: Int
        var stepKg: Double
        var restSeconds: Int
        var loadType: LoadType
    }

    /// The spec's exercise table. A row that cannot be read is returned as `nil`.
    static var exerciseTable: [ExerciseRow?] {
        tableRows(header: ["Exercise", "Reps", "Step, kg", "Rest, sec", "Load"]).map { row in
            let reps = row[1].split(separator: "\u{2013}").compactMap { Int($0) }
            let loads: [String: LoadType] = [
                "Total": .total, "Per hand": .perHand, "Per leg": .perLeg,
                "Plates only": .platesOnly, "Assistance": .assistance,
            ]
            guard row.count == 5, reps.count == 2, let step = Double(row[2]), let rest = Int(row[3]),
                  let load = loads[row[4]] else { return nil }
            return ExerciseRow(
                name: row[0], repMin: reps[0], repMax: reps[1], stepKg: step, restSeconds: rest, loadType: load
            )
        }
    }

    struct PlanRow {
        var workout: String
        var dayName: String
        var items: [(name: String, sets: Int)]
    }

    /// The spec's plan table. "Chest Press 3" becomes ("Chest Press", 3).
    static var planTable: [PlanRow] {
        tableRows(header: ["Workout", "Day", "Exercises and sets"]).map { row in
            let items: [(name: String, sets: Int)] = row[2].components(separatedBy: ", ").map { entry in
                guard let space = entry.lastIndex(of: " "), let sets = Int(entry[entry.index(after: space)...]) else {
                    return (entry, -1)
                }
                return (String(entry[..<space]), sets)
            }
            return PlanRow(workout: row[0], dayName: row[1], items: items)
        }
    }

    /// The bullets under "### Alternatives for swapping": group label and names, with a trailing
    /// remark in parentheses removed ("Reverse Crunch (lying on the floor)" → "Reverse Crunch").
    static var alternatives: [(group: String, names: [String])] {
        guard let start = lines.firstIndex(of: "### Alternatives for swapping") else { return [] }
        var result: [(group: String, names: [String])] = []
        for line in lines.dropFirst(start + 1) {
            guard line.hasPrefix("- ") else { break }
            let parts = line.dropFirst(2).components(separatedBy: ": ")
            guard parts.count == 2 else { continue }
            let names = parts[1].components(separatedBy: ", ").map { name -> String in
                guard name.hasSuffix(")"), let open = name.range(of: " (", options: .backwards) else { return name }
                return String(name[..<open.lowerBound])
            }
            result.append((parts[0], names))
        }
        return result
    }

    /// Workout name → colour, from the "Design" line "Upper A red #C8202F, Lower A blue #1550C0, …".
    static var colours: [String: String] {
        guard let line = lines.first(where: { $0.contains("weight-plate colour") }),
              let colon = line.firstIndex(of: ":") else { return [:] }
        var result: [String: String] = [:]
        let entries = line[line.index(after: colon)...].components(separatedBy: ",")
        for entry in entries {
            // "Upper A red #C8202F" (the last entry ends with a full stop).
            let words = entry.trimmingCharacters(in: CharacterSet(charactersIn: " .")).components(separatedBy: " ")
            guard words.count == 4, words[3].hasPrefix("#") else { continue }
            result[words[0] + " " + words[1]] = words[3]
        }
        return result
    }

    static let weekdayNumbers = [
        "Sunday": 1, "Monday": 2, "Tuesday": 3, "Wednesday": 4, "Thursday": 5, "Friday": 6, "Saturday": 7,
    ]

    static let groupLabels: [String: MuscleGroup] = [
        "Chest": .chest, "Back": .back, "Side delts": .sideDelts, "Biceps": .biceps, "Triceps": .triceps,
        "Quads": .quads, "Hamstrings": .hamstrings, "Calves": .calves, "Abs": .abs,
    ]
}

@Suite("Seed: compared with docs/SPEC.md", .enabled(if: SeedSpecDocument.isAvailable, "docs/SPEC.md is not readable from here"))
struct SeedSpecDocumentTests {
    let library = SeedData.exerciseLibrary(updatedAt: Fixed.now)
    let plan = SeedData.examplePlan(updatedAt: Fixed.now)

    @Test("the spec's exercise table has 20 readable rows")
    func tableIsReadable() {
        let rows = SeedSpecDocument.exerciseTable
        #expect(rows.count == 20)
        #expect(rows.allSatisfy { $0 != nil })
    }

    @Test("the first 20 seeded exercises equal the spec's exercise table, row by row")
    func tableMatchesSeed() {
        let rows = SeedSpecDocument.exerciseTable.compactMap { $0 }
        let seeded = library.prefix(20).map {
            SeedSpecDocument.ExerciseRow(
                name: $0.name, repMin: $0.repMin, repMax: $0.repMax, stepKg: $0.stepKg,
                restSeconds: $0.restSeconds, loadType: $0.loadType
            )
        }
        #expect(rows == seeded)
    }

    @Test("the hand-written expectation equals the spec's exercise table too")
    func tableMatchesTranscription() {
        let rows = SeedSpecDocument.exerciseTable.compactMap { $0 }
        let transcribed = SeedSpec.table.map {
            SeedSpecDocument.ExerciseRow(
                name: $0.name, repMin: $0.repMin, repMax: $0.repMax, stepKg: $0.stepKg,
                restSeconds: $0.restSeconds, loadType: $0.loadType
            )
        }
        #expect(rows == transcribed)
    }

    @Test("the seeded alternatives are exactly the names under \"Alternatives for swapping\", in their groups")
    func alternativesMatchSeed() {
        let listed = SeedSpecDocument.alternatives
        #expect(listed.count == 9)
        #expect(listed.flatMap(\.names).count == 16)
        #expect(listed.flatMap(\.names) == library.suffix(16).map(\.name))

        let byName = SeedSpec.libraryByName()
        for (label, names) in listed {
            let group = SeedSpecDocument.groupLabels[label]
            #expect(group != nil, "unknown group label \(label)")
            for name in names {
                #expect(byName[name]?.muscleGroup == group, "\(name)")
            }
        }
    }

    @Test("the spec marks only Reverse Crunch as lying on the floor")
    func floorRemark() {
        let text = SeedSpecDocument.text ?? ""
        #expect(text.contains("Reverse Crunch (lying on the floor)"))
        // One remark in parentheses in the whole spec (rule 9 mentions the floor without them).
        #expect(text.components(separatedBy: "(lying on the floor)").count == 2)
    }

    @Test("the example plan equals the spec's plan table: days, weekdays, exercises and sets")
    func planMatchesSeed() {
        let rows = SeedSpecDocument.planTable
        #expect(rows.count == 4)
        #expect(rows.map(\.workout) == plan.days.map(\.name))
        #expect(rows.map { SeedSpecDocument.weekdayNumbers[$0.dayName] } == plan.days.map(\.weekday))

        for (row, day) in zip(rows, plan.days) {
            let expectedIDs = row.items.map { SeedData.exerciseID(named: $0.name) }
            #expect(!expectedIDs.contains(nil), "\(row.workout): a name of the plan table is not in the library")
            #expect(day.items.map { Optional($0.exerciseID) } == expectedIDs, "\(row.workout)")
            #expect(day.items.map(\.plannedSets) == row.items.map(\.sets), "\(row.workout)")
        }
    }

    @Test("the plan table's two short names are the ones the spec explains")
    func shortNamesAreExplained() {
        let text = SeedSpecDocument.text ?? ""
        #expect(text.contains("\"Chest Press\" in the plan table is \"Chest Press Machine\""))
        #expect(text.contains("\"Incline Chest Press\" is \"Incline Chest Press Machine\""))

        let tableNames = Set(SeedSpecDocument.exerciseTable.compactMap { $0?.name })
        let shortNames = Set(SeedSpecDocument.planTable.flatMap(\.items).map(\.name)).subtracting(tableNames)
        #expect(shortNames == Set(SeedData.exerciseNameAliases.keys))
    }

    @Test("the day colours equal the spec's \"Design\" line")
    func coloursMatchSeed() {
        let colours = SeedSpecDocument.colours
        #expect(colours.count == 4)
        for day in plan.days {
            #expect(colours[day.name] == day.colorHex, "\(day.name)")
        }
    }

    @Test("the spec still forbids deadlifts and the hip abduction and adduction machines")
    func forbiddenRule() {
        let text = SeedSpecDocument.text ?? ""
        #expect(text.contains("Never suggest deadlifts or the hip abduction and adduction machines."))
    }
}
