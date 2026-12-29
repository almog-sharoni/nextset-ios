import Foundation

// Internal helpers shared by the hand-written `init(from:)` of the LiftCore value types.
// They keep the tolerant-decoding policy readable: `require` for keys that must exist,
// `optional` for optional fields, `decode(_:or:)` for fields that have a neutral default.

extension KeyedDecodingContainer {
    /// Decodes a value that must be present. Throws `DecodingError.keyNotFound` when the key is
    /// missing and `DecodingError.valueNotFound` when it is `null`.
    func require<T: Decodable>(_ key: Key) throws -> T {
        try decode(T.self, forKey: key)
    }

    /// Decodes an optional value: a missing key and an explicit `null` both give `nil`.
    func optional<T: Decodable>(_ key: Key) throws -> T? {
        try decodeIfPresent(T.self, forKey: key)
    }

    /// Decodes a value that has a neutral default: a missing key and an explicit `null` both give
    /// `fallback`. A value of the wrong type still throws.
    func decode<T: Decodable>(_ key: Key, or fallback: @autoclosure () -> T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? fallback()
    }
}

extension Sequence {
    /// Returns the elements sorted by `key`, keeping the original relative order of elements whose
    /// keys are equal (a guaranteed stable sort).
    func stableSorted<Key: Comparable>(by key: (Element) -> Key) -> [Element] {
        enumerated()
            .sorted { lhs, rhs in
                let lhsKey = key(lhs.element)
                let rhsKey = key(rhs.element)
                return lhsKey == rhsKey ? lhs.offset < rhs.offset : lhsKey < rhsKey
            }
            .map(\.element)
    }
}
