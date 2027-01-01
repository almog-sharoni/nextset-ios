/// Everything a picture needs beside the body file: what the processor works out for one skeleton, and the whole input of
/// the steps over the points, on the processor (``BodyPoser``) or in a compute step (docs/BODY_LAYOUT.md). About 2.5 KB.
public struct BodyInputs: Sendable, Equatable {
    /// ``BodyRig/boneCount`` matrices of ``BodyRig/floatsPerBone`` floats, rest pose to world, row by row.
    public var matrices: [Float]
    /// How strong each shape of each correction is, divided by 127: the tables of `CTAB` one after another.
    public var shapes: [Float]
    /// Left and right for each row of `SWEL`, 0...1.
    public var swelling: [Float]
    /// Hands that lie flat.
    public var flatLeft, flatRight: Bool
    public var bar: BodyPoser.BackBar?
    /// The joint angles, for a look that lets muscles show their work.
    public var angles: BodyRig.Angles
}

extension BodyMesh {
    /// The numbers of one picture of this body.
    public func inputs(_ skeleton: BodySkeleton, hands: BodyHands, bar: BodyPoser.BackBar? = nil) -> BodyInputs {
        let rig = BodyRig.pose(skeleton, rest: restJoints, hands: hands), features = BodyShape.features(rig.angles)
        var shapes: [Float] = []
        for t in corrections {
            let f = features[t.joint]
            for i in 0..<t.shapes {
                var s = 0.0
                for j in 0..<f.count { s += Double(correctionMap[t.mapStart + i * f.count + j]) * f[j] }
                let low = Double(correctionMap[t.lowStart + i]), high = Double(correctionMap[t.highStart + i])
                shapes.append(Float(min(max(s, low), high)) / 127)
            }
        }
        let left = BodyShape.swell(rig.angles.left), right = BodyShape.swell(rig.angles.right)
        return BodyInputs(matrices: rig.matrices, shapes: shapes, swelling: swells.flatMap { [left[$0.kind], right[$0.kind]] },
                          flatLeft: hands.flatLeft, flatRight: hands.flatRight, bar: bar, angles: rig.angles)
    }
}
