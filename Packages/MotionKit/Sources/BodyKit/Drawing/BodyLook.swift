import Foundation
import MotionKit

/// The surface of the bodies: everything that differs between one look and another. Poses, skin, camera, touch and the
/// view itself do not know which look is drawn. `docs/BODY_LAYOUT.md`, "A look", says what each member is for.
///
/// Nothing in here is Metal, so a look can be tested on Linux: a look gives text (its shader), numbers and bytes.
public protocol BodyLook: Sendable {
    /// Two looks with one name are the same look: what was made for one is used for the other.
    var name: String { get }
    /// Metal source with the functions named below, if they are not the common ones. It stands behind
    /// ``BodyShaders/common`` and may use everything there.
    var shader: String { get }
    /// Names of the functions that draw the body, and its shadow.
    var vertex: String { get }
    var shadow: String { get }
    var fragment: String { get }
    /// Names of the fragment functions of the equipment and the floor.
    var gear: String { get }
    var floor: String { get }
    /// Pixels on one side of the shadow map.
    var shadowSide: Int { get }
    /// Degrees from the top to the bottom of the picture.
    var fieldOfView: Double { get }
    func light(dark: Bool) -> BodyLight
    /// The colours that are drawn. A look may have tones of its own; the working muscles keep the app's tokens.
    func colours(_ tokens: BodyColours, dark: Bool) -> BodyColours
    /// Where the camera stands at first, in degrees.
    func view(of movement: Movement) -> (yaw: Double, pitch: Double)
    /// Reads the files of one body. Called once per body, away from the main thread.
    func dress(_ person: BodyMesh.Kind) throws -> any BodyDress
}

extension BodyLook {
    public var vertex: String { "bodyVertex" }
    public var shadow: String { "bodyShadow" }
    public var gear: String { "gearFragment" }
    public var floor: String { "floorFragment" }
    public var shadowSide: Int { 1024 }
    public var fieldOfView: Double { 22 }
    public func colours(_ tokens: BodyColours, dark: Bool) -> BodyColours { tokens }
    public func view(of movement: Movement) -> (yaw: Double, pitch: Double) { (movement.view.yaw, movement.view.pitch) }
    public func dress(_ person: BodyMesh.Kind) throws -> any BodyDress { PlainDress(body: try BodyMesh(person)) }
}

/// One look on one body: what was read from its files, used for all exercises. Everything but the body may stay empty.
public protocol BodyDress: Sendable {
    /// The body that moves. A look may have one with another rest shape.
    var body: BodyMesh { get }
    /// Corners of the triangles the look draws instead of the body's own. Its vertex function gets these numbers as
    /// `vertex_id` and finds the place itself, from the moved points and ``tables(in:)``.
    var triangles: [UInt32]? { get }
    /// At the textures 1, 2, ... of the fragment function. Unpacked on every call: call it once and let the bytes go.
    func pictures() throws -> [BodyLookPicture]
    /// At most four, at the buffers 5, 6, 7 and 8 of the vertex and the fragment function.
    func tables(in movement: Movement) -> [Data]
    /// Points that move along a direction before the bones move them: a chest that breathes, a muscle that swells.
    func growth(in movement: Movement) -> [BodyGrowth]
    /// Left and right for every list of ``growth(in:)`` at a moment. May change the inputs, for example switch off
    /// a swelling. Pads and camera are set up with the values of the half-way place.
    func grow(_ inputs: inout BodyInputs, in movement: Movement, effort: BodyEffort) -> [Float]
    /// At the buffer 9 of the vertex and the fragment function, new for every picture. At most 250 rows.
    /// - Parameter points: How wide the picture is on the screen; a small one may show less detail. `nil`: everything.
    func numbers(in movement: Movement, effort: BodyEffort, points: Double?, dark: Bool, colours: BodyColours) -> [SIMD4<Float>]
    /// The limbs as rods for the soft shade, at most ``BodyCapsule/count``.
    /// - Parameter pose: MotionKit's pose, from which the skeleton was made; a living body differs a little.
    func rods(_ skeleton: BodySkeleton, pose: Pose, hands: BodyHands) -> [BodyCapsule]
    /// How a small picture comes close to the working muscle; `nil`: it shows the whole exercise, as a large one. Takes some
    /// milliseconds: make it once per exercise.
    func crop(in movement: Movement) -> AnatomyCrop?
}

extension BodyDress {
    public var triangles: [UInt32]? { nil }
    public func pictures() throws -> [BodyLookPicture] { [] }
    public func tables(in movement: Movement) -> [Data] { [] }
    public func growth(in movement: Movement) -> [BodyGrowth] { [] }
    public func grow(_ inputs: inout BodyInputs, in movement: Movement, effort: BodyEffort) -> [Float] { [] }
    public func numbers(in movement: Movement, effort: BodyEffort, points: Double?, dark: Bool, colours: BodyColours) -> [SIMD4<Float>] { [] }
    public func rods(_ skeleton: BodySkeleton, pose: Pose, hands: BodyHands) -> [BodyCapsule] { BodyCapsule.all(pose) }
    public func crop(in movement: Movement) -> AnatomyCrop? { nil }
}

/// A body as it is, for a look without files of its own.
public struct PlainDress: BodyDress {
    public let body: BodyMesh
    public init(body: BodyMesh) { self.body = body }
}

/// A picture as a Metal texture takes it.
public struct BodyLookPicture: Sendable, Equatable {
    /// `r8Unorm` or `rgba8Unorm`.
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
public struct BodyGrowth: Sendable, Equatable {
    public var points: [UInt16]
    /// Metres at a value of 1, in the rest pose.
    public var directions: [SIMD3<Float>]
    public init(points: [UInt16], directions: [SIMD3<Float>]) { self.points = points; self.directions = directions }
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

/// The colours of one picture, sRGB as 0xRRGGBB. They come from the app's tokens; a look may change the tones of body and
/// equipment (``BodyLook/colours(_:dark:)``), not those of the working muscles.
public struct BodyColours: Sendable, Hashable {
    public var body, shade, shorts, top, hair, sock, shoe, sole, main, helping: UInt32
    /// A second tone of the main colour where the light falls; only the yellow workout has one. Without it yellow looks brown.
    public var glow: UInt32?
    /// By ``GearMesh/kinds``.
    public var gear: [UInt32]
    public init(body: UInt32, shade: UInt32, shorts: UInt32, top: UInt32, hair: UInt32, sock: UInt32, shoe: UInt32, sole: UInt32,
                main: UInt32, helping: UInt32, glow: UInt32? = nil, gear: [UInt32]) {
        precondition(gear.count == GearMesh.kinds.count, "one colour for every kind")
        self.body = body; self.shade = shade; self.shorts = shorts; self.top = top; self.hair = hair; self.sock = sock
        self.shoe = shoe; self.sole = sole; self.main = main; self.helping = helping; self.glow = glow; self.gear = gear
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

/// A plain look: matt light grey, the working muscles in the colour of the workout. The app shows ``AnatomyLook``; this one
/// stays for the tests of poses, skin and light, where nothing else should be in the picture.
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
