import Foundation

extension SeedData {
    /// The stable identifiers of the seeded exercises.
    ///
    /// These values are part of the data format: they are stored on devices and in backups. **Never
    /// change or reuse one.** A new seeded exercise gets the next free number.
    ///
    /// Scheme: `4E585453-4554-4001-8000-0000000000nn`, where `4E585453 4554` is "NXTSET" in ASCII,
    /// `4001` marks an exercise and `nn` is the exercise's number (01–20 for the spec's exercise
    /// table, 21–36 for the swap alternatives). The identifiers are well-formed version-4 UUIDs.
    public enum ExerciseID {
        // The 20 exercises of the spec's exercise table, in table order.

        /// "Chest Press Machine" ("Chest Press" in the plan table).
        public static let chestPressMachine = SeedData.uuid("4E585453-4554-4001-8000-000000000001")
        /// "Incline Chest Press Machine" ("Incline Chest Press" in the plan table).
        public static let inclineChestPressMachine = SeedData.uuid("4E585453-4554-4001-8000-000000000002")
        /// "Wide Grip Lat Pulldown".
        public static let wideGripLatPulldown = SeedData.uuid("4E585453-4554-4001-8000-000000000003")
        /// "Neutral Grip Lat Pulldown".
        public static let neutralGripLatPulldown = SeedData.uuid("4E585453-4554-4001-8000-000000000004")
        /// "Seated Cable Row".
        public static let seatedCableRow = SeedData.uuid("4E585453-4554-4001-8000-000000000005")
        /// "One-Arm DB Row".
        public static let oneArmDBRow = SeedData.uuid("4E585453-4554-4001-8000-000000000006")
        /// "Shoulder Press Machine".
        public static let shoulderPressMachine = SeedData.uuid("4E585453-4554-4001-8000-000000000007")
        /// "Seated DB Shoulder Press".
        public static let seatedDBShoulderPress = SeedData.uuid("4E585453-4554-4001-8000-000000000008")
        /// "Standing Lateral Raises".
        public static let standingLateralRaises = SeedData.uuid("4E585453-4554-4001-8000-000000000009")
        /// "DB Biceps Curl".
        public static let dbBicepsCurl = SeedData.uuid("4E585453-4554-4001-8000-000000000010")
        /// "Hammer Curl".
        public static let hammerCurl = SeedData.uuid("4E585453-4554-4001-8000-000000000011")
        /// "Triceps Pushdown (bar)".
        public static let tricepsPushdownBar = SeedData.uuid("4E585453-4554-4001-8000-000000000012")
        /// "Triceps Rope Pushdown".
        public static let tricepsRopePushdown = SeedData.uuid("4E585453-4554-4001-8000-000000000013")
        /// "Leg Press" (the regular machine; the 45° one is a separate exercise).
        public static let legPress = SeedData.uuid("4E585453-4554-4001-8000-000000000014")
        /// "45° Incline Leg Press" (plates only).
        public static let inclineLegPress45 = SeedData.uuid("4E585453-4554-4001-8000-000000000015")
        /// "Goblet Squat".
        public static let gobletSquat = SeedData.uuid("4E585453-4554-4001-8000-000000000016")
        /// "Seated Leg Curl".
        public static let seatedLegCurl = SeedData.uuid("4E585453-4554-4001-8000-000000000017")
        /// "Leg Extension".
        public static let legExtension = SeedData.uuid("4E585453-4554-4001-8000-000000000018")
        /// "Standing Calf Raises".
        public static let standingCalfRaises = SeedData.uuid("4E585453-4554-4001-8000-000000000019")
        /// "Total Abdominal".
        public static let totalAbdominal = SeedData.uuid("4E585453-4554-4001-8000-000000000020")

        // The 16 alternatives for swapping, in the order of the spec's list.

