import Foundation

// MARK: - BackupError

/// Why a backup could not be read or written.
///
/// The cases tell the user-facing reasons apart; the texts inside (`reason`, `path`) are English
/// diagnostics for a log or a detail line, not for translation.
public enum BackupError: Error, Hashable, Sendable {
    /// The data is not JSON at all (wrong file, truncated file, empty file).
    case invalidJSON(reason: String)
    /// The data is JSON but has no whole-number `schemaVersion` at its top level, so it is not a
    /// NextSet backup.
    case missingSchemaVersion
    /// `schemaVersion` is smaller than 1.
    case invalidSchemaVersion(found: Int)
    /// The backup was written by a newer version of the app. `supported` is the newest version this
    /// app reads; the user has to update the app to restore the file.
    case unsupportedSchemaVersion(found: Int, supported: Int)
    /// A value in the backup is missing or has the wrong type. `path` names the place, for example
    /// `workouts[3].exercises[0].sets[2].reps`.
    case malformed(path: String, reason: String)
    /// A value cannot be written as JSON (a number that is not finite, a date outside the years
    /// 0000 to 9999). `path` names the place.
    case unencodable(path: String, reason: String)
}

extension BackupError: CustomStringConvertible {
    /// A one-line English description for logs.
    public var description: String {
        switch self {
        case let .invalidJSON(reason):
            "The file is not valid JSON: \(reason)"
        case .missingSchemaVersion:
            "The file is not a NextSet backup: it has no schemaVersion."
        case let .invalidSchemaVersion(found):
            "The backup has an invalid schemaVersion (\(found))."
        case let .unsupportedSchemaVersion(found, supported):
            "The backup uses format version \(found); this app reads versions up to \(supported)."
        case let .malformed(path, reason):
            path.isEmpty ? "The backup cannot be read: \(reason)" : "The backup cannot be read at \(path): \(reason)"
        case let .unencodable(path, reason):
            path.isEmpty ? "The backup cannot be written: \(reason)" : "The backup cannot be written at \(path): \(reason)"
        }
    }
}

// MARK: - BackupCoder

/// Writes and reads the JSON backup file.
///
/// **Writing** gives stable text: the document is put in normal form
/// (``BackupDocument/canonicalized()``), object keys are sorted, the text is pretty printed with fixed
/// rules and dates keep their fractions of a second (``BackupDate``). The same records always give
/// the same bytes, whatever order they came out of the database in and whatever platform writes
/// them. Exporting, restoring into an empty store and exporting again gives the same bytes, apart
/// from `exportedAt`.
///
/// **Reading** tolerates unknown keys, missing arrays and unknown enum values (older and newer
/// versions of the app), and refuses a file whose `schemaVersion` is newer than
/// ``BackupDocument/currentSchemaVersion`` with ``BackupError/unsupportedSchemaVersion(found:supported:)``.
public enum BackupCoder {
    /// The UTF-8 byte order mark. Never written to a backup, skipped when reading one.
    static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// Writes a backup document as stable, pretty-printed UTF-8 JSON.
    ///
    /// - Parameter document: The document to write. It is canonicalized first.
    /// - Returns: The bytes of the file (no byte order mark, one line feed at the end).
    /// - Throws: ``BackupError/invalidSchemaVersion(found:)`` or
    ///   ``BackupError/unsupportedSchemaVersion(found:supported:)`` when `schemaVersion` is not one
    ///   this app writes, and ``BackupError/unencodable(path:reason:)`` for a value JSON cannot hold.
    public static func encode(_ document: BackupDocument) throws(BackupError) -> Data {
        Data(try encodeToString(document).utf8)
    }

    /// Writes a backup document as stable, pretty-printed JSON text. See ``encode(_:)``.
    public static func encodeToString(_ document: BackupDocument) throws(BackupError) -> String {
        try check(schemaVersion: document.schemaVersion)
        do {
            return try BackupJSONWriter.text(for: document.canonicalized())
        } catch let EncodingError.invalidValue(_, context) {
            throw BackupError.unencodable(path: pathText(context.codingPath), reason: context.debugDescription)
        } catch {
            throw BackupError.unencodable(path: "", reason: String(describing: error))
        }
    }

