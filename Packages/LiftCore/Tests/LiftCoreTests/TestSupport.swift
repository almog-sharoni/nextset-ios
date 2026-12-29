import Foundation
import Testing
@testable import LiftCore

/// JSON helpers shared by the LiftCore tests.
enum TestJSON {
    /// An encoder configured like the backup: ISO-8601 dates and sorted keys.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    /// A decoder matching ``encoder()``.
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Encodes `value` to a JSON string with ISO-8601 dates and sorted keys.
    static func string<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try encoder().encode(value), as: UTF8.self)
    }

    /// Decodes `type` from a JSON string with ISO-8601 dates.
    static func decode<T: Decodable>(_ type: T.Type, from json: String) throws -> T {
        try decoder().decode(type, from: Data(json.utf8))
    }

    /// Decodes `type` from a JSON object given as a dictionary.
    static func decode<T: Decodable>(_ type: T.Type, from object: [String: Any]) throws -> T {
        try decoder().decode(type, from: JSONSerialization.data(withJSONObject: object))
    }

    /// Encodes and decodes `value` with ISO-8601 dates.
    static func roundTrip<T: Codable>(_ value: T) throws -> T {
        try decoder().decode(T.self, from: encoder().encode(value))
    }

    /// Encodes and decodes `value` with Foundation's default coders (dates as seconds).
    static func roundTripDefaultCoders<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    /// The encoded form of `value` as a JSON object.
    static func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        let any = try JSONSerialization.jsonObject(with: encoder().encode(value))
        return try #require(any as? [String: Any])
    }

    /// The sorted top-level keys of the encoded form of `value`.
    static func keys<T: Encodable>(_ value: T) throws -> [String] {
        try object(value).keys.sorted()
    }
}

/// Deterministic identifiers and instants for fixtures.
enum Fixed {
    /// 2026-05-28T20:26:40Z, a whole second so that ISO-8601 round trips are exact.
    static let now = Date(timeIntervalSince1970: 1_780_000_000)

    /// `now` plus `seconds`.
    static func time(_ seconds: TimeInterval) -> Date { now.addingTimeInterval(seconds) }

    /// A stable UUID whose last group is `number`.
    static func uuid(_ number: Int) -> UUID {
        let tail = String(number)
        let padded = String(repeating: "0", count: 12 - tail.count) + tail
        return UUID(uuidString: "00000000-0000-0000-0000-\(padded)")!
    }

    /// The ISO-8601 text of `now`, for hand-written JSON.
    static let nowISO = "2026-05-28T20:26:40Z"
}

/// Checks, for a record type, that `minimal` (which must hold only the required keys) decodes, and
/// that removing any one of its keys makes decoding throw. Together this pins exactly which keys
/// are required.
func expectExactlyRequired<T: Decodable>(
    _ type: T.Type,
    minimal: [String: Any],
    sourceLocation: SourceLocation = #_sourceLocation
) {
    #expect(throws: Never.self, sourceLocation: sourceLocation) {
        _ = try TestJSON.decode(type, from: minimal)
    }
    for key in minimal.keys.sorted() {
        var object = minimal
        object.removeValue(forKey: key)
        #expect(
            throws: DecodingError.self,
            "decoding \(T.self) without \"\(key)\" must throw",
            sourceLocation: sourceLocation
        ) {
            _ = try TestJSON.decode(type, from: object)
        }
    }
}

/// Compile-time check that a type is `Sendable`.
func requireSendable<T: Sendable>(_: T.Type) {}