        /// "DB Bench Press" (chest alternative).
        public static let dbBenchPress = SeedData.uuid("4E585453-4554-4001-8000-000000000021")
        /// "Incline DB Press" (chest alternative).
        public static let inclineDBPress = SeedData.uuid("4E585453-4554-4001-8000-000000000022")
        /// "Assisted Pull-up" (back alternative; assistance load, less weight is progress).
        public static let assistedPullUp = SeedData.uuid("4E585453-4554-4001-8000-000000000023")
        /// "Chest-Supported DB Row" (back alternative).
        public static let chestSupportedDBRow = SeedData.uuid("4E585453-4554-4001-8000-000000000024")
        /// "Seated Lateral Raises" (side-delt alternative).
        public static let seatedLateralRaises = SeedData.uuid("4E585453-4554-4001-8000-000000000025")
        /// "Cable Lateral Raises" (side-delt alternative).
        public static let cableLateralRaises = SeedData.uuid("4E585453-4554-4001-8000-000000000026")
        /// "Seated Curl" (biceps alternative).
        public static let seatedCurl = SeedData.uuid("4E585453-4554-4001-8000-000000000027")
        /// "Cable Curl" (biceps alternative).
        public static let cableCurl = SeedData.uuid("4E585453-4554-4001-8000-000000000028")
        /// "Overhead DB Extension" (triceps alternative).
        public static let overheadDBExtension = SeedData.uuid("4E585453-4554-4001-8000-000000000029")
        /// "Hack Squat" (quads alternative).
        public static let hackSquat = SeedData.uuid("4E585453-4554-4001-8000-000000000030")
        /// "Single-Leg Extension" (quads alternative; per-leg load).
        public static let singleLegExtension = SeedData.uuid("4E585453-4554-4001-8000-000000000031")
        /// "Lying Leg Curl" (hamstrings alternative).
        public static let lyingLegCurl = SeedData.uuid("4E585453-4554-4001-8000-000000000032")
        /// "Seated Calf Raises" (calves alternative).
        public static let seatedCalfRaises = SeedData.uuid("4E585453-4554-4001-8000-000000000033")
        /// "Calf Raises on the leg press" (calves alternative).
        public static let calfRaisesOnLegPress = SeedData.uuid("4E585453-4554-4001-8000-000000000034")
        /// "Cable Crunch" (abs alternative).
        public static let cableCrunch = SeedData.uuid("4E585453-4554-4001-8000-000000000035")
        /// "Reverse Crunch" (abs alternative; the only floor exercise).
        public static let reverseCrunch = SeedData.uuid("4E585453-4554-4001-8000-000000000036")
    }
}

/// One row of the seeded exercise library.
struct SeedExerciseDefinition: Sendable {
    let id: UUID
    let name: String
    let muscleGroup: MuscleGroup
    let equipment: Equipment
    let loadType: LoadType
    let repMin: Int
    let repMax: Int
    let stepKg: Double
    let restSeconds: Int
    /// `true` only for an exercise done lying on the floor.
    let isFloorExercise: Bool
    /// `true` for the spec's "Alternatives for swapping", `false` for its exercise table.
    let isAlternative: Bool

    /// The canonical record of this row.
    func record(updatedAt: Date) -> ExerciseRecord {
        ExerciseRecord(
            id: id,
            name: name,
            muscleGroup: muscleGroup,
            equipment: equipment,
            loadType: loadType,
            repMin: repMin,
            repMax: repMax,
            stepKg: stepKg,
            restSeconds: restSeconds,
            isFloorExercise: isFloorExercise,
            isArchived: false,
            isCustom: false,
            neverSuggest: false,
            machineSetting: nil,
            formNotes: nil,
            videoURL: nil,
            updatedAt: updatedAt
        )
    }

    /// A row of the spec's exercise table.
    private static func listed(
        _ id: UUID, _ name: String, _ muscleGroup: MuscleGroup, _ equipment: Equipment,
        reps: ClosedRange<Int>, step: Double, rest: Int, load: LoadType
    ) -> SeedExerciseDefinition {
        SeedExerciseDefinition(
            id: id, name: name, muscleGroup: muscleGroup, equipment: equipment, loadType: load,
            repMin: reps.lowerBound, repMax: reps.upperBound, stepKg: step, restSeconds: rest,
            isFloorExercise: false, isAlternative: false
        )
    }

