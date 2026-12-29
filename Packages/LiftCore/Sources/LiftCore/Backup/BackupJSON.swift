import Foundation

// The JSON writer of the backup.
//
// `JSONEncoder` leaves details of its text to the platform and its version: the order of sorted
// keys, the spacing of pretty printing, how numbers are written and whether `/` is escaped. A backup
// must be byte-identical for the same content wherever it is written, so the backup is written by
// this small encoder instead. It builds a tree from any `Encodable` value and prints it with fixed
// rules:
//
// - Object keys are sorted by their UTF-8 bytes.
// - Indentation is two spaces, one member or element per line, `"key": value`, and one line feed at
//   the end of the text. Empty containers are `{}` and `[]`.
// - Strings are UTF-8. Only `"`, `\` and the control characters below U+0020 are escaped, so Hebrew
//   text and `/` stay readable.
// - Integers are written in decimal. Floating-point numbers use Swift's shortest text that reads back
//   to the same value (`42.5`, `40.0`, `1e-05`). Non-finite numbers are an error.
// - Dates are written by `BackupDate`.
//
// Reading does not need a counterpart: `JSONDecoder` accepts this text on every platform.

/// A node of the JSON tree built by ``BackupTreeEncoder``. Containers are classes because the
/// `Encoder` protocol hands out containers that are filled after they were attached to their parent.
class BackupJSONNode {}

/// A scalar whose JSON text is already final.
final class BackupJSONScalar: BackupJSONNode {
    let literal: String

    init(literal: String) {
        self.literal = literal
    }

    static var null: BackupJSONScalar { BackupJSONScalar(literal: "null") }

    static func bool(_ value: Bool) -> BackupJSONScalar {
        BackupJSONScalar(literal: value ? "true" : "false")
    }

    static func string(_ value: String) -> BackupJSONScalar {
        BackupJSONScalar(literal: BackupJSONWriter.quoted(value))
    }

    static func integer<Value: BinaryInteger>(_ value: Value) -> BackupJSONScalar {
        BackupJSONScalar(literal: String(value))
    }

    static func floatingPoint<Value: BinaryFloatingPoint & CustomStringConvertible>(
        _ value: Value,
        path: [any CodingKey]
    ) throws -> BackupJSONScalar {
        guard value.isFinite else {
            throw EncodingError.invalidValue(
                value,
                EncodingError.Context(codingPath: path, debugDescription: "JSON cannot hold \(value)")
            )
        }
        return BackupJSONScalar(literal: value.description)
    }
}

/// A JSON array under construction.
final class BackupJSONArray: BackupJSONNode {
    var elements: [BackupJSONNode] = []
}

/// A JSON object under construction.
final class BackupJSONObject: BackupJSONNode {
    var members: [String: BackupJSONNode] = [:]
}

/// The place of a value that a `superEncoder()` writes later.
final class BackupJSONDeferred: BackupJSONNode {
    let encoder: BackupTreeEncoder

    init(encoder: BackupTreeEncoder) {
        self.encoder = encoder
    }
}

/// The coding key of an array element.
struct BackupIndexKey: CodingKey {
    let index: Int

    init(_ index: Int) {
        self.index = index
    }

    init?(intValue: Int) {
        self.index = intValue
    }

    init?(stringValue: String) {
        return nil
    }

    var intValue: Int? { index }
    var stringValue: String { "Index \(index)" }
}

/// An `Encoder` that builds a ``BackupJSONNode`` tree.
final class BackupTreeEncoder: Encoder {
    let codingPath: [any CodingKey]
    let userInfo: [CodingUserInfoKey: Any] = [:]
    /// What the encoded value wrote; `nil` when it wrote nothing.
    var node: BackupJSONNode?

    init(codingPath: [any CodingKey] = []) {
        self.codingPath = codingPath
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        let object: BackupJSONObject
        if let existing = node as? BackupJSONObject {
            object = existing
        } else {
            object = BackupJSONObject()
            node = object
        }
        return KeyedEncodingContainer(BackupKeyedContainer<Key>(object: object, codingPath: codingPath))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        let array: BackupJSONArray
        if let existing = node as? BackupJSONArray {
            array = existing
        } else {
            array = BackupJSONArray()
            node = array
        }
        return BackupUnkeyedContainer(array: array, codingPath: codingPath)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        BackupSingleValueContainer(encoder: self)
    }

