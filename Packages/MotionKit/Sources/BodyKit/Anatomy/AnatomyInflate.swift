/// Raw DEFLATE (RFC 1951), for the pictures of the Anatomy files. Foundation on Linux has no unpacker, and one own way
/// for every platform keeps the tests on the code that runs on the phone.
enum AnatomyInflate {
    /// Lengths and distances: base value and number of extra bits.
    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537,
                                       2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]
    private static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    private static let lengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    private struct Bits {
        let bytes: UnsafeBufferPointer<UInt8>
        var at = 0, held = 0
        var buffer: UInt64 = 0
        mutating func fill() {
            while held <= 56, at < bytes.count {
                buffer |= UInt64(bytes[at]) << held
                at += 1; held += 8
            }
        }
        mutating func take(_ n: Int) throws -> Int {
            if held < n { fill() }
            guard held >= n else { throw BodyFileError("packed data ends early") }
            let v = Int(truncatingIfNeeded: buffer) & ((1 << n) - 1)
            buffer >>= n; held -= n
            return v
        }
    }

    /// One table for all codes up to 15 bits: symbol << 4 | length, looked up with the next bits as they come.
    private struct Codes {
        var table: [UInt16]
        var longest: Int
        init(_ lengths: ArraySlice<Int>) throws {
            let longest = lengths.max() ?? 0
            var count = [Int](repeating: 0, count: 16), next = [Int](repeating: 0, count: 16)
            for l in lengths { count[l] += 1 }
            var code = 0
            count[0] = 0
            for l in 1..<16 {
                code = (code + count[l - 1]) << 1
                next[l] = code
                guard code + count[l] <= 1 << l else { throw BodyFileError("packed data has a broken code") }
            }
            var table = [UInt16](repeating: 0, count: 1 << longest)
            for (symbol, length) in lengths.enumerated() where length > 0 {
                var c = next[length], turned = 0
                next[length] += 1
                for _ in 0..<length { turned = turned << 1 | (c & 1); c >>= 1 }
                for i in stride(from: turned, to: table.count, by: 1 << length) { table[i] = UInt16(symbol << 4 | length) }
            }
            self.table = table; self.longest = longest
        }
        @inline(__always) func read(_ bits: inout Bits) throws -> Int {
            if bits.held < longest { bits.fill() }
            let entry = Int(table[Int(truncatingIfNeeded: bits.buffer) & (table.count - 1)]), length = entry & 15
            guard length > 0, length <= bits.held else { throw BodyFileError("packed data is broken") }
            bits.buffer >>= length; bits.held -= length
            return entry >> 4
        }
    }

    /// `count`: the length of the plain data, which the caller knows; anything else is an error.
    static func inflate(_ data: UnsafeRawBufferPointer, count: Int) throws -> [UInt8] {
        var bits = Bits(bytes: data.bindMemory(to: UInt8.self))
        var out = [UInt8](repeating: 0, count: count), n = 0
        var last = false
        while !last {
            last = try bits.take(1) == 1
            let kind = try bits.take(2)
            if kind == 0 {
                _ = try bits.take(bits.held % 8)
                let length = try bits.take(16), other = try bits.take(16)
                guard length ^ other == 0xffff, n + length <= count else { throw BodyFileError("packed data is broken") }
                for _ in 0..<length { out[n] = UInt8(try bits.take(8)); n += 1 }
                continue
            }
            let lengths: Codes, distances: Codes
            if kind == 1 {
                var l = [Int](repeating: 8, count: 288)
                for i in 144..<256 { l[i] = 9 }
                for i in 256..<280 { l[i] = 7 }
                lengths = try Codes(l[...]); distances = try Codes([Int](repeating: 5, count: 30)[...])
            } else if kind == 2 {
                let literals = try bits.take(5) + 257, far = try bits.take(5) + 1, used = try bits.take(4) + 4
                var first = [Int](repeating: 0, count: 19)
                for i in 0..<used { first[lengthOrder[i]] = try bits.take(3) }
                let codes = try Codes(first[...])
                var all: [Int] = []
                while all.count < literals + far {
                    let s = try codes.read(&bits)
                    if s < 16 { all.append(s); continue }
                    var value = 0, times = 0
                    if s == 16 {
                        guard let before = all.last else { throw BodyFileError("packed data is broken") }
                        value = before; times = try bits.take(2) + 3
                    } else if s == 17 { times = try bits.take(3) + 3 } else { times = try bits.take(7) + 11 }
                    all += repeatElement(value, count: times)
                }
                guard all.count == literals + far else { throw BodyFileError("packed data is broken") }
                lengths = try Codes(all[0..<literals]); distances = try Codes(all[literals...])
            } else {
                throw BodyFileError("packed data is broken")
            }
            while true {
                let s = try lengths.read(&bits)
                if s < 256 {
                    guard n < count else { throw BodyFileError("packed data is too long") }
                    out[n] = UInt8(s); n += 1
                    continue
                }
                if s == 256 { break }
                guard s - 257 < lengthBase.count else { throw BodyFileError("packed data is broken") }
                let length = try lengthBase[s - 257] + bits.take(lengthExtra[s - 257])
                let d = try distances.read(&bits)
                guard d < distanceBase.count else { throw BodyFileError("packed data is broken") }
                let distance = try distanceBase[d] + bits.take(distanceExtra[d])
                guard distance <= n, n + length <= count else { throw BodyFileError("packed data is broken") }
                out.withUnsafeMutableBufferPointer { o in
                    for i in n..<n + length { o[i] = o[i - distance] }
                }
                n += length
            }
        }
        guard n == count else { throw BodyFileError("packed data is too short") }
        return out
    }
}
