import Foundation
import Testing
@testable import LiftCore

/// What `docs/SPEC.md` says about the seed, transcribed by hand and independently of the production
/// tables. `SeedSpecDocumentTests` additionally compares the seed with the spec file itself.
enum SeedSpec {
    /// One exercise as the tests expect it.
    struct Row: Sendable, CustomTestStringConvertible {
        let number: Int
        let name: String
        let repMin: Int
        let repMax: Int
        let stepKg: Double
        let restSeconds: Int
        let loadType: LoadType
        let muscleGroup: MuscleGroup
        let equipment: Equipment

        var testDescription: String { name }

        /// The identifier the exercise must keep forever.
        var uuidString: String {
            "4E585453-4554-4001-8000-0000000000" + (number < 10 ? "0\(number)" : "\(number)")
        }

        init(
            _ number: Int, _ name: String, _ repMin: Int, _ repMax: Int, _ stepKg: Double,
            _ restSeconds: Int, _ loadType: LoadType, _ muscleGroup: MuscleGroup, _ equipment: Equipment
        ) {
            self.number = number
            self.name = name
            self.repMin = repMin
            self.repMax = repMax
            self.stepKg = stepKg
            self.restSeconds = restSeconds
            self.loadType = loadType
            self.muscleGroup = muscleGroup
            self.equipment = equipment
        }
    }

    /// SPEC, "Starting plan", second table: Exercise | Reps | Step, kg | Rest, sec | Load.
    /// Muscle group and equipment are the seed's assignment.
    static let table: [Row] = [
        Row(1, "Chest Press Machine", 10, 12, 2.5, 150, .total, .chest, .machine),
        Row(2, "Incline Chest Press Machine", 12, 15, 2.5, 150, .total, .chest, .machine),
        Row(3, "Wide Grip Lat Pulldown", 10, 12, 5, 150, .total, .back, .cable),
        Row(4, "Neutral Grip Lat Pulldown", 12, 15, 5, 150, .total, .back, .cable),
        Row(5, "Seated Cable Row", 12, 15, 5, 150, .total, .back, .cable),
        Row(6, "One-Arm DB Row", 10, 12, 2, 120, .perHand, .back, .dumbbell),
        Row(7, "Shoulder Press Machine", 10, 12, 2.5, 120, .total, .shoulders, .machine),
        Row(8, "Seated DB Shoulder Press", 10, 15, 2, 120, .perHand, .shoulders, .dumbbell),
        Row(9, "Standing Lateral Raises", 15, 18, 1, 90, .perHand, .sideDelts, .dumbbell),
        Row(10, "DB Biceps Curl", 12, 15, 2, 90, .perHand, .biceps, .dumbbell),
        Row(11, "Hammer Curl", 10, 12, 2, 90, .perHand, .biceps, .dumbbell),
        Row(12, "Triceps Pushdown (bar)", 10, 15, 2.5, 90, .total, .triceps, .cable),
        Row(13, "Triceps Rope Pushdown", 10, 12, 2.5, 90, .total, .triceps, .cable),
        Row(14, "Leg Press", 12, 15, 5, 180, .total, .quads, .machine),
        Row(15, "45\u{00B0} Incline Leg Press", 12, 15, 5, 180, .platesOnly, .quads, .machine),
        Row(16, "Goblet Squat", 10, 15, 2, 120, .total, .quads, .dumbbell),
        Row(17, "Seated Leg Curl", 10, 12, 2.5, 120, .total, .hamstrings, .machine),
        Row(18, "Leg Extension", 12, 15, 2.5, 90, .total, .quads, .machine),
        Row(19, "Standing Calf Raises", 15, 18, 4, 90, .total, .calves, .machine),
        Row(20, "Total Abdominal", 10, 15, 5, 90, .total, .abs, .machine),
    ]