    /// A name from the spec's "Alternatives for swapping". The spec gives only the name and the
    /// muscle group; the other values are choices recorded in `docs/DECISIONS.md` (D-094 to D-120).
    private static func alternative(
        _ id: UUID, _ name: String, _ muscleGroup: MuscleGroup, _ equipment: Equipment,
        reps: ClosedRange<Int>, step: Double, rest: Int, load: LoadType, floor: Bool = false
    ) -> SeedExerciseDefinition {
        SeedExerciseDefinition(
            id: id, name: name, muscleGroup: muscleGroup, equipment: equipment, loadType: load,
            repMin: reps.lowerBound, repMax: reps.upperBound, stepKg: step, restSeconds: rest,
            isFloorExercise: floor, isAlternative: true
        )
    }

    private typealias ID = SeedData.ExerciseID

    /// The whole library: the spec's exercise table, then its swap alternatives.
    static let all: [SeedExerciseDefinition] = [
        // SPEC "Starting plan" exercise table: name, reps, step (kg), rest (s) and load are the
        // table's values. Muscle group and equipment are assigned here.
        listed(ID.chestPressMachine, "Chest Press Machine", .chest, .machine,
               reps: 10...12, step: 2.5, rest: 150, load: .total),
        listed(ID.inclineChestPressMachine, "Incline Chest Press Machine", .chest, .machine,
               reps: 12...15, step: 2.5, rest: 150, load: .total),
        listed(ID.wideGripLatPulldown, "Wide Grip Lat Pulldown", .back, .cable,
               reps: 10...12, step: 5, rest: 150, load: .total),
        listed(ID.neutralGripLatPulldown, "Neutral Grip Lat Pulldown", .back, .cable,
               reps: 12...15, step: 5, rest: 150, load: .total),
        listed(ID.seatedCableRow, "Seated Cable Row", .back, .cable,
               reps: 12...15, step: 5, rest: 150, load: .total),
        listed(ID.oneArmDBRow, "One-Arm DB Row", .back, .dumbbell,
               reps: 10...12, step: 2, rest: 120, load: .perHand),
        listed(ID.shoulderPressMachine, "Shoulder Press Machine", .shoulders, .machine,
               reps: 10...12, step: 2.5, rest: 120, load: .total),
        listed(ID.seatedDBShoulderPress, "Seated DB Shoulder Press", .shoulders, .dumbbell,
               reps: 10...15, step: 2, rest: 120, load: .perHand),
        listed(ID.standingLateralRaises, "Standing Lateral Raises", .sideDelts, .dumbbell,
               reps: 15...18, step: 1, rest: 90, load: .perHand),
        listed(ID.dbBicepsCurl, "DB Biceps Curl", .biceps, .dumbbell,
               reps: 12...15, step: 2, rest: 90, load: .perHand),
        listed(ID.hammerCurl, "Hammer Curl", .biceps, .dumbbell,
               reps: 10...12, step: 2, rest: 90, load: .perHand),
        listed(ID.tricepsPushdownBar, "Triceps Pushdown (bar)", .triceps, .cable,
               reps: 10...15, step: 2.5, rest: 90, load: .total),
        listed(ID.tricepsRopePushdown, "Triceps Rope Pushdown", .triceps, .cable,
               reps: 10...12, step: 2.5, rest: 90, load: .total),
        listed(ID.legPress, "Leg Press", .quads, .machine,
               reps: 12...15, step: 5, rest: 180, load: .total),
        listed(ID.inclineLegPress45, "45° Incline Leg Press", .quads, .machine,
               reps: 12...15, step: 5, rest: 180, load: .platesOnly),
        listed(ID.gobletSquat, "Goblet Squat", .quads, .dumbbell,
               reps: 10...15, step: 2, rest: 120, load: .total),
        listed(ID.seatedLegCurl, "Seated Leg Curl", .hamstrings, .machine,
               reps: 10...12, step: 2.5, rest: 120, load: .total),
        listed(ID.legExtension, "Leg Extension", .quads, .machine,
               reps: 12...15, step: 2.5, rest: 90, load: .total),
        listed(ID.standingCalfRaises, "Standing Calf Raises", .calves, .machine,
               reps: 15...18, step: 4, rest: 90, load: .total),
        listed(ID.totalAbdominal, "Total Abdominal", .abs, .machine,
               reps: 10...15, step: 5, rest: 90, load: .total),

        // SPEC "Alternatives for swapping". Each mirrors a listed exercise of its muscle group
        // (named in the comment); see docs/DECISIONS.md (D-094 to D-120) for every value.
        // Chest
        alternative(ID.dbBenchPress, "DB Bench Press", .chest, .dumbbell,
                    reps: 10...12, step: 2, rest: 150, load: .perHand),  // Chest Press Machine
        alternative(ID.inclineDBPress, "Incline DB Press", .chest, .dumbbell,
                    reps: 12...15, step: 2, rest: 150, load: .perHand),  // Incline Chest Press Machine
        // Back
        alternative(ID.assistedPullUp, "Assisted Pull-up", .back, .machine,
                    reps: 10...12, step: 5, rest: 150, load: .assistance),  // Wide Grip Lat Pulldown
        alternative(ID.chestSupportedDBRow, "Chest-Supported DB Row", .back, .dumbbell,
                    reps: 10...12, step: 2, rest: 120, load: .perHand),  // One-Arm DB Row
        // Side delts
        alternative(ID.seatedLateralRaises, "Seated Lateral Raises", .sideDelts, .dumbbell,
                    reps: 15...18, step: 1, rest: 90, load: .perHand),  // Standing Lateral Raises
        alternative(ID.cableLateralRaises, "Cable Lateral Raises", .sideDelts, .cable,
                    reps: 15...18, step: 2.5, rest: 90, load: .perHand),  // Standing Lateral Raises
        // Biceps
        alternative(ID.seatedCurl, "Seated Curl", .biceps, .dumbbell,
                    reps: 12...15, step: 2, rest: 90, load: .perHand),  // DB Biceps Curl
        alternative(ID.cableCurl, "Cable Curl", .biceps, .cable,
                    reps: 12...15, step: 2.5, rest: 90, load: .total),  // DB Biceps Curl
        // Triceps
        alternative(ID.overheadDBExtension, "Overhead DB Extension", .triceps, .dumbbell,
                    reps: 10...15, step: 2, rest: 90, load: .total),  // Triceps Pushdown (bar)
        // Quads
        alternative(ID.hackSquat, "Hack Squat", .quads, .machine,
                    reps: 12...15, step: 5, rest: 180, load: .platesOnly),  // 45° Incline Leg Press
        alternative(ID.singleLegExtension, "Single-Leg Extension", .quads, .machine,
                    reps: 12...15, step: 2.5, rest: 90, load: .perLeg),  // Leg Extension
        // Hamstrings
        alternative(ID.lyingLegCurl, "Lying Leg Curl", .hamstrings, .machine,
                    reps: 10...12, step: 2.5, rest: 120, load: .total),  // Seated Leg Curl
        // Calves
        alternative(ID.seatedCalfRaises, "Seated Calf Raises", .calves, .machine,
                    reps: 15...18, step: 4, rest: 90, load: .total),  // Standing Calf Raises
        alternative(ID.calfRaisesOnLegPress, "Calf Raises on the leg press", .calves, .machine,
                    reps: 15...18, step: 5, rest: 90, load: .total),  // Standing Calf Raises + Leg Press
        // Abs
        alternative(ID.cableCrunch, "Cable Crunch", .abs, .cable,
                    reps: 10...15, step: 2.5, rest: 90, load: .total),  // Total Abdominal
        alternative(ID.reverseCrunch, "Reverse Crunch", .abs, .bodyweight,
                    reps: 10...15, step: 1, rest: 90, load: .total, floor: true),  // Total Abdominal
    ]

    /// The library by identifier.
    static let byID: [UUID: SeedExerciseDefinition] =
        Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    /// Identifiers by normalized name, including the spec's two short names.
    static let idByNormalizedName: [String: UUID] = {
        var result: [String: UUID] = [:]
        for definition in all {
            result[SeedData.normalizedName(definition.name)] = definition.id
        }
        for (alias, name) in SeedData.exerciseNameAliases {
            if let id = result[SeedData.normalizedName(name)] {
                result[SeedData.normalizedName(alias)] = id
            }
        }
        return result
    }()
}
