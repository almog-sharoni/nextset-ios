import Foundation
import MotionKit

/// Everything that differs between the white and the dark page (`THEMES` of `stage.js`). Colours are sRGB 0xRRGGBB;
/// ``linear(_:times:)`` gives what a shader counts with.
public struct AnatomyTheme: Sendable, Equatable {
    public struct Lamp: Sendable, Equatable { public var colour: UInt32; public var strength: Double }
    /// The tones of the body. The working and helping colours are the app's tokens of the workout, not here.
    public var body, deep, cloth, hair, sock, shoe, sole: UInt32
    /// Equipment by kind, in the order of `Equipment.Kind`: bar, plate, weight, pad, frame, cable, pulley, handle, stack.
    public var gear: [UInt32]
    public var key, sky, ground, rim: Lamp
    /// Shine, darker edges, how much the lamp's shadow counts.
    public var shine, edge, shade: Float
    public var floor: UInt32
    public var floorDark: Float
    public var night: Float

    /// How shiny each kind of equipment is, same order as ``gear``.
    public static let gearGloss: [Float] = [2.4, 0.7, 0.7, 0.35, 1, 0.35, 1, 0.6, 0.35]

    public static let light = AnatomyTheme(
        body: 0xeae9e8, deep: 0xadafb8, cloth: 0x5f6571, hair: 0x565a63, sock: 0xf1f1f0, shoe: 0xefefee, sole: 0xc4c7cc,
        gear: [0x8f97a2, 0x8d95a0, 0x858d98, 0x9da5b0, 0xb9c0c9, 0x8f97a2, 0xa6aeb8, 0x6d747e, 0xa6aeb8],
        key: Lamp(colour: 0xfffcf6, strength: 0.80), sky: Lamp(colour: 0xf6f8fc, strength: 0.48),
        ground: Lamp(colour: 0xe2dcd6, strength: 0.34), rim: Lamp(colour: 0xffffff, strength: 0.10),
        shine: 0.9, edge: 0.34, shade: 0.60, floor: 0x1b2230, floorDark: 0.42, night: 0)
    public static let dark = AnatomyTheme(
        body: 0xb4b9c2, deep: 0x454b57, cloth: 0x454c59, hair: 0x434a56, sock: 0xa9aeb6, shoe: 0xb4b9c1, sole: 0x6c727c,
        gear: [0x7e8997, 0x4e5865, 0x4e5865, 0x414a56, 0x56606d, 0x5b6573, 0x5b6573, 0x5b6573, 0x454e5a],
        key: Lamp(colour: 0xffffff, strength: 0.88), sky: Lamp(colour: 0xc3cee0, strength: 0.46),
        ground: Lamp(colour: 0x8a8890, strength: 0.24), rim: Lamp(colour: 0xcfe0ff, strength: 0.50),
        shine: 1.1, edge: 0, shade: 0.70, floor: 0x000000, floorDark: 0.80, night: 1)

    /// Linear light of an sRGB colour, times a strength.
    public static func linear(_ rgb: UInt32, times strength: Double = 1) -> SIMD3<Float> {
        func part(_ shift: UInt32) -> Float {
            let c = Double(rgb >> shift & 0xff) / 255
            return Float((c < 0.04045 ? c * 0.0773993808 : pow(c * 0.9478672986 + 0.0521327014, 2.4)) * strength)
        }
        return SIMD3(part(16), part(8), part(0))
    }
    public static func linear(_ lamp: Lamp) -> SIMD3<Float> { linear(lamp.colour, times: lamp.strength) }

    /// Directions to the lamps for an eye turned by `yaw` degrees: the lamps turn with it.
    public static func lamps(yaw: Double) -> (key: SIMD3<Double>, back: SIMD3<Double>, side: SIMD3<Double>) {
        let y = yaw * Double.pi / 180, c = cos(y), s = sin(y)
        func turned(_ x: Double, _ h: Double, _ z: Double) -> SIMD3<Double> { RigMath.norm(SIMD3(x * c + z * s, h, z * c - x * s)) }
        return (turned(-1.75, 3.3, 2.0), turned(1.6, 0.9, -1.5), turned(1, 0.2, 0.6))
    }
    /// The camera of the shadow: at `middle + key * away`, looking back, `half` metres to each side.
    public static let shadow = (away: 3.8, half: 1.25, near: 0.5, far: 7.0, texels: 2048, bias: -0.0008, normalBias: 0.022, radius: 5.0,
                                height: 0.8)
}

/// A limb as a round rod: it takes light away from the floor, the equipment and the body itself.
public struct AnatomyCapsule: Sendable, Equatable {
    public var a, b: SIMD3<Double>
    public var radius: Double
    public static let count = 16

