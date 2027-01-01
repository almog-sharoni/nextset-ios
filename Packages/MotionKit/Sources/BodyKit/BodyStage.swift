import MotionKit

/// One body in one exercise: the poses come live from MotionKit; pads and camera are set up once.
public struct BodyStage: Sendable {
    public let movement: Movement
    public let hands: BodyHands
    public private(set) var poser: BodyPoser
    /// See ``BodyPads/meet(_:)``.
    public let padShift: [Int: SIMD3<Double>]
    public let framing: BodyFraming

    public init(_ movement: Movement, body: BodyMesh) {
        self.movement = movement
        var poser = BodyPoser(body)
        let hands = BodyHands(movement)
        let places = [0, 0.5, 1].map { movement.scene(atProgress: $0) }
        // The pads meet the body as it is without the bar's pressure; the camera holds it as it is drawn.
        padShift = BodyPads.meet(places.map { scene in
            poser.pose(BodySkeleton(scene.pose), hands: hands)
            return (poser.positions, scene.equipment)
        })
        framing = BodyFraming(places.map { scene in
            poser.pose(BodySkeleton(scene.pose), hands: hands, bar: Self.backBar(scene.equipment))
            return (poser.positions, scene.equipment)
        }, follows: movement.id.contains("squat"))
        self.hands = hands
        self.poser = poser
    }

    /// The bar that lies on the back, if there is one.
    public static func backBar(_ equipment: [Equipment]) -> BodyPoser.BackBar? {
        for part in equipment where part.kind == .bar && part.holds.contains(.trunk) {
            if case let .rod(a, _, r) = part.solid { return .init(y: Float(a.y), z: Float(a.z), radius: Float(r)) }
        }
        return nil
    }

    /// Moves the body to a place on the path (0 = start, 1 = turning point) and returns the equipment there.
    public mutating func pose(atProgress u: Double) -> [Equipment] {
        let (inputs, equipment) = inputs(atProgress: u)
        poser.pose(inputs)
        return equipment
    }

    /// The same without moving the points: for a compute step that does it itself.
    public func inputs(atProgress u: Double) -> (body: BodyInputs, equipment: [Equipment]) {
        let moment = moment(atProgress: u)
        return (moment.body, moment.equipment)
    }

    /// One moment of the exercise: what moves the skin, the equipment, and the limbs as rods for the soft shade.
    public struct Moment: Sendable {
        public var body: BodyInputs
        public var equipment: [Equipment]
        public var capsules: [BodyCapsule]
    }
    public func moment(atProgress u: Double) -> Moment {
        let scene = movement.scene(atProgress: u)
        var equipment = scene.equipment
        for (i, offset) in padShift { equipment[i] = equipment[i].moved(by: offset) }
        let inputs = poser.mesh.inputs(BodySkeleton(scene.pose), hands: hands, bar: Self.backBar(scene.equipment))
        return Moment(body: inputs, equipment: equipment, capsules: BodyCapsule.all(scene.pose))
    }

    /// The shot at MotionKit's resting angle, or turned to `yaw` inside the movement's range.
    public func shot(yaw: Double? = nil, fieldOfView: Double, aspect: Double, deep: Double = 0, zoom: Double = 1) -> BodyFraming.Shot {
        let camera = movement.camera(yaw: yaw ?? movement.view.yaw)
        return framing.shot(yaw: camera.yaw, pitch: camera.pitch, fieldOfView: fieldOfView, aspect: aspect, deep: deep, zoom: zoom)
    }
}
