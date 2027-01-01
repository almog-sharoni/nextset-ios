import Foundation

/// The tables of a body as the JSON files hold them. ``encoded()`` works out everything that never changes (neighbour
/// lists, the lists of the swelling muscles and of the places that stay taut) and writes the binary file.
public struct BodySource: Sendable {
    public struct Correction: Sendable {
        public var joint: String
        public var shapes: Int
        public var map, low, high: [Float]
        public var index: [UInt16]
        /// `index.count * shapes * 3` numbers.
        public var shape: [Int8]
        public init(joint: String, shapes: Int, map: [Float], low: [Float], high: [Float], index: [UInt16], shape: [Int8]) {
            self.joint = joint; self.shapes = shapes; self.map = map; self.low = low; self.high = high; self.index = index; self.shape = shape
        }
    }
    public var kind: BodyMesh.Kind
    public var scale: Int
    public var distance: Float
    public var muscleNames: [String]
    public var position: [Int16]
    public var index: [UInt16]
    public var bone, weight, zone, muscle: [UInt8]
    public var openIndex: [UInt16]
    public var openPosition: [Int16]
    /// For every name of ``BodyRig/bindNames``: origin, then the 9 numbers of the rotation row by row.
    public var bind: [Float]
    public var corrections: [Correction]

    public init(kind: BodyMesh.Kind, scale: Int, distance: Float, muscleNames: [String], position: [Int16], index: [UInt16],
                bone: [UInt8], weight: [UInt8], zone: [UInt8], muscle: [UInt8], openIndex: [UInt16], openPosition: [Int16],
                bind: [Float], corrections: [Correction]) {
        self.kind = kind; self.scale = scale; self.distance = distance; self.muscleNames = muscleNames; self.position = position
        self.index = index; self.bone = bone; self.weight = weight; self.zone = zone; self.muscle = muscle
        self.openIndex = openIndex; self.openPosition = openPosition; self.bind = bind; self.corrections = corrections
    }

