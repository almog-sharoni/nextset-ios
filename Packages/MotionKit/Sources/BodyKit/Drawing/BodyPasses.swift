import MotionKit
import MuscleKit

/// One dispatch of the compute step (docs/BODY_LAYOUT.md, "Passes").
public struct BodyPass: Sendable, Equatable {
    /// The names of the kernels in ``BodyShaders``.
    public enum Kernel: String, CaseIterable, Sendable {
        case open = "bodyOpen", part = "bodyOpenPart", copy = "bodyCopy", correct = "bodyCorrect", swell = "bodySwell", grow = "bodyGrow", skin = "bodySkin"
        case pull = "bodyPull", put = "bodyPut", press = "bodyPress", face = "bodyFace", normal = "bodyNormal"
    }
    public var kernel: Kernel
    /// Threads.
    public var count: Int
    /// What the kernel reads beside the buffers; its meaning stands at the kernel.
    public var a = 0, b = 0, c = 0, d = 0

    /// 32 bytes for the shader: the count, then `a` to `d`.
    public var numbers: [UInt32] { [UInt32(count), UInt32(a), UInt32(b), UInt32(c), UInt32(d), 0, 0, 0] }
}

extension BodyMesh {
    /// Once per exercise: the rest pose with the hands open or closed.
    public var setUpPasses: [BodyPass] {
        [BodyPass(kernel: .open, count: vertexCount), BodyPass(kernel: .part, count: openIndex.count)]
    }

    /// Every picture, in this order, each after the one before. `bar`: a bar lies on the back.
    /// `growth`: how many points each list of the look has, see ``BodyDress/growth(in:)``.
    public func passes(bar: Bool, growth: [Int] = []) -> [BodyPass] {
        var out = [BodyPass(kernel: .copy, count: vertexCount)]
        var weight = 0
        for t in corrections {
            out.append(BodyPass(kernel: .correct, count: t.count, a: t.indexStart, b: t.shapeStart, c: t.shapes, d: weight))
            weight += t.shapes
        }
        for (row, run) in swells.enumerated() { out.append(BodyPass(kernel: .swell, count: run.count, a: run.start, b: row)) }
        var first = 0
        for (i, count) in growth.enumerated() {
            out.append(BodyPass(kernel: .grow, count: count, a: first, b: swells.count + i))
            first += count
        }
        out.append(BodyPass(kernel: .skin, count: vertexCount))
        for run in tauts {
            for _ in 0..<run.kind {
                out.append(BodyPass(kernel: .pull, count: run.count, a: run.start))
                out.append(BodyPass(kernel: .put, count: run.count, a: run.start))
            }
        }
        if bar { out.append(BodyPass(kernel: .press, count: vertexCount)) }
        out.append(BodyPass(kernel: .face, count: triangleCount))
        out.append(BodyPass(kernel: .normal, count: vertexCount))
        return out
    }

    /// The largest number of points that are evened out in one round: the size of the buffer `pulled`.
    public var pulledCount: Int { max(tauts.map(\.count).max() ?? 0, 1) }

    /// Two bytes per point: the distance to the edge of the main and of the helping muscles, coded as `MUSC` (128 = on the
    /// edge, higher = inside). 0 on a side that does not work.
    public func work(main: [Muscle], helping: [Muscle], sides: [Side]) -> [UInt8] {
        let all = Muscle.allCases
        let first = main.compactMap { all.firstIndex(of: $0) }, second = helping.compactMap { all.firstIndex(of: $0) }
        var out = [UInt8](repeating: 0, count: vertexCount * 2)
        for v in 0..<vertexCount where sides.contains(rest[v].x >= 0 ? .left : .right) {
            for m in first { out[v * 2] = max(out[v * 2], muscles[v * Self.muscleCount + m]) }
            for m in second { out[v * 2 + 1] = max(out[v * 2 + 1], muscles[v * Self.muscleCount + m]) }
        }
        return out
    }
}

extension BodyInputs {
    /// The flat hands and the file's units for the shader (`BodySettings.flat`).
    public func flat(unitsPerMetre: Float) -> SIMD4<Float> { SIMD4(flatLeft ? 1 : 0, flatRight ? 1 : 0, unitsPerMetre, 0) }

    /// The bar on the back for the shader: y, z, the inner and the outer radius of the soft edge.
    public var press: SIMD4<Float> {
        guard let bar else { return .zero }
        let inner = bar.radius + BodyPoser.air
        return SIMD4(bar.y, bar.z, inner, inner + BodyPoser.give)
    }
}
