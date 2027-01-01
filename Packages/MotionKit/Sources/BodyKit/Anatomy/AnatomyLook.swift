import Foundation
import MotionKit

/// The look of the bodies in the app, "Anatomy": muscles as in a drawing, with relief and fibres, a head of its own, sports
/// clothes (docs/ANATOMY_LAYOUT.md). The working muscles have the colours of the workout, everything else the tones of
/// ``AnatomyTheme``.
public struct AnatomyLook: BodyLook {
    public init() {}
    public let name = "anatomy"
    public let shader = BodyShaders.anatomy
    public let vertex = "anatomyVertex"
    public let shadow = "anatomyShadow"
    public let fragment = "anatomyBody"
    public let gear = "anatomyGearFragment"
    public let floor = "anatomyFloorFragment"

    public func light(dark: Bool) -> BodyLight {
        let t = AnatomyTheme.of(dark: dark)
        return BodyLight(key: AnatomyTheme.linear(t.key), sky: AnatomyTheme.linear(t.sky), ground: AnatomyTheme.linear(t.ground),
                         rim: AnatomyTheme.linear(t.rim), shine: t.shine, edge: t.edge, shadow: t.shade, floor: t.floor, floorDark: t.floorDark)
    }

    public func colours(_ tokens: BodyColours, dark: Bool) -> BodyColours {
        let t = AnatomyTheme.of(dark: dark)
        return BodyColours(body: t.body, shade: t.deep, shorts: t.cloth, top: t.cloth, hair: t.hair, sock: t.sock, shoe: t.shoe, sole: t.sole,
                           main: tokens.main, helping: tokens.helping, glow: tokens.glow, gear: t.gear)
    }

    public func view(of movement: Movement) -> (yaw: Double, pitch: Double) {
        let angle = Self.angle(of: movement)
        return (angle.x, angle.y)
    }

    public func dress(_ person: BodyMesh.Kind) throws -> any BodyDress { try AnatomyDress(person) }

    /// The head lies on a pad or on the floor: the woman's knot of hair sits higher.
    public static let lyingMovements: Set<String> = [
        "db-bench-press", "incline-db-press", "reverse-crunch", "45-incline-leg-press", "calf-raises-on-the-leg-press", "hack-squat",
    ]
    /// The page's first view of each exercise (cameras.js): yaw and pitch in degrees, for ``BodyFraming``. Chosen for
    /// this look; MotionKit's own angle is the one of the plain figure.
    public static let angles: [String: SIMD2<Double>] = [
        "chest-press-machine": SIMD2(28, 10),
        "incline-chest-press-machine": SIMD2(18, 10),
        "wide-grip-lat-pulldown": SIMD2(160, 9),
        "neutral-grip-lat-pulldown": SIMD2(140, 7),
        "seated-cable-row": SIMD2(134, 12),
        "one-arm-db-row": SIMD2(230, 22),
        "chest-supported-db-row": SIMD2(125, 22),
        "db-bench-press": SIMD2(150, 28),
        "incline-db-press": SIMD2(24, 18),
        "shoulder-press-machine": SIMD2(16, 18),
        "seated-db-shoulder-press": SIMD2(16, 18),
        "assisted-pull-up": SIMD2(155, 4),
        "triceps-pushdown-bar": SIMD2(145, 6),
        "overhead-db-extension": SIMD2(30, 12),
        "triceps-rope-pushdown": SIMD2(140, 6),
        "db-biceps-curl": SIMD2(36, 9),
        "hammer-curl": SIMD2(45, 10),
        "cable-curl": SIMD2(45, 7),
        "seated-curl": SIMD2(35, 6),
        "standing-lateral-raises": SIMD2(42, 20),
        "seated-lateral-raises": SIMD2(42, 20),
        "cable-lateral-raises": SIMD2(-45, 20),
        "total-abdominal": SIMD2(22, 3),
        "cable-crunch": SIMD2(40, -4),
        "reverse-crunch": SIMD2(150, 28),
        "barbell-back-squat": SIMD2(58, 8),
        "45-incline-leg-press": SIMD2(140, 16),
        "leg-press": SIMD2(130, 19),
        "goblet-squat": SIMD2(60, 8),
        "hack-squat": SIMD2(66, 15),
        "leg-extension": SIMD2(50, 16),
        "single-leg-extension": SIMD2(55, 16),
        "seated-leg-curl": SIMD2(75, -5),
        "lying-leg-curl": SIMD2(132, 24),
        "standing-calf-raises": SIMD2(150, 4),
        "seated-calf-raises": SIMD2(128, 3),
        "calf-raises-on-the-leg-press": SIMD2(60, 10)
    ]