    public func encoded() throws -> Data {
        let v = position.count / 3, t = index.count / 3, k = BodyMesh.influences, m = muscleNames.count
        guard v > 0, v <= 65536, t > 0, t <= 65536, position.count == v * 3, index.count == t * 3, index.allSatisfy({ Int($0) < v }),
              bone.count == v * k, weight.count == v * k, zone.count == v * BodyMesh.zoneCount, m == BodyMesh.muscleCount,
              muscle.count == v * m, openPosition.count == openIndex.count * 3, bind.count == BodyRig.bindNames.count * 12
        else { throw BodyFileError("the tables do not fit together") }

        let unit = Float(scale)
        let rest = (0..<v).map { (i: Int) -> SIMD3<Float> in
            let k = i * 3
            return SIMD3<Float>(Float(position[k]), Float(position[k + 1]), Float(position[k + 2])) / unit
        }
        // Neighbours of every point and triangles at every point.
        var near = [[UInt16]](repeating: [], count: v), faces = [[UInt16]](repeating: [], count: v)
        for i in 0..<t {
            for c in 0..<3 {
                let a = Int(index[i * 3 + c]), b = index[i * 3 + (c + 1) % 3]
                if !near[a].contains(b) { near[a].append(b) }
                if !near[Int(b)].contains(UInt16(a)) { near[Int(b)].append(UInt16(a)) }
                faces[a].append(UInt16(i))
            }
        }
        func starts(_ lists: [[UInt16]]) -> [UInt32] { lists.reduce(into: [0]) { $0.append($0.last! + UInt32($1.count)) } }

        // Muscles that swell: the points, each with its direction and share.
        var normal = [SIMD3<Float>](repeating: .zero, count: v)
        for i in 0..<t {
            let a = Int(index[i * 3]), b = Int(index[i * 3 + 1]), c = Int(index[i * 3 + 2])
            let u = rest[b] - rest[a], w = rest[c] - rest[a]
            let n = SIMD3<Float>(u.y * w.z - u.z * w.y, u.z * w.x - u.x * w.z, u.x * w.y - u.y * w.x)
            normal[a] += n; normal[b] += n; normal[c] += n
        }
        normal = normal.map { n in let l = (n * n).sum().squareRoot(); return n / (l == 0 ? 1 : l) }
        var swellTable: [UInt32] = [], swellIndex: [UInt16] = [], swellDirection: [Float] = []
        for (number, entry) in BodyShape.swelling.enumerated() {
            guard let i = muscleNames.firstIndex(of: entry.muscle) else { throw BodyFileError("no muscle \(entry.muscle)") }
            let start = swellIndex.count
            for p in 0..<v {
                let d = Double(Int(muscle[p * m + i]) - 128) / 127, q = min(max((d + 0.05) / 0.75, 0), 1)
                guard q > 0 else { continue }
                let share = Float(q * q * (3 - 2 * q) * entry.size)
                swellIndex.append(UInt16(p))
                swellDirection += [normal[p].x * share, normal[p].y * share, normal[p].z * share]
            }
            swellTable += [UInt32(number), UInt32(start), UInt32(swellIndex.count - start), 0]
        }

        // Cloth is tight between the legs and skin does not crumple behind the knee: these places are evened out after
        // every move. The arms are left out.
        func step(_ a: Double, _ b: Double, _ x: Double) -> Double { let q = min(max((x - a) / (b - a), 0), 1); return q * q * (3 - 2 * q) }
        var lists: [(index: [UInt16], strength: [Float])] = [([], []), ([], [])]
        for p in 0..<v {
            let arm = (0..<k).contains { weight[p * k + $0] > 40 && bone[p * k + $0] > 7 && (Int(bone[p * k + $0]) - 8) % 19 < 11 }
            if arm { continue }
            let x = abs(Double(rest[p].x)), y = Double(rest[p].y), z = Double(rest[p].z)
            let a = step(0.105, 0.045, x) * step(-0.24, -0.14, y) * step(0.085, 0.0, y)
            let b = step(0.085, 0.03, abs(y + 0.435)) * step(0.02, -0.02, z)
            if a > 0.01 { lists[0].index.append(UInt16(p)); lists[0].strength.append(Float(a * 0.7)) }
            if b > 0.01 { lists[1].index.append(UInt16(p)); lists[1].strength.append(Float(b * 0.5)) }
        }
        var tautTable: [UInt32] = [], tautStart = 0
        for (rounds, list) in zip([7, 5], lists) {
            tautTable += [UInt32(rounds), UInt32(tautStart), UInt32(list.index.count), 0]
            tautStart += list.index.count
        }

        var table: [UInt32] = [], correctionIndex: [UInt16] = [], correctionShape: [Int8] = [], map: [Float] = []
        for c in corrections {
            guard let joint = BodyShape.joints.firstIndex(of: c.joint), c.map.count == c.shapes * BodyShape.featureCounts[joint],
                  c.low.count == c.shapes, c.high.count == c.shapes, c.shape.count == c.index.count * c.shapes * 3
            else { throw BodyFileError("correction of \(c.joint) does not fit") }
            let low = map.count + c.map.count, high = low + c.low.count
            let row: [Int] = [joint, c.shapes, c.index.count, correctionIndex.count, correctionShape.count, map.count, low, high]
            table += row.map { UInt32($0) }
            correctionIndex += c.index; correctionShape += c.shape; map += c.map + c.low + c.high
        }

        func bytes<T: BitwiseCopyable>(_ a: [T]) -> Data { a.withUnsafeBytes { Data($0) } }
        let sections: [(BodySection, Data)] = [
            (.restPosition, bytes(position)), (.triangle, bytes(index)), (.bone, bytes(bone)), (.weight, bytes(weight)),
            (.zone, bytes(zone)), (.muscle, bytes(muscle)), (.openIndex, bytes(openIndex)), (.openPosition, bytes(openPosition)),
            (.restJoint, bytes(bind)),
            (.correctionTable, bytes(table)), (.correctionIndex, bytes(correctionIndex)), (.correctionShape, bytes(correctionShape)),
            (.correctionMap, bytes(map)),
            (.neighbourStart, bytes(starts(near))), (.neighbour, bytes(near.flatMap { $0 })),
            (.faceStart, bytes(starts(faces))), (.face, bytes(faces.flatMap { $0 })),
            (.swellTable, bytes(swellTable)), (.swellIndex, bytes(swellIndex)), (.swellDirection, bytes(swellDirection)),
            (.tautTable, bytes(tautTable)), (.tautIndex, bytes(lists[0].index + lists[1].index)),
            (.tautStrength, bytes(lists[0].strength + lists[1].strength)),
        ]
        return BodyFileLayout.write(sections, kind: kind.rawValue, vertices: v, triangles: t, scale: scale, distance: distance)
    }
}
