import Foundation
import MotionKit

/// The surface of the bodies: everything that differs between one look and another. Poses, skin, equipment, floor,
/// camera, touch and the view itself do not know which look is drawn. `docs/BODY_LAYOUT.md`, "A look", says what
/// each member is for.
///
/// Nothing in here is Metal, so a look can be tested on Linux: a look gives text (its shader), numbers and bytes.
public protocol BodyLook: Sendable {
    var name: String { get }
    /// Metal source with ``fragment`` (and ``vertex``, ``shadow`` if they are not the common ones). It stands behind
    /// ``BodyShaders/common`` and may use everything there.
    var shader: String { get }
    /// Names of the functions that draw the body, and its shadow.
    var vertex: String { get }
    var shadow: String { get }
    var fragment: String { get }
    /// Degrees from the top to the bottom of the picture.
    var fieldOfView: Double { get }
    func light(dark: Bool) -> BodyLight
    /// What the look brings for one body. Called once per body and exercise, away from the main thread.
    func parts(for body: BodyMesh, in movement: Movement) throws -> BodyLookParts
    /// Called for every picture, before the skin moves. May change the inputs, for example switch off a swelling.
    func moment(_ inputs: inout BodyInputs, in movement: Movement, progress: Double) -> BodyLookMoment
}

extension BodyLook {
    public var vertex: String { "bodyVertex" }
    public var shadow: String { "bodyShadow" }
    public var fieldOfView: Double { 22 }
    public func parts(for body: BodyMesh, in movement: Movement) -> BodyLookParts { BodyLookParts() }
    public func moment(_ inputs: inout BodyInputs, in movement: Movement, progress: Double) -> BodyLookMoment { BodyLookMoment() }
}

/// The fixed part of a look: its own mesh, its own tables and pictures. Everything may stay empty.
public struct BodyLookParts: Sendable {
    /// Corners of the triangles the look draws instead of the body's own. Its vertex function gets these numbers as
    /// `vertex_id` and finds the place itself, from the moved points and ``tables``.
    public var triangles: [UInt32]?
    /// At the buffers 5, 6, 7 and 8 of the vertex and the fragment function.
    public var tables: [Data] = []
    /// At the textures 1, 2, ... of the fragment function.
    public var pictures: [BodyLookPicture] = []
    /// Points that move along a direction before the bones move them: a chest that breathes, a muscle that swells.
    public var growth: [BodyGrowth] = []
    public init() {}
}

public struct BodyLookPicture: Sendable {
    public enum Format: Sendable { case grey, rgba }
    public var format: Format
    public var width, height: Int
    /// Row by row from the top, 1 or 4 bytes per pixel, never changed by a colour space.
    public var bytes: Data
    /// Smaller copies for a smooth picture from afar; false for a table that is read pixel by pixel.
    public var smaller: Bool
    public init(format: Format, width: Int, height: Int, bytes: Data, smaller: Bool) {
        self.format = format; self.width = width; self.height = height; self.bytes = bytes; self.smaller = smaller
    }
}

/// No point may stand in one list twice.
public struct BodyGrowth: Sendable {
    public var points: [UInt16]
    /// Metres at a value of 1, in the rest pose.
    public var directions: [SIMD3<Float>]
    public init(points: [UInt16], directions: [SIMD3<Float>]) { self.points = points; self.directions = directions }
}

/// The moving part of a look.
public struct BodyLookMoment: Sendable {
    /// Left and right for every ``BodyLookParts/growth``.
    public var growth: [Float] = []
    /// At the buffer 9 of the vertex and the fragment function. At most 250 rows; never empty for the shader.
    public var numbers: [SIMD4<Float>] = []
    public init() {}
}

/// The lamps, and how strongly the surfaces answer. Shared by body, equipment and floor.
public struct BodyLight: Sendable, Equatable {
    /// A large lamp at the front left above, the sky, the light from the ground, the light from behind: colour times strength,
    /// linear.
    public var key, sky, ground, rim: SIMD3<Float>
    /// Shine, darker edges on a light page, strength of the shadow on things.
    public var shine, edge, shadow: Float
    /// 0xRRGGBB and how dark the floor gets at most.
    public var floor: UInt32
    public var floorDark: Float
    public init(key: SIMD3<Float>, sky: SIMD3<Float>, ground: SIMD3<Float>, rim: SIMD3<Float>, shine: Float, edge: Float, shadow: Float,
                floor: UInt32, floorDark: Float) {
        self.key = key; self.sky = sky; self.ground = ground; self.rim = rim; self.shine = shine; self.edge = edge; self.shadow = shadow
        self.floor = floor; self.floorDark = floorDark
    }
}

/// The colours of one picture, sRGB as 0xRRGGBB. They come from the app's tokens; no look brings its own.
public struct BodyColours: Sendable, Hashable {
    public var body, shade, shorts, top, hair, sock, shoe, sole, main, helping: UInt32
    /// By ``GearMesh/kinds``.
    public var gear: [UInt32]
    public init(body: UInt32, shade: UInt32, shorts: UInt32, top: UInt32, hair: UInt32, sock: UInt32, shoe: UInt32, sole: UInt32,
                main: UInt32, helping: UInt32, gear: [UInt32]) {
        precondition(gear.count == GearMesh.kinds.count, "one colour for every kind")
        self.body = body; self.shade = shade; self.shorts = shorts; self.top = top; self.hair = hair; self.sock = sock
        self.shoe = shoe; self.sole = sole; self.main = main; self.helping = helping; self.gear = gear
    }

    /// Linear light of an sRGB colour. The shader turns it back at the end, so an unlit colour comes out exactly as it was.
    public static func linear(_ rgb: UInt32) -> SIMD3<Float> {
        func part(_ shift: UInt32) -> Float {
            let c = Double(rgb >> shift & 0xff) / 255
            return Float(c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4))
        }
        return SIMD3(part(16), part(8), part(0))
    }
}

/// The plain look: matt light grey, the working muscles in the colour of the workout. It favours none of the looks that
/// are being chosen from; it stands here until one of them comes.
public struct NeutralLook: BodyLook {
    public init() {}
    public let name = "neutral"
    public let shader = BodyShaders.neutral
    public let fragment = "neutralBody"

    public func light(dark: Bool) -> BodyLight {
        func grey(_ x: Float) -> SIMD3<Float> { SIMD3(x, x, x) }
        return dark
            ? BodyLight(key: grey(0.70), sky: grey(0.36), ground: grey(0.16), rim: grey(0.32), shine: 0.5, edge: 0, shadow: 0.75,
                        floor: 0x000000, floorDark: 0.75)
            : BodyLight(key: grey(0.60), sky: grey(0.50), ground: grey(0.34), rim: grey(0.06), shine: 0.35, edge: 0.30, shadow: 0.65,
                        floor: 0x1B2230, floorDark: 0.42)
    }
}
