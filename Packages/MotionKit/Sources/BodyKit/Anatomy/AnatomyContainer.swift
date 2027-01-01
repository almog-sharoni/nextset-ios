import Foundation

/// The frame of `.nsanat` and `.nshead`: magic, uint32 version, 10 numbers, uint32 count, then per section a four-letter
/// tag, offset, stored length and plain length; every section starts on a multiple of 16 (docs/ANATOMY_LAYOUT.md).
struct AnatomyContainer: Sendable {
    static let headerBytes = 52
    let data: Data
    let numbers: [UInt32]
    private let sections: [String: (range: Range<Int>, plain: Int)]

    init(_ data: Data, magic: String) throws {
        let data = Data(data)  // offsets from 0
        func u32(_ at: Int) throws -> UInt32 {
            guard at >= 0, at + 4 <= data.count else { throw BodyFileError("the file ends early") }
            return data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self)) }
        }
        guard data.count >= Self.headerBytes, Array(data.prefix(4)) == Array(magic.utf8) else { throw BodyFileError("not a \(magic) file") }
        guard try u32(4) == 1 else { throw BodyFileError("unknown version") }
        numbers = try (0..<10).map { try u32(8 + $0 * 4) }
        let count = Int(try u32(48))
        guard count <= 64 else { throw BodyFileError("impossible sizes") }
        var found: [String: (Range<Int>, Int)] = [:]
        for i in 0..<count {
            let at = Self.headerBytes + i * 16
            let offset = Int(try u32(at + 4)), stored = Int(try u32(at + 8)), plain = Int(try u32(at + 12))
            let tag = String(decoding: data[at..<at + 4], as: UTF8.self)
            guard offset % 16 == 0, offset + stored <= data.count, plain <= 1 << 26 else { throw BodyFileError("section \(tag) is broken") }
            found[tag] = (offset..<offset + stored, plain)
        }
        self.data = data
        sections = found
    }

    private func section(_ tag: String) throws -> (range: Range<Int>, plain: Int) {
        guard let s = sections[tag] else { throw BodyFileError("section \(tag) is missing") }
        return s
    }

    func array<T: BitwiseCopyable>(_ tag: String, of: T.Type, count: Int) throws -> [T] {
        let r = try section(tag).range
        guard r.count == count * MemoryLayout<T>.stride else { throw BodyFileError("section \(tag) has the wrong length") }
        return [T](unsafeUninitializedCapacity: count) { buffer, filled in
            data.withUnsafeBytes { raw in
                UnsafeMutableRawBufferPointer(buffer).copyMemory(from: UnsafeRawBufferPointer(rebasing: raw[r]))
            }
            filled = count
        }
    }

    func text(_ tag: String) throws -> String { String(decoding: data[try section(tag).range], as: UTF8.self) }

    /// A packed picture: `planes` of `width` x `height` bytes, each byte stored minus the one above it.
    func planes(_ tag: String, planes: Int, width: Int, height: Int) throws -> [UInt8] {
        let s = try section(tag), count = planes * width * height
        guard s.plain == count else { throw BodyFileError("section \(tag) has the wrong length") }
        var out = try data.withUnsafeBytes { try AnatomyInflate.inflate(UnsafeRawBufferPointer(rebasing: $0[s.range]), count: count) }
        out.withUnsafeMutableBufferPointer { p in
            for k in 0..<planes {
                for y in 1..<max(height, 1) {
                    let row = (k * height + y) * width
                    for x in 0..<width { p[row + x] &+= p[row - width + x] }
                }
            }
        }
        return out
    }

    /// Planes laid side by side as `channels` bytes per pixel; a channel without a plane is 255.
    static func interleave(_ planes: [UInt8], count: Int, channels: Int) -> Data {
        let pixels = planes.count / count
        var out = Data(repeating: 255, count: pixels * channels)
        out.withUnsafeMutableBytes { raw in
            let o = raw.bindMemory(to: UInt8.self)
            for c in 0..<count { for i in 0..<pixels { o[i * channels + c] = planes[c * pixels + i] } }
        }
        return out
    }
}
