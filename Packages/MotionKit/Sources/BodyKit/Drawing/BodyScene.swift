import Foundation
import MotionKit

/// One body in one exercise with everything a drawing step needs that is made once. The app puts it into Metal buffers;
/// nothing here is Metal, so all of it is tested on Linux.
public struct BodyScene: Sendable {
    public let movement: Movement
    public let look: any BodyLook
    public let dress: any BodyDress
    public var body: BodyMesh { dress.body }
    public let stage: BodyStage
    public let gear: GearMesh
    /// The middle of everything over the whole path, at most 1 m high, and metres from there to the farthest point.
    public let middle: SIMD3<Double>
    public let reach: Double

    /// A body as it is in the plain look.
    public init(_ movement: Movement, body: BodyMesh) { self.init(movement, look: NeutralLook(), dress: PlainDress(body: body)) }

    /// - Parameter dress: ``BodyLook/dress(_:)`` of this look.
    public init(_ movement: Movement, look: any BodyLook, dress: any BodyDress) {
        self.movement = movement; self.look = look; self.dress = dress
        stage = BodyStage(movement, dress: dress)
        gear = GearMesh(stage.moment(atProgress: 0).equipment)
        var low = SIMD3<Double>(repeating: .infinity), high = -low
        for p in stage.framing.all { low = low.replacing(with: p, where: p .< low); high = high.replacing(with: p, where: p .> high) }
        var middle: SIMD3<Double> = (low + high) / 2
        middle.y = min(middle.y, 1)
        self.middle = middle
        reach = stage.framing.all.map { RigMath.length($0 - middle) }.max() ?? 1
    }

    /// The camera of an angle. It changes only with the angle and the view: keep it from picture to picture.
    public func fits(_ picture: Body3DPicture, aspect: Double) -> BodyFraming.Fits {
        stage.framing.fits(yaw: picture.yaw, pitch: picture.pitch, fieldOfView: look.fieldOfView, aspect: aspect)
    }

    /// Eye, lamps and colours of one picture.
    /// - Parameters:
    ///   - moment: ``moment(_:)`` of this picture.
    ///   - aspect: Width by height.
    ///   - fits: ``fits(_:aspect:)`` of this picture, if it is there already.
    public func studio(_ picture: Body3DPicture, moment: BodyStage.Moment, aspect: Double, fits: BodyFraming.Fits? = nil) -> BodyStudio {
        let shot = picture.shot ?? stage.framing.shot(fits ?? self.fits(picture, aspect: aspect), deep: picture.deep, zoom: picture.zoom)
        let eye = BodyEye(shot, yaw: picture.yaw, pitch: picture.pitch, fieldOfView: look.fieldOfView, aspect: aspect)
        // The floor is seen from above only.
        return studio(eye: eye, yaw: picture.yaw, moment: moment, light: look.light(dark: picture.dark),
                      colours: look.colours(picture.colours, dark: picture.dark), floor: eye.position.y > 0, hasEdge: picture.hasEdge)
    }

    /// The body and the equipment of a picture.
    public func moment(_ picture: Body3DPicture) -> BodyStage.Moment {
        if let life = picture.life { return stage.moment(life) }
        return stage.moment(atProgress: picture.progress)
    }

    /// The numbers of the look for one picture, never empty.
    public func numbers(_ picture: Body3DPicture) -> [SIMD4<Float>] {
        let effort = picture.life.map { BodyEffort($0) } ?? BodyEffort(movement, still: picture.progress)
        let own = dress.numbers(in: movement, effort: effort, points: picture.points, dark: picture.dark, colours: look.colours(picture.colours, dark: picture.dark))
        return own.isEmpty ? [.zero] : own
    }

    /// Eye, lamps and colours from their parts.
    public func studio(eye: BodyEye, yaw: Double, moment: BodyStage.Moment, light: BodyLight, colours: BodyColours, floor: Bool, hasEdge: Bool = false) -> BodyStudio {
        BodyStudio(eye: eye, yaw: yaw, middle: middle, reach: reach, capsules: moment.capsules, light: light, colours: colours, floor: floor, hasEdge: hasEdge)
    }
}