    /// The tree of any encodable value. Dates take the backup format; everything else encodes itself.
    static func box<Value: Encodable>(_ value: Value, path: [any CodingKey]) throws -> BackupJSONNode {
        if let date = value as? Date {
            guard let text = BackupDate.string(from: date) else {
                throw EncodingError.invalidValue(
                    date,
                    EncodingError.Context(
                        codingPath: path,
                        debugDescription: "The date is outside the years 0000 to 9999"
                    )
                )
            }
            return BackupJSONScalar.string(text)
        }
        if let url = value as? URL {
            return BackupJSONScalar.string(url.absoluteString)
        }
        let encoder = BackupTreeEncoder(codingPath: path)
        try value.encode(to: encoder)
        return encoder.node ?? BackupJSONObject()
    }
}

/// The keyed container of ``BackupTreeEncoder``.
struct BackupKeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let object: BackupJSONObject
    let codingPath: [any CodingKey]

    private func set(_ node: BackupJSONNode, _ key: Key) {
        object.members[key.stringValue] = node
    }

    mutating func encodeNil(forKey key: Key) throws { set(BackupJSONScalar.null, key) }
    mutating func encode(_ value: Bool, forKey key: Key) throws { set(BackupJSONScalar.bool(value), key) }
    mutating func encode(_ value: String, forKey key: Key) throws { set(BackupJSONScalar.string(value), key) }
    mutating func encode(_ value: Double, forKey key: Key) throws {
        set(try BackupJSONScalar.floatingPoint(value, path: codingPath + [key]), key)
    }
    mutating func encode(_ value: Float, forKey key: Key) throws {
        set(try BackupJSONScalar.floatingPoint(value, path: codingPath + [key]), key)
    }
    mutating func encode(_ value: Int, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: Int8, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: Int16, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: Int32, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: Int64, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: UInt, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: UInt8, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: UInt16, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: UInt32, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }
    mutating func encode(_ value: UInt64, forKey key: Key) throws { set(BackupJSONScalar.integer(value), key) }

    mutating func encode<Value: Encodable>(_ value: Value, forKey key: Key) throws {
        set(try BackupTreeEncoder.box(value, path: codingPath + [key]), key)
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy keyType: NestedKey.Type,
        forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        let child = BackupJSONObject()
        set(child, key)
        return KeyedEncodingContainer(
            BackupKeyedContainer<NestedKey>(object: child, codingPath: codingPath + [key])
        )
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let child = BackupJSONArray()
        set(child, key)
        return BackupUnkeyedContainer(array: child, codingPath: codingPath + [key])
    }

    mutating func superEncoder() -> any Encoder {
        let encoder = BackupTreeEncoder(codingPath: codingPath)
        object.members["super"] = BackupJSONDeferred(encoder: encoder)
        return encoder
    }

    mutating func superEncoder(forKey key: Key) -> any Encoder {
        let encoder = BackupTreeEncoder(codingPath: codingPath + [key])
        set(BackupJSONDeferred(encoder: encoder), key)
        return encoder
    }
}

/// The unkeyed container of ``BackupTreeEncoder``.
struct BackupUnkeyedContainer: UnkeyedEncodingContainer {
    let array: BackupJSONArray
    let codingPath: [any CodingKey]

    var count: Int { array.elements.count }

    private var elementPath: [any CodingKey] { codingPath + [BackupIndexKey(count)] }

    private func append(_ node: BackupJSONNode) {
        array.elements.append(node)
    }

    mutating func encodeNil() throws { append(BackupJSONScalar.null) }
    mutating func encode(_ value: Bool) throws { append(BackupJSONScalar.bool(value)) }
    mutating func encode(_ value: String) throws { append(BackupJSONScalar.string(value)) }
    mutating func encode(_ value: Double) throws {
        append(try BackupJSONScalar.floatingPoint(value, path: elementPath))
    }
    mutating func encode(_ value: Float) throws {
        append(try BackupJSONScalar.floatingPoint(value, path: elementPath))
    }
    mutating func encode(_ value: Int) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: Int8) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: Int16) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: Int32) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: Int64) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: UInt) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: UInt8) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: UInt16) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: UInt32) throws { append(BackupJSONScalar.integer(value)) }
    mutating func encode(_ value: UInt64) throws { append(BackupJSONScalar.integer(value)) }

    mutating func encode<Value: Encodable>(_ value: Value) throws {
        append(try BackupTreeEncoder.box(value, path: elementPath))
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy keyType: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        let path = elementPath
        let child = BackupJSONObject()
        append(child)
        return KeyedEncodingContainer(BackupKeyedContainer<NestedKey>(object: child, codingPath: path))
    }

    mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
        let path = elementPath
        let child = BackupJSONArray()
        append(child)
        return BackupUnkeyedContainer(array: child, codingPath: path)
    }

    mutating func superEncoder() -> any Encoder {
        let encoder = BackupTreeEncoder(codingPath: elementPath)
        append(BackupJSONDeferred(encoder: encoder))
        return encoder
    }
}