    /// Yaw and pitch of the first view: ``angles``, else MotionKit's. Not held inside `Movement.turn`: that range is the
    /// flat figure's, the 3D body looks right from every side.
    public static func angle(of movement: Movement) -> SIMD2<Double> {
        angles[movement.id] ?? SIMD2(movement.view.yaw, movement.view.pitch)
    }
}

/// The files of the look for one body.
public struct AnatomyDress: BodyDress {
    /// The body with the muscle bellies.
    public let body: BodyMesh
    public let file: AnatomyFile
    public let head: AnatomyHead
    public let drawing: AnatomyDrawing
    private let ribs: BodyGrowth

    public init(_ person: BodyMesh.Kind) throws {
        body = try BodyMesh(contentsOf: BodyMesh.file("anatomy", person, "nsbody"))
        file = try AnatomyFile(contentsOf: BodyMesh.file("anatomy", person, "nsanat"))
        head = try AnatomyHead(contentsOf: BodyMesh.file("head", person, "nshead"), body: body)
        drawing = try AnatomyDrawing(body: body, file: file, head: head)
        ribs = AnatomyShapes.ribs(body)
    }

    public var triangles: [UInt32]? { drawing.triangles }
    public func pictures() throws -> [BodyLookPicture] { try file.relief() + [file.fibres(), head.map()] }

    public func tables(in movement: Movement) -> [Data] {
        let hair = head.corners(knotUp: AnatomyLook.lyingMovements.contains(movement.id))
        return [drawing.corners.withUnsafeBytes { Data($0) }, hair.withUnsafeBytes { Data($0) }]
    }

    public func growth(in movement: Movement) -> [BodyGrowth] {
        [ribs, AnatomyShapes.bulge(body, file, main: movement.primary, helping: movement.secondary, sides: movement.sides)]
    }

    /// How short the working muscle is at a place on the path, 0 stretched ... 1 short.
    static func short(_ movement: Movement, _ progress: Double) -> Double { movement.tempo.liftFirst ? progress : 1 - progress }

    /// The chest is at rest: breath, load and lean come with ``AnatomyLife``.
    public func grow(_ inputs: inout BodyInputs, in movement: Movement, progress: Double) -> [Float] {
        inputs.restSwelling(of: AnatomyShapes.resting(main: movement.primary, helping: movement.secondary), in: body)
        let bulge = AnatomyShapes.bulgeValue(short: Self.short(movement, progress))
        return [0, 0, bulge, bulge]
    }

    public func numbers(in movement: Movement, progress: Double, dark: Bool, colours: BodyColours) -> [SIMD4<Float>] {
        var table = AnatomyUniforms(file, main: movement.primary, helping: movement.secondary, sides: movement.sides)
        table.glow = colours.glow.map { AnatomyTheme.linear($0) }
        table.effort(short: Self.short(movement, progress), tense: 1)
        return table.numbers(night: AnatomyTheme.of(dark: dark).night, bodyCorners: drawing.corners.count)
    }

    public func rods(_ pose: Pose, hands: BodyHands) -> [BodyCapsule] { BodyCapsule.all(BodySkeleton(pose), body: body, hands: hands) }
}
