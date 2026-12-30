import Foundation
import LiftCore

/// What one exercise works: the muscles it is for, and the ones that help.
///
/// **The one muscle table of the package.** The exercise figures (MotionKit) and the body map badges (BodyMapKit) both
/// read it, so they cannot disagree. Change an exercise's muscles here and nowhere else.
public struct MuscleUse: Sendable, Hashable {
    public let main: [Muscle]
    public let helping: [Muscle]

    public init(main: [Muscle], helping: [Muscle] = []) {
        self.main = main
        self.helping = helping
    }

    /// A seeded exercise from the table; anything else (a custom exercise) by its group.
    public static func of(exerciseID: UUID?, group: MuscleGroup) -> MuscleUse {
        exerciseID.flatMap { seed[$0] } ?? byGroup(group)
    }

    /// The fallback. "Back" is lats and middle back only: a row or a pulldown does not train the lower back directly.
    public static func byGroup(_ group: MuscleGroup) -> MuscleUse {
        switch group {
        case .chest: .init(main: [.chest])
        case .back: .init(main: [.lats, .midBack])
        case .shoulders: .init(main: [.frontDelts])
        case .sideDelts: .init(main: [.sideDelts])
        case .rearDelts: .init(main: [.rearDelts])
        case .biceps: .init(main: [.biceps])
        case .triceps: .init(main: [.triceps])
        case .forearms: .init(main: [.forearms])
        case .quads: .init(main: [.quads])
        case .hamstrings: .init(main: [.hamstrings])
        case .glutes: .init(main: [.glutes])
        case .calves: .init(main: [.calves])
        case .abs: .init(main: [.abs])
        case .other: .init(main: [])
        }
    }

    // MARK: - The table

    private static let press = MuscleUse(main: [.chest], helping: [.frontDelts, .triceps])
    private static let pulldown = MuscleUse(main: [.lats], helping: [.midBack, .biceps, .rearDelts])
    private static let row = MuscleUse(main: [.lats, .midBack], helping: [.biceps, .rearDelts])
    private static let shoulderPress = MuscleUse(main: [.frontDelts], helping: [.sideDelts, .triceps])
    private static let lateralRaise = MuscleUse(main: [.sideDelts])
    private static let curl = MuscleUse(main: [.biceps], helping: [.forearms])
    /// The hands only hold the handle in a pushdown, so the forearms are not lit.
    private static let triceps = MuscleUse(main: [.triceps])
    /// Squats and leg presses: knee and hip extend together.
    private static let squat = MuscleUse(main: [.quads, .glutes], helping: [.hamstrings])
    private static let extensionOfKnee = MuscleUse(main: [.quads])
    private static let legCurl = MuscleUse(main: [.hamstrings], helping: [.calves])
    private static let calfRaise = MuscleUse(main: [.calves])
    private static let crunch = MuscleUse(main: [.abs])

    /// Every seeded exercise, by its stable ID.
    public static let seed: [UUID: MuscleUse] = {
        typealias ID = SeedData.ExerciseID
        return [
            ID.chestPressMachine: press, ID.inclineChestPressMachine: press,
            ID.dbBenchPress: press, ID.inclineDBPress: press,
            ID.wideGripLatPulldown: pulldown, ID.neutralGripLatPulldown: pulldown, ID.assistedPullUp: pulldown,
            ID.seatedCableRow: row, ID.oneArmDBRow: row, ID.chestSupportedDBRow: row,
            ID.shoulderPressMachine: shoulderPress, ID.seatedDBShoulderPress: shoulderPress,
            ID.standingLateralRaises: lateralRaise, ID.seatedLateralRaises: lateralRaise, ID.cableLateralRaises: lateralRaise,
            ID.dbBicepsCurl: curl, ID.seatedCurl: curl, ID.cableCurl: curl,
            ID.hammerCurl: MuscleUse(main: [.biceps, .forearms]),
            ID.tricepsPushdownBar: triceps, ID.tricepsRopePushdown: triceps, ID.overheadDBExtension: triceps,
            ID.legPress: squat, ID.inclineLegPress45: squat, ID.gobletSquat: squat, ID.hackSquat: squat,
            ID.legExtension: extensionOfKnee, ID.singleLegExtension: extensionOfKnee,
            ID.seatedLegCurl: legCurl, ID.lyingLegCurl: legCurl,
            ID.standingCalfRaises: calfRaise, ID.seatedCalfRaises: calfRaise, ID.calfRaisesOnLegPress: calfRaise,
            ID.totalAbdominal: crunch, ID.cableCrunch: crunch, ID.reverseCrunch: crunch,
        ]
    }()

    /// Drawn movements that are not in the seed library, by their catalogue name.
    public static let unseeded: [String: MuscleUse] = ["Barbell Back Squat": squat]
}
