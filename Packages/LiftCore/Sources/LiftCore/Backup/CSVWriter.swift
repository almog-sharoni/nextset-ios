import Foundation

/// How the lines of a CSV text end.
public enum CSVLineEnding: String, Hashable, Sendable, CaseIterable {
    /// Carriage return and line feed, as RFC 4180 asks for. The default.
    case crlf = "\r\n"
    /// A single line feed.
    case lf = "\n"
}

/// Writes comma-separated values as described by RFC 4180.
///
/// A field is put in double quotes when it contains a comma, a double quote, a carriage return or a
/// line feed, or when it starts or ends with a space or a tab; a double quote inside is doubled. Any
/// other field, Hebrew text included, is written as it is. Nothing is added to or removed from a
/// value, so a spreadsheet may read a cell that starts with `=`, `+`, `-` or `@` as a formula.
public enum CSVWriter {
    /// The UTF-8 byte order mark. Excel needs it at the start of a file to read UTF-8 (and with it
    /// Hebrew) correctly.
    public static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// One field, quoted when RFC 4180 requires it.
    /// - Parameter value: The text of the cell. An empty string gives an empty cell.
    public static func field(_ value: String) -> String {
        guard needsQuotes(value) else { return value }
        // Unicode scalars, not characters: a quote followed by a combining mark is one character
        // and would otherwise not be found.
        var quoted = String.UnicodeScalarView()
        quoted.append("\"")
        for scalar in value.unicodeScalars {
            if scalar == "\"" { quoted.append("\"") }
            quoted.append(scalar)
        }
        quoted.append("\"")
        return String(quoted)
    }

    /// One record: the fields joined by commas, without a line ending.
    /// - Parameter fields: The cells of the row, in order.
    public static func row(_ fields: [String]) -> String {
        fields.map(field).joined(separator: ",")
    }

    /// A whole CSV text. Every row, the last one included, ends with `lineEnding`.
    /// - Parameters:
    ///   - rows: The rows, each a list of cells.
    ///   - lineEnding: The line ending; CRLF by default.
    public static func text(rows: [[String]], lineEnding: CSVLineEnding = .crlf) -> String {
        var output = ""
        for fields in rows {
            output += row(fields)
            output += lineEnding.rawValue
        }
        return output
    }

    /// A whole CSV file as UTF-8 bytes.
    /// - Parameters:
    ///   - rows: The rows, each a list of cells.
    ///   - lineEnding: The line ending; CRLF by default.
    ///   - includeByteOrderMark: Start the file with the UTF-8 byte order mark so that Excel reads
    ///     Hebrew correctly; `true` by default.
    public static func data(
        rows: [[String]],
        lineEnding: CSVLineEnding = .crlf,
        includeByteOrderMark: Bool = true
    ) -> Data {
        var data = Data()
        if includeByteOrderMark {
            data.append(contentsOf: byteOrderMark)
        }
        data.append(contentsOf: Array(text(rows: rows, lineEnding: lineEnding).utf8))
        return data
    }

    private static func needsQuotes(_ value: String) -> Bool {
        var first: Unicode.Scalar?
        var last: Unicode.Scalar?
        // Unicode scalars, not characters: "\r\n" is a single character.
        for scalar in value.unicodeScalars {
            if scalar == "," || scalar == "\"" || scalar == "\r" || scalar == "\n" { return true }
            if first == nil { first = scalar }
            last = scalar
        }
        return first == " " || first == "\t" || last == " " || last == "\t"
    }
}
