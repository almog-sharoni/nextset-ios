import Foundation

/// Where the ankle is when the ball of the foot stands at `leg.point` with the heel lifted (or dropped) by `leg.heelLift`
/// on a surface of `leg.slope`. The same geometry as the solver's, so a calf raise can carry the body with the ankle.
func ankle(of leg: LegSpec, _ side: Side) -> V3 {
    let heading = rotate(V3(0, 0, 1), around: V3(0, 1, 0), degrees: side.sign * leg.toeOut)
    let across = cross(V3(0, 1, 0), heading)
    let flat = rotate(heading, around: across, degrees: -leg.slope)
    let foot = rotate(flat, around: across, degrees: leg.heelLift), instep = cross(foot, across)
    return leg.point - foot * Proportions.ankleToBall + instep * Proportions.ankleHeight
}