    /// The rods of a moment. The joints are those of this body, so the shoulders and
    /// hips are its own.
    public static func all(_ skeleton: BodySkeleton, body: BodyMesh, hands: BodyHands) -> [AnatomyCapsule] {
        let joints = BodyRig.pose(skeleton, rest: body.restJoints, hands: hands).joints
        func at(_ bone: Int, _ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> {
            let k = skeleton.bones[bone], side = RigMath.cross(k.up, k.front)
            let across = k.origin + side * x, up = k.up * y, front = k.front * z
            return across + up + front
        }
        func rod(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ r: Double) -> AnatomyCapsule { AnatomyCapsule(a: a, b: b, radius: r) }
        var out = [
            rod(at(BodySkeleton.head, 0, 0.03, 0), at(BodySkeleton.head, 0, 0.11, 0.01), 0.085),
            rod(at(BodySkeleton.thorax, -0.075, 0.10, -0.005), at(BodySkeleton.thorax, 0.075, 0.10, -0.005), 0.115),
            rod(at(BodySkeleton.lumbar, -0.05, 0.06, 0.01), at(BodySkeleton.lumbar, 0.05, 0.06, 0.01), 0.105),
            rod(at(BodySkeleton.pelvis, -0.065, -0.02, -0.01), at(BodySkeleton.pelvis, 0.065, -0.02, -0.01), 0.115),
        ]
        for (s, j) in [joints.left, joints.right].enumerated() {
            let toe = s == 0 ? skeleton.toeLeft : skeleton.toeRight
            out.append(rod(j.shoulder, j.elbow, 0.047))
            out.append(rod(j.elbow, j.hand, 0.038))
            out.append(rod(j.hand, at(BodySkeleton.hand(s), 0, 0.08, 0), 0.042))
            out.append(rod(j.hip, j.knee, 0.074))
            out.append(rod(j.knee, j.ankle, 0.050))
            out.append(rod(j.ankle - SIMD3(0, 0.05, 0), toe + SIMD3(0, 0.02, 0), 0.045))
        }
        return out
    }
}

/// The numbers of the muscle shader that are not light or tones.
public struct AnatomyUniforms: Sendable, Equatable {
    /// `uMuscle` of the shader has this many rows.
    public static let rows = 64
    /// How deep the relief and how strong the fibres are.
    public static let relief: Float = 1.25, fine: Float = 1
    /// `uRelief`, `uFine` and `uLines` (how strongly resting muscles are divided): all three for a large picture,
    /// less for a small one (``detail(points:)``).
    public private(set) var relief = AnatomyUniforms.relief, fine = AnatomyUniforms.fine, lines: Float = 1
    /// Per muscle number: tendon at the start and at the end, and from where to where across the muscle the colour
    /// runs out under cloth (`uEnds`).
    public let ends: [SIMD4<Float>]
    /// A second tone of the main colour where the light falls (`cGlow`, linear); nil: the main colour itself. Of the
    /// workout colours only the yellow one has it.
    public var glow: SIMD3<Float>?
    /// Per muscle number of the fibre map (0 = none): main, helping, number of fibres, how short it is now (1 = rest,
    /// less = shorter).
    public private(set) var muscles: [SIMD4<Float>]
    /// 1 for a side that works (left, right).
    public let sides: SIMD2<Float>
    /// How hard the muscle works now, 0...1.
    public private(set) var tense: Float = 0
    /// Texels of one side of the fibre map.
    public let size: Float

    public init(_ file: AnatomyFile, main: [Muscle], helping: [Muscle], sides: [Side]) {
        var table = [SIMD4<Float>](repeating: SIMD4(0, 0, 0, 1), count: Self.rows)
        for (i, m) in file.muscles.enumerated() {
            let on: Float = m.group.map { main.contains($0) ? 1 : 0 } ?? 0
            let half: Float = on == 0 ? m.group.map { helping.contains($0) ? 1 : 0 } ?? 0 : 0
            // Widths are written with four decimals; a half is rounded up.
            let width = (Double(m.width) * 10000).rounded() / 10000
            let fibres: Float = m.bone ? 0 : Float((width / 0.0058 + 0.5).rounded(.down))
            table[i + 1] = SIMD4(on, half, fibres, 1)
        }
        muscles = table
        var ends = [SIMD4<Float>](repeating: SIMD4(0.08, 0.09, 2, 3), count: Self.rows)
        for (i, m) in file.muscles.enumerated() {
            // The woman's top ends low on the chest: the colour of the chest runs out under it.
            let veil: SIMD2<Float> = m.name == "pecStern" && file.kind == .woman ? SIMD2(0.46, 1) : SIMD2(2, 3)
            ends[i + 1] = SIMD4(m.ends.x, m.ends.y, veil.x, veil.y)
        }
        self.ends = ends
        self.sides = SIMD2(sides.contains(.left) ? 1 : 0, sides.contains(.right) ? 1 : 0)
        size = Float(file.mapSize)
    }

    /// For a picture `points` wide: everything from 320 up; smaller pictures lose the fibres first, then the relief,
    /// then the lines between resting muscles.
    public mutating func detail(points: Double = 320) {
        let k = min(max((points - 92) / 228, 0), 1)
        fine = Float(min(max((points - 150) / 170, 0), 1))
        relief = Float(0.55 + 0.70 * k)
        lines = Float(0.35 + 0.65 * k)
    }

    /// `short`: 0 stretched ... 1 short; `tense`: how hard it works now (``AnatomyLife``).
    public mutating func effort(short: Double, tense: Double) {
        self.tense = Float(tense)
        for i in 1..<muscles.count {
            muscles[i].w = muscles[i].x + muscles[i].y > 0 ? Float(1.22 - 0.48 * short) : 1
        }
    }

    /// The block for the shader, `constant float4*` (docs/ANATOMY_LAYOUT.md): relief, fine, tense, night; fibre map
    /// size, left, right, number of body corners; lines, glow (red below 0: none); then 64 muscle rows and 64 ends.
    public func numbers(night: Float, bodyCorners: Int) -> [SIMD4<Float>] {
        let g = glow ?? SIMD3(-1, -1, -1)
        return [SIMD4(relief, fine, tense, night), SIMD4(size, sides.x, sides.y, Float(bodyCorners)), SIMD4(lines, g.x, g.y, g.z)]
            + muscles + ends
    }
}