    /// SPEC, "Alternatives for swapping": names and muscle groups are the spec's. The other values
    /// are the choices recorded in `docs/DECISIONS.md` (D-094 to D-120).
    static let alternatives: [Row] = [
        Row(21, "DB Bench Press", 10, 12, 2, 150, .perHand, .chest, .dumbbell),
        Row(22, "Incline DB Press", 12, 15, 2, 150, .perHand, .chest, .dumbbell),
        Row(23, "Assisted Pull-up", 10, 12, 5, 150, .assistance, .back, .machine),
        Row(24, "Chest-Supported DB Row", 10, 12, 2, 120, .perHand, .back, .dumbbell),
        Row(25, "Seated Lateral Raises", 15, 18, 1, 90, .perHand, .sideDelts, .dumbbell),
        Row(26, "Cable Lateral Raises", 15, 18, 2.5, 90, .perHand, .sideDelts, .cable),
        Row(27, "Seated Curl", 12, 15, 2, 90, .perHand, .biceps, .dumbbell),
        Row(28, "Cable Curl", 12, 15, 2.5, 90, .total, .biceps, .cable),
        Row(29, "Overhead DB Extension", 10, 15, 2, 90, .total, .triceps, .dumbbell),
        Row(30, "Hack Squat", 12, 15, 5, 180, .platesOnly, .quads, .machine),
        Row(31, "Single-Leg Extension", 12, 15, 2.5, 90, .perLeg, .quads, .machine),
        Row(32, "Lying Leg Curl", 10, 12, 2.5, 120, .total, .hamstrings, .machine),
        Row(33, "Seated Calf Raises", 15, 18, 4, 90, .total, .calves, .machine),
        Row(34, "Calf Raises on the leg press", 15, 18, 5, 90, .total, .calves, .machine),
        Row(35, "Cable Crunch", 10, 15, 2.5, 90, .total, .abs, .cable),
        Row(36, "Reverse Crunch", 10, 15, 1, 90, .total, .abs, .bodyweight),
    ]

    static let all: [Row] = table + alternatives

    /// SPEC, "Alternatives for swapping", as written: muscle group and the names offered for it.
    static let alternativesByGroup: [(group: MuscleGroup, names: [String])] = [
        (.chest, ["DB Bench Press", "Incline DB Press"]),
        (.back, ["Assisted Pull-up", "Chest-Supported DB Row"]),
        (.sideDelts, ["Seated Lateral Raises", "Cable Lateral Raises"]),
        (.biceps, ["Seated Curl", "Cable Curl"]),
        (.triceps, ["Overhead DB Extension"]),
        (.quads, ["Hack Squat", "Single-Leg Extension"]),
        (.hamstrings, ["Lying Leg Curl"]),
        (.calves, ["Seated Calf Raises", "Calf Raises on the leg press"]),
        (.abs, ["Cable Crunch", "Reverse Crunch"]),
    ]

