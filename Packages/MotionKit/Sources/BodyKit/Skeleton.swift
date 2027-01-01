import MotionKit

/// The 19 bones of MotionKit as the rig reads them: origin, up and front of each, plus the two toe points.
/// The order of ``bones`` is `Bone.all`.
public struct BodySkeleton: Sendable, Equatable {
    public struct Bone: Sendable, Equatable {
        public var origin, up, front: SIMD3<Double>
        public init(origin: SIMD3<Double>, up: SIMD3<Double>, front: SIMD3<Double>) {
            self.origin = origin; self.up = up; self.front = front
        }
    }
    public var bones: [Bone]
    public var toeLeft, toeRight: SIMD3<Double>

    public init(bones: [Bone], toeLeft: SIMD3<Double>, toeRight: SIMD3<Double>) {
        precondition(bones.count == 19, "MotionKit has 19 bones")
        self.bones = bones; self.toeLeft = toeLeft; self.toeRight = toeRight
    }
    public init(_ pose: Pose) {
        self.init(bones: MotionKit.Bone.all.map { let f = pose[bone: $0]; return Bone(origin: f.origin, up: f.up, front: f.front) },
                  toeLeft: pose[.toe(.left)], toeRight: pose[.toe(.right)])
    }

    // Places in `bones`.
    static let pelvis = 0, lumbar = 1, thorax = 2, neck = 3, head = 4
    static func clavicle(_ side: Int) -> Int { 5 + side * 7 }
    static func forearm(_ side: Int) -> Int { 7 + side * 7 }
    static func hand(_ side: Int) -> Int { 8 + side * 7 }
    static func thigh(_ side: Int) -> Int { 9 + side * 7 }
    static func shin(_ side: Int) -> Int { 10 + side * 7 }
    static func foot(_ side: Int) -> Int { 11 + side * 7 }
}

/// What the hands do during a whole movement: which lie flat, which fists hold the bar from the other side.
/// Decided once, so that a hand never turns over on the way.
public struct BodyHands: Sendable, Equatable {
    public var flatLeft, flatRight: Bool
    public var turnedLeft, turnedRight: Bool
    public init(flatLeft: Bool = false, flatRight: Bool = false, turnedLeft: Bool = false, turnedRight: Bool = false) {
        self.flatLeft = flatLeft; self.flatRight = flatRight; self.turnedLeft = turnedLeft; self.turnedRight = turnedRight
    }
    func flat(_ side: Int) -> Bool { side == 0 ? flatLeft : flatRight }
    func turned(_ side: Int) -> Bool { side == 0 ? turnedLeft : turnedRight }

    /// `moments`: a few skeletons spread over the movement.
    public static func turned(_ moments: [BodySkeleton], flatLeft: Bool, flatRight: Bool) -> BodyHands {
        var out = [false, false]
        for s in 0..<2 {
            var sum = 0.0, last: Double?
            let sign = s == 0 ? 1.0 : -1.0
            for k in moments {
                let fore = k.bones[BodySkeleton.forearm(s)]
                var a = BodyRig.turnOf(fore.up, RigMath.perp(fore.front, fore.up), k.bones[BodySkeleton.hand(s)].front) * 180 / .pi * sign
                if let last {
                    while a - last > 180 { a -= 360 }
                    while a - last < -180 { a += 360 }
                }
                last = a; sum += a
            }
            out[s] = sum / Double(moments.count) < -70
        }
        return BodyHands(flatLeft: flatLeft, flatRight: flatRight, turnedLeft: out[0], turnedRight: out[1])
    }

    public init(_ movement: Movement) {
        let moments = [0, 0.25, 0.5, 0.75, 1].map { movement.pose(atProgress: $0) }
        let flat = moments[0].flatHands
        self = .turned(moments.map(BodySkeleton.init), flatLeft: flat.contains(.left), flatRight: flat.contains(.right))
    }
}
