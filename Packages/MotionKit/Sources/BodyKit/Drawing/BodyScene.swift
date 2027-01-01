import Foundation
import MotionKit

/// One body in one exercise with everything a drawing step needs that is made once. The app puts it into Metal buffers;
/// nothing here is Metal, so all of it is tested on Linux.
public struct BodyScene: Sendable {
    public let movement: Movement
    public let body: BodyMesh
    public let stage: BodyStage
    public let gear: GearMesh
    /// The middle of everything over the whole path, at most 1 m high, and metres from there to the farthest point.
    public let middle: SIMD3<Double>
    public let reach: Double

    public init(_ movement: Movement, body: BodyMesh) {
        self.movement = movement; self.body = body
        stage = BodyStage(movement, body: body)
        gear = GearMesh(stage.moment(atProgress: 0).equipment)
        var low = SIMD3<Double>(repeating: .infinity), high = -low
        for p in stage.framing.all { low = low.replacing(with: p, where: p .< low); high = high.replacing(with: p, where: p .> high) }
        var middle: SIMD3<Double> = (low + high) / 2
        middle.y = min(middle.y, 1)
        self.middle = middle
        reach = stage.framing.all.map { RigMath.length($0 - middle) }.max() ?? 1
    }

    /// Eye, lamps and colours of one picture.
    public func studio(eye: BodyEye, yaw: Double, moment: BodyStage.Moment, light: BodyLight, colours: BodyColours, floor: Bool) -> BodyStudio {
        BodyStudio(eye: eye, yaw: yaw, middle: middle, reach: reach, capsules: moment.capsules, light: light, colours: colours, floor: floor)
    }
}
