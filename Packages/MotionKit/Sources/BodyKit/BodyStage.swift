import MotionKit

/// One body in one exercise: the poses come live from MotionKit; pads and camera are set up once.
public struct BodyStage: Sendable {
    public let movement: Movement
    public let hands: BodyHands
    public let dress: any BodyDress
    /// The lists of the look that grow; see ``Moment/growth``.
    public let growth: [BodyGrowth]
    public private(set) var poser: BodyPoser
    /// See ``BodyPads/meet(_:)``.
    public let padShift: [Int: SIMD3<Double>]
    public let framing: BodyFraming

    /// A body as it is, without a look.
    public init(_ movement: Movement, body: BodyMesh) { self.init(movement, dress: PlainDress(body: body)) }

    public init(_ movement: Movement, dress: any BodyDress) {
        self.movement = movement; self.dress = dress
        let body = dress.body, growth = dress.growth(in: movement)
        var poser = BodyPoser(body)
        let hands = BodyHands(movement)
        let places = [0, 0.5, 1].map { movement.scene(atProgress: $0) }
        // With the muscles as they are half way, at every place: a pad does not move during an exercise.
        func place(_ scene: MotionScene, bar: BodyPoser.BackBar?) {
            var inputs = body.inputs(BodySkeleton(scene.pose), hands: hands, bar: bar)
            let values = dress.grow(&inputs, in: movement, effort: BodyEffort(movement, still: 0.5))
            poser.pose(inputs, growth: growth, values: values)
        }
        // The pads meet the body as it is without the bar's pressure; the camera holds it as it is drawn.
        padShift = BodyPads.meet(places.map { scene in
            place(scene, bar: nil)
            return (poser.positions, scene.equipment)
        })
        framing = BodyFraming(places.map { scene in
            place(scene, bar: Self.backBar(scene.equipment))
            return (poser.positions, scene.equipment)
        }, follows: movement.id.contains("squat"))
        self.hands = hands
        self.growth = growth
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
        let moment = moment(atProgress: u)
        move(&poser, to: moment)
        return moment.equipment
    }

    /// The step over the points on the processor, as the compute step does it.
    public func move(_ poser: inout BodyPoser, to moment: Moment) {
        poser.pose(moment.body, growth: growth, values: moment.growth)
    }

    /// The same without moving the points: for a compute step that does it itself.
    public func inputs(atProgress u: Double) -> (body: BodyInputs, equipment: [Equipment]) {
        let moment = moment(atProgress: u)
        return (moment.body, moment.equipment)
    }

    /// One moment of the exercise: what moves the skin, the equipment, and the limbs as rods for the soft shade.
    public struct Moment: Sendable {
        public var body: BodyInputs
        /// How far the lists of the look have grown, left and right for each.
        public var growth: [Float]
        public var equipment: [Equipment]
        public var capsules: [BodyCapsule]
        public var effort: BodyEffort
        public var skeleton: BodySkeleton
    }

    /// A still moment: full effort, no breath.
    public func moment(atProgress u: Double) -> Moment {
        let scene = movement.scene(atProgress: u)
        return moment(BodySkeleton(scene.pose), pose: scene.pose, equipment: scene.equipment, BodyEffort(movement, still: u))
    }

    /// This moment of a body that lives: breath, load, the eased way, an arm that comes a little late, and the small lean of the
    /// standing lifts, which takes along what the hands or the back hold.
    public func moment(_ life: AnatomyLife) -> Moment {
        let u = life.progress, scene = movement.scene(atProgress: u)
        var equipment = scene.equipment, late: [Equipment]?
        let living = life.moment { place in
            if place == u { return BodySkeleton(scene.pose) }
            let other = movement.scene(atProgress: place)
            late = other.equipment
            return BodySkeleton(other.pose)
        }
        // What belongs to the late arm stays in its hand. The lifter's right is where x is below 0.
        if let late {
            for i in equipment.indices where equipment[i].solid.start.x < 0 { equipment[i] = late[i] }
        }
        // All standing lifts are with free weights: nothing stands on the floor but the feet.
        if let lean = living.lean { equipment = equipment.map { $0.turned(by: lean) } }
        return moment(living.skeleton, pose: scene.pose, equipment: equipment, BodyEffort(life))
    }

    private func moment(_ skeleton: BodySkeleton, pose: Pose, equipment: [Equipment], _ effort: BodyEffort) -> Moment {
        let bar = Self.backBar(equipment)
        var equipment = equipment
        for (i, offset) in padShift { equipment[i] = equipment[i].moved(by: offset) }
        var inputs = dress.body.inputs(skeleton, hands: hands, bar: bar)
        let values = dress.grow(&inputs, in: movement, effort: effort)
        return Moment(body: inputs, growth: values, equipment: equipment, capsules: dress.rods(skeleton, pose: pose, hands: hands),
                      effort: effort, skeleton: skeleton)
    }

    /// The shot at MotionKit's resting angle, or turned to any `yaw`: `Movement.turn` limits the flat figure only.
    public func shot(yaw: Double? = nil, fieldOfView: Double, aspect: Double, deep: Double = 0, zoom: Double = 1) -> BodyFraming.Shot {
        framing.shot(yaw: yaw ?? movement.view.yaw, pitch: movement.view.pitch, fieldOfView: fieldOfView, aspect: aspect, deep: deep, zoom: zoom)
    }
}