/// The single-value container of ``BackupTreeEncoder``.
struct BackupSingleValueContainer: SingleValueEncodingContainer {
    let encoder: BackupTreeEncoder

    var codingPath: [any CodingKey] { encoder.codingPath }

    mutating func encodeNil() throws { encoder.node = BackupJSONScalar.null }
    mutating func encode(_ value: Bool) throws { encoder.node = BackupJSONScalar.bool(value) }
    mutating func encode(_ value: String) throws { encoder.node = BackupJSONScalar.string(value) }
    mutating func encode(_ value: Double) throws {
        encoder.node = try BackupJSONScalar.floatingPoint(value, path: codingPath)
    }
    mutating func encode(_ value: Float) throws {
        encoder.node = try BackupJSONScalar.floatingPoint(value, path: codingPath)
    }
    mutating func encode(_ value: Int) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: Int8) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: Int16) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: Int32) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: Int64) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: UInt) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: UInt8) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: UInt16) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: UInt32) throws { encoder.node = BackupJSONScalar.integer(value) }
    mutating func encode(_ value: UInt64) throws { encoder.node = BackupJSONScalar.integer(value) }

    mutating func encode<Value: Encodable>(_ value: Value) throws {
        encoder.node = try BackupTreeEncoder.box(value, path: codingPath)
    }
}

/// Prints a ``BackupJSONNode`` tree with the fixed rules listed at the top of this file.
enum BackupJSONWriter {
    /// The stable, pretty-printed JSON text of any encodable value, ending in one line feed.
    static func text<Value: Encodable>(for value: Value) throws -> String {
        let root = try BackupTreeEncoder.box(value, path: [])
        var output = ""
        write(root, depth: 0, into: &output)
        output += "\n"
        return output
    }

    /// `string` as a JSON string literal, quotes included.
    static func quoted(_ string: String) -> String {
        var output = "\""
        output.reserveCapacity(string.utf8.count + 2)
        // Unicode scalars, not characters: "\r\n" is one character but two escapes.
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": output += "\\\""
            case "\\": output += "\\\\"
            case "\n": output += "\\n"
            case "\r": output += "\\r"
            case "\t": output += "\\t"
            case "\u{08}": output += "\\b"
            case "\u{0C}": output += "\\f"
            default:
                if scalar.value < 0x20 {
                    let hex = String(scalar.value, radix: 16)
                    output += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        output += "\""
        return output
    }

    private static func write(_ node: BackupJSONNode, depth: Int, into output: inout String) {
        switch node {
        case let scalar as BackupJSONScalar:
            output += scalar.literal
        case let array as BackupJSONArray:
            guard !array.elements.isEmpty else {
                output += "[]"
                return
            }
            output += "[\n"
            for (offset, element) in array.elements.enumerated() {
                indent(depth + 1, into: &output)
                write(element, depth: depth + 1, into: &output)
                output += offset == array.elements.count - 1 ? "\n" : ",\n"
            }
            indent(depth, into: &output)
            output += "]"
        case let object as BackupJSONObject:
            guard !object.members.isEmpty else {
                output += "{}"
                return
            }
            let keys = object.members.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
            output += "{\n"
            for (offset, key) in keys.enumerated() {
                indent(depth + 1, into: &output)
                output += quoted(key)
                output += ": "
                if let member = object.members[key] {
                    write(member, depth: depth + 1, into: &output)
                }
                output += offset == keys.count - 1 ? "\n" : ",\n"
            }
            indent(depth, into: &output)
            output += "}"
        case let deferred as BackupJSONDeferred:
            write(deferred.encoder.node ?? BackupJSONObject(), depth: depth, into: &output)
        default:
            output += "null"
        }
    }

    private static func indent(_ depth: Int, into output: inout String) {
        for _ in 0..<depth { output += "  " }
    }
}