    /// The seeded library keyed by name.
    static func libraryByName(updatedAt: Date = Fixed.now) -> [String: ExerciseRecord] {
        Dictionary(
            SeedData.exerciseLibrary(updatedAt: updatedAt).map { ($0.name, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }
}

@Suite("Seed: exercise library")
struct SeedExerciseLibraryTests {
    let library = SeedData.exerciseLibrary(updatedAt: Fixed.now)

    // MARK: Size and content

    @Test("the library holds the 20 table exercises and the 16 alternatives, nothing else")
    func count() {
        #expect(library.count == 36)
        #expect(SeedSpec.table.count == 20)
        #expect(SeedSpec.alternatives.count == 16)
        #expect(SeedData.planTableExerciseIDs.count == 20)
        #expect(SeedData.alternativeExerciseIDs.count == 16)
    }

    @Test("names are exactly the spec's names, table first, then alternatives, in spec order")
    func namesInOrder() {
        #expect(library.map(\.name) == SeedSpec.all.map(\.name))
        #expect(SeedData.exerciseNames == SeedSpec.all.map(\.name))
    }

    @Test("names are unique, also when letter case is ignored")
    func namesUnique() {
        #expect(Set(library.map(\.name)).count == library.count)
        #expect(Set(library.map { $0.name.lowercased() }).count == library.count)
    }

    @Test("names have no stray white space")
    func namesTrimmed() {
        for exercise in library {
            #expect(exercise.name == exercise.name.trimmingCharacters(in: .whitespacesAndNewlines))
            #expect(!exercise.name.contains("  "))
            #expect(!exercise.name.isEmpty)
        }
    }

    @Test("the 45\u{00B0} leg press is spelled with the degree sign U+00B0")
    func degreeSign() {
        let name = library[14].name
        #expect(name == "45\u{00B0} Incline Leg Press")
        #expect(name.unicodeScalars.contains("\u{00B0}"))
    }

    // MARK: Value by value

    @Test("table exercise matches the spec row", arguments: SeedSpec.table)
    func tableRow(_ row: SeedSpec.Row) throws {
        let exercise = try #require(SeedSpec.libraryByName()[row.name])
        #expect(exercise.repMin == row.repMin)
        #expect(exercise.repMax == row.repMax)
        #expect(exercise.stepKg == row.stepKg)
        #expect(exercise.restSeconds == row.restSeconds)
        #expect(exercise.loadType == row.loadType)
        #expect(exercise.muscleGroup == row.muscleGroup)
        #expect(exercise.equipment == row.equipment)
        #expect(exercise.id == UUID(uuidString: row.uuidString))
        #expect(exercise.isFloorExercise == false)
    }

    @Test("alternative matches the recorded choice", arguments: SeedSpec.alternatives)
    func alternativeRow(_ row: SeedSpec.Row) throws {
        let exercise = try #require(SeedSpec.libraryByName()[row.name])
        #expect(exercise.repMin == row.repMin)
        #expect(exercise.repMax == row.repMax)
        #expect(exercise.stepKg == row.stepKg)
        #expect(exercise.restSeconds == row.restSeconds)
        #expect(exercise.loadType == row.loadType)
        #expect(exercise.muscleGroup == row.muscleGroup)
        #expect(exercise.equipment == row.equipment)
        #expect(exercise.id == UUID(uuidString: row.uuidString))
        #expect(exercise.isFloorExercise == (row.name == "Reverse Crunch"))
    }

    @Test("every record equals the expected record field by field")
    func wholeRecords() {
        let expected = SeedSpec.all.map { row in
            ExerciseRecord(
                id: UUID(uuidString: row.uuidString)!,
                name: row.name,
                muscleGroup: row.muscleGroup,
                equipment: row.equipment,
                loadType: row.loadType,
                repMin: row.repMin,
                repMax: row.repMax,
                stepKg: row.stepKg,
                restSeconds: row.restSeconds,
                isFloorExercise: row.name == "Reverse Crunch",
                isArchived: false,
                isCustom: false,
                neverSuggest: false,
                machineSetting: nil,
                formNotes: nil,
                videoURL: nil,
                updatedAt: Fixed.now
            )
        }
        #expect(library == expected)
    }

    @Test("the alternatives sit in the muscle groups the spec lists them under")
    func alternativesByGroup() {
        let byName = SeedSpec.libraryByName()
        var listed: [String] = []
        for (group, names) in SeedSpec.alternativesByGroup {
            for name in names {
                #expect(byName[name]?.muscleGroup == group, "\(name)")
                listed.append(name)
            }
        }
        #expect(listed == SeedSpec.alternatives.map(\.name))
        #expect(listed.count == 16)
    }

    @Test("each alternative has a table exercise of the same muscle group to be swapped for")
    func alternativesHaveCounterpart() {
        let tableGroups = Set(library.prefix(20).map(\.muscleGroup))
        for alternative in library.suffix(16) {
            #expect(tableGroups.contains(alternative.muscleGroup), "\(alternative.name)")
        }
    }

    // MARK: Flags

    @Test("Reverse Crunch is the only floor exercise")
    func onlyOneFloorExercise() {
        let floor = library.filter(\.isFloorExercise)
        #expect(floor.map(\.name) == ["Reverse Crunch"])
        #expect(floor.first?.id == SeedData.ExerciseID.reverseCrunch)
    }

    @Test("no seeded exercise is custom, archived or excluded from suggestions")
    func flags() {
        for exercise in library {
            #expect(exercise.isCustom == false, "\(exercise.name)")
            #expect(exercise.isArchived == false, "\(exercise.name)")
            #expect(exercise.neverSuggest == false, "\(exercise.name)")
        }
    }

    @Test("nothing is invented: no machine setting, form notes or video link")
    func noInventedText() {
        for exercise in library {
            #expect(exercise.machineSetting == nil, "\(exercise.name)")
            #expect(exercise.formNotes == nil, "\(exercise.name)")
            #expect(exercise.videoURL == nil, "\(exercise.name)")
        }
    }

    @Test("no deadlifts and no hip abduction or adduction machines")
    func forbiddenNamesAbsent() {
        for exercise in library {
            let name = exercise.name.lowercased()
            #expect(!name.contains("deadlift"), "\(exercise.name)")
            #expect(!name.contains("dead lift"), "\(exercise.name)")
            #expect(!name.contains("abduct"), "\(exercise.name)")
            #expect(!name.contains("adduct"), "\(exercise.name)")
            #expect(!name.contains("hip"), "\(exercise.name)")
            #expect(!SeedData.isNeverSuggested(name: exercise.name), "\(exercise.name)")
        }
    }

    // MARK: Load types

    @Test("Assisted Pull-up is the only assistance exercise")
    func assistance() {
        let assisted = library.filter { $0.loadType == .assistance }
        #expect(assisted.map(\.name) == ["Assisted Pull-up"])
        #expect(assisted.first?.loadType.lessWeightIsProgress == true)
        #expect(assisted.first?.muscleGroup == .back)
        #expect(assisted.first?.equipment == .machine)
    }

    @Test("load types are distributed as the spec table and the recorded choices say")
    func loadTypeDistribution() {
        func names(_ loadType: LoadType) -> [String] {
            library.filter { $0.loadType == loadType }.map(\.name)
        }
        #expect(names(.platesOnly) == ["45\u{00B0} Incline Leg Press", "Hack Squat"])
        #expect(names(.perLeg) == ["Single-Leg Extension"])
        #expect(names(.perHand) == [
            "One-Arm DB Row", "Seated DB Shoulder Press", "Standing Lateral Raises", "DB Biceps Curl",
            "Hammer Curl", "DB Bench Press", "Incline DB Press", "Chest-Supported DB Row",
            "Seated Lateral Raises", "Cable Lateral Raises", "Seated Curl",
        ])
        #expect(names(.total).count == 36 - 2 - 1 - 11 - 1)
    }

    @Test("Goblet Squat is a dumbbell exercise for quads logged as total load")
    func gobletSquat() throws {
        let goblet = try #require(SeedData.exercise(id: SeedData.ExerciseID.gobletSquat, updatedAt: Fixed.now))
        #expect(goblet.name == "Goblet Squat")
        #expect(goblet.muscleGroup == .quads)
        #expect(goblet.equipment == .dumbbell)
        #expect(goblet.loadType == .total)
    }

    @Test("the regular and the 45\u{00B0} leg press are separate exercises")
    func legPressesStaySeparate() throws {
        let byName = SeedSpec.libraryByName()
        let regular = try #require(byName["Leg Press"])
        let incline = try #require(byName["45\u{00B0} Incline Leg Press"])
        #expect(regular.id != incline.id)
        #expect(regular.loadType == .total)
        #expect(incline.loadType == .platesOnly)
        #expect(regular.id == SeedData.ExerciseID.legPress)
        #expect(incline.id == SeedData.ExerciseID.inclineLegPress45)
    }

    // MARK: Sanity of the numbers

    @Test("rep ranges, steps and rest times are plausible")
    func numbersArePlausible() {
        for exercise in library {
            #expect(exercise.repMin >= 1, "\(exercise.name)")
            #expect(exercise.repMin < exercise.repMax, "\(exercise.name)")
            #expect(exercise.repMax <= 18, "\(exercise.name)")
            #expect(exercise.stepKg > 0, "\(exercise.name)")
            #expect(exercise.stepKg <= 5, "\(exercise.name)")
            #expect([90, 120, 150, 180].contains(exercise.restSeconds), "\(exercise.name)")
        }
    }

    @Test("muscle groups and equipment use only known cases")
    func classification() {
        for exercise in library {
            #expect(exercise.muscleGroup != .other, "\(exercise.name)")
            #expect(exercise.equipment != .other, "\(exercise.name)")
        }
        #expect(Set(library.map(\.muscleGroup)) == [
            .chest, .back, .shoulders, .sideDelts, .biceps, .triceps, .quads, .hamstrings, .calves, .abs,
        ])
        #expect(Set(library.map(\.equipment)) == [.machine, .cable, .dumbbell, .bodyweight])
    }

    // MARK: Identifiers

    @Test("identifiers are unique")
    func identifiersUnique() {
        #expect(Set(library.map(\.id)).count == 36)
        #expect(Set(SeedData.exerciseIDs).count == 36)
    }

    @Test("identifiers are the hard-coded ones, in order")
    func identifiersGolden() {
        let golden = (1...36).map { number in
            UUID(uuidString: "4E585453-4554-4001-8000-0000000000" + (number < 10 ? "0\(number)" : "\(number)"))!
        }
        #expect(library.map(\.id) == golden)
        #expect(SeedData.exerciseIDs == golden)
        // Two spelled out in full, so that the scheme itself cannot drift unnoticed.
        #expect(library[0].id.uuidString == "4E585453-4554-4001-8000-000000000001")
        #expect(library[35].id.uuidString == "4E585453-4554-4001-8000-000000000036")
    }

    @Test("identifiers are well-formed version 4 UUIDs")
    func identifiersWellFormed() {
        for id in SeedData.exerciseIDs {
            let bytes = id.uuid
            #expect(bytes.6 >> 4 == 4, "version nibble of \(id)")
            #expect(bytes.8 >> 6 == 0b10, "variant bits of \(id)")
        }
    }

    @Test("identifiers are the same on every call, whatever the date")
    func identifiersStable() {
        let later = SeedData.exerciseLibrary(updatedAt: Fixed.time(86_400))
        #expect(later.map(\.id) == library.map(\.id))
        #expect(later.map(\.name) == library.map(\.name))
    }

    @Test("each named identifier constant belongs to the exercise it is named after")
    func namedConstants() {
        typealias ID = SeedData.ExerciseID
        let expected: [(UUID, String)] = [
            (ID.chestPressMachine, "Chest Press Machine"),
            (ID.inclineChestPressMachine, "Incline Chest Press Machine"),
            (ID.wideGripLatPulldown, "Wide Grip Lat Pulldown"),
            (ID.neutralGripLatPulldown, "Neutral Grip Lat Pulldown"),
            (ID.seatedCableRow, "Seated Cable Row"),
            (ID.oneArmDBRow, "One-Arm DB Row"),
            (ID.shoulderPressMachine, "Shoulder Press Machine"),
            (ID.seatedDBShoulderPress, "Seated DB Shoulder Press"),
            (ID.standingLateralRaises, "Standing Lateral Raises"),
            (ID.dbBicepsCurl, "DB Biceps Curl"),
            (ID.hammerCurl, "Hammer Curl"),
            (ID.tricepsPushdownBar, "Triceps Pushdown (bar)"),
            (ID.tricepsRopePushdown, "Triceps Rope Pushdown"),
            (ID.legPress, "Leg Press"),
            (ID.inclineLegPress45, "45\u{00B0} Incline Leg Press"),
            (ID.gobletSquat, "Goblet Squat"),
            (ID.seatedLegCurl, "Seated Leg Curl"),
            (ID.legExtension, "Leg Extension"),
            (ID.standingCalfRaises, "Standing Calf Raises"),
            (ID.totalAbdominal, "Total Abdominal"),
            (ID.dbBenchPress, "DB Bench Press"),
            (ID.inclineDBPress, "Incline DB Press"),
            (ID.assistedPullUp, "Assisted Pull-up"),
            (ID.chestSupportedDBRow, "Chest-Supported DB Row"),
            (ID.seatedLateralRaises, "Seated Lateral Raises"),
            (ID.cableLateralRaises, "Cable Lateral Raises"),
            (ID.seatedCurl, "Seated Curl"),
            (ID.cableCurl, "Cable Curl"),
            (ID.overheadDBExtension, "Overhead DB Extension"),
            (ID.hackSquat, "Hack Squat"),
            (ID.singleLegExtension, "Single-Leg Extension"),
            (ID.lyingLegCurl, "Lying Leg Curl"),
            (ID.seatedCalfRaises, "Seated Calf Raises"),
            (ID.calfRaisesOnLegPress, "Calf Raises on the leg press"),
            (ID.cableCrunch, "Cable Crunch"),
            (ID.reverseCrunch, "Reverse Crunch"),
        ]
        #expect(expected.count == 36)
        #expect(expected.map(\.0) == library.map(\.id))
        #expect(expected.map(\.1) == library.map(\.name))
    }

    @Test("the table and alternative identifier lists split the library in two")
    func identifierLists() {
        #expect(SeedData.planTableExerciseIDs == Array(SeedData.exerciseIDs.prefix(20)))
        #expect(SeedData.alternativeExerciseIDs == Array(SeedData.exerciseIDs.suffix(16)))
        #expect(Set(SeedData.planTableExerciseIDs).isDisjoint(with: SeedData.alternativeExerciseIDs))
    }

    // MARK: updatedAt and re-seeding

    @Test("every record carries the given updatedAt")
    func updatedAtIsTheParameter() {
        let date = Fixed.time(-12_345)
        for exercise in SeedData.exerciseLibrary(updatedAt: date) {
            #expect(exercise.updatedAt == date)
        }
    }

    @Test("seeding twice gives equal records, so an upsert by id changes nothing")
    func seedingTwiceIsIdempotent() {
        #expect(SeedData.exerciseLibrary(updatedAt: Fixed.now) == library)
    }

    @Test("exercisesMissing returns only what a store lacks")
    func exercisesMissing() {
        #expect(SeedData.exercisesMissing(from: [], updatedAt: Fixed.now) == library)
        #expect(SeedData.exercisesMissing(from: Set(SeedData.exerciseIDs), updatedAt: Fixed.now).isEmpty)

        let present = Set(SeedData.exerciseIDs.dropLast(2) + [Fixed.uuid(7)])
        let missing = SeedData.exercisesMissing(from: present, updatedAt: Fixed.time(5))
        #expect(missing.map(\.name) == ["Cable Crunch", "Reverse Crunch"])
        #expect(missing.allSatisfy { $0.updatedAt == Fixed.time(5) })
    }

    @Test("the library survives a JSON round trip unchanged")
    func jsonRoundTrip() throws {
        #expect(try TestJSON.roundTrip(library) == library)
    }
}