    /// Reads a backup document.
    ///
    /// The document is returned as written in the file; it is not canonicalized (``MergePlan`` does
    /// that itself).
    ///
    /// - Parameter data: The bytes of the file, UTF-8, with or without a byte order mark.
    /// - Returns: The decoded document.
    /// - Throws: A ``BackupError`` that says whether the file is not JSON, not a backup, from a newer
    ///   version of the app, or damaged (with the place of the damage).
    public static func decode(_ data: Data) throws(BackupError) -> BackupDocument {
        let json = data.starts(with: byteOrderMark) ? data.dropFirst(byteOrderMark.count) : data
        let bytes = Data(json)

        let header: Header
        do {
            header = try JSONDecoder().decode(Header.self, from: bytes)
        } catch let DecodingError.dataCorrupted(context) where context.codingPath.isEmpty {
            throw BackupError.invalidJSON(reason: describe(context))
        } catch {
            // Valid JSON whose top level is not an object.
            throw BackupError.missingSchemaVersion
        }
        guard let schemaVersion = header.schemaVersion else {
            throw BackupError.missingSchemaVersion
        }
        try check(schemaVersion: schemaVersion)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = BackupDate.decodingStrategy
        do {
            // Version 1 is the only version so far. Steps that bring an older version up to the
            // current one belong here, before the document is returned.
            return try decoder.decode(BackupDocument.self, from: bytes)
        } catch let error as DecodingError {
            throw malformed(error)
        } catch {
            throw BackupError.malformed(path: "", reason: String(describing: error))
        }
    }

    /// Reads a backup document from JSON text. Same rules and errors as reading from `Data`.
    public static func decode(_ text: String) throws(BackupError) -> BackupDocument {
        try decode(Data(text.utf8))
    }

    // MARK: Internals

    /// Only what is needed to decide whether the rest can be read.
    private struct Header: Decodable {
        let schemaVersion: Int?

        private enum CodingKeys: String, CodingKey {
            case schemaVersion
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            schemaVersion = try? container.decode(Int.self, forKey: .schemaVersion)
        }
    }

    private static func check(schemaVersion: Int) throws(BackupError) {
        guard schemaVersion >= 1 else {
            throw BackupError.invalidSchemaVersion(found: schemaVersion)
        }
        guard schemaVersion <= BackupDocument.currentSchemaVersion else {
            throw BackupError.unsupportedSchemaVersion(
                found: schemaVersion,
                supported: BackupDocument.currentSchemaVersion
            )
        }
    }

    private static func malformed(_ error: DecodingError) -> BackupError {
        switch error {
        case let .keyNotFound(key, context):
            return .malformed(
                path: pathText(context.codingPath + [key]),
                reason: "The required key \"\(key.stringValue)\" is missing"
            )
        case let .valueNotFound(_, context):
            return .malformed(path: pathText(context.codingPath), reason: describe(context))
        case let .typeMismatch(_, context):
            return .malformed(path: pathText(context.codingPath), reason: describe(context))
        case let .dataCorrupted(context):
            return .malformed(path: pathText(context.codingPath), reason: describe(context))
        @unknown default:
            return .malformed(path: "", reason: String(describing: error))
        }
    }

    private static func describe(_ context: DecodingError.Context) -> String {
        guard let underlying = context.underlyingError else { return context.debugDescription }
        return context.debugDescription + " (" + String(describing: underlying) + ")"
    }

    /// A coding path as text: `workouts[3].exercises[0].sets[2].reps`.
    static func pathText(_ path: [any CodingKey]) -> String {
        var text = ""
        for key in path {
            if let index = key.intValue {
                text += "[\(index)]"
            } else {
                if !text.isEmpty { text += "." }
                text += key.stringValue
            }
        }
        return text
    }
}
