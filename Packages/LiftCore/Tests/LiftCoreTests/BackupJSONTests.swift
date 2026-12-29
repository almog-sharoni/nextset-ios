import Foundation
import Testing
@testable import LiftCore

/// A value that exercises every container call of the tree encoder.
private struct ContainerShowcase: Encodable {
    private enum Keys: String, CodingKey {
        case nothing, nested, list, parent, flag
    }

    private enum NestedKeys: String, CodingKey {
        case inner
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encodeNil(forKey: .nothing)
        try container.encode(true, forKey: .flag)
        var nested = container.nestedContainer(keyedBy: NestedKeys.self, forKey: .nested)
        try nested.encode("value", forKey: .inner)
        var list = container.nestedUnkeyedContainer(forKey: .list)
        try list.encode(1)
        try list.encodeNil()
        var innerList = list.nestedUnkeyedContainer()
        try innerList.encode("a")
        var innerObject = list.nestedContainer(keyedBy: NestedKeys.self)
        try innerObject.encode(2.5, forKey: .inner)
        try [1, 2].encode(to: list.superEncoder())
        try "from super".encode(to: container.superEncoder(forKey: .parent))
        try ["k": "v"].encode(to: container.superEncoder())
    }
}

private struct AllNumbers: Encodable {
    var int = -7
    var int8: Int8 = -8
    var int16: Int16 = 16
    var int32: Int32 = -32
    var int64: Int64 = .min
    var uint: UInt = 7
    var uint8: UInt8 = 255
    var uint16: UInt16 = 16
    var uint32: UInt32 = 32
    var uint64: UInt64 = .max
    var float: Float = 0.5
    var double = 42.5
}

private struct Empty: Encodable {
    func encode(to encoder: any Encoder) throws {}
}

@Suite("Backup: JSON writer")
struct BackupJSONWriterTests {
    @Test func layoutIsFixed() throws {
        struct Sample: Encodable {
            var name = "Synthetic"
            var count = 3
            var weight: Double? = 42.5
            var missing: Int?
            var tags = ["a", "b"]
            var none: [Int] = []
            var map: [String: Int] = [:]
        }
        let expected = """
        {
          "count": 3,
          "map": {},
          "name": "Synthetic",
          "none": [],
          "tags": [
            "a",
            "b"
          ],
          "weight": 42.5
        }

        """
        #expect(try BackupJSONWriter.text(for: Sample()) == expected)
    }

    @Test func keysAreSortedByUTF8Bytes() throws {
        let text = try BackupJSONWriter.text(for: ["b": 1, "B": 2, "a": 3, "é": 4, "10": 5, "9": 6, "ab": 7, "א": 8, "": 9])
        let keys = text.split(separator: "\n").compactMap { line -> String? in
            guard let start = line.firstIndex(of: "\""), let end = line.lastIndex(of: "\""), start != end else { return nil }
            return String(line[line.index(after: start)..<end])
        }
        #expect(keys == ["", "10", "9", "B", "a", "ab", "b", "é", "א"])
    }

    @Test func insertionOrderOfADictionaryDoesNotMatter() throws {
        var forward: [String: Int] = [:]
        var backward: [String: Int] = [:]
        for number in 0..<200 { forward["key\(number)"] = number }
        for number in (0..<200).reversed() { backward["key\(number)"] = number }
        #expect(try BackupJSONWriter.text(for: forward) == BackupJSONWriter.text(for: backward))
    }

    @Test(arguments: [
        ("plain", "\"plain\""),
        ("", "\"\""),
        ("say \"hi\"", "\"say \\\"hi\\\"\""),
        ("back\\slash", "\"back\\\\slash\""),
        ("line\nbreak", "\"line\\nbreak\""),
        ("carriage\rreturn", "\"carriage\\rreturn\""),
        ("windows\r\nbreak", "\"windows\\r\\nbreak\""),
        ("tab\there", "\"tab\\there\""),
        ("bell\u{07}", "\"bell\\u0007\""),
        ("null\u{00}char", "\"null\\u0000char\""),
        ("unit\u{1F}", "\"unit\\u001f\""),
        ("back\u{08}space", "\"back\\bspace\""),
        ("form\u{0C}feed", "\"form\\ffeed\""),
        ("אימון טוב", "\"אימון טוב\""),
        ("a/b", "\"a/b\""),
        ("45° press 💪", "\"45° press 💪\""),
        ("del\u{7F}", "\"del\u{7F}\""),
    ])
    func stringEscaping(value: String, expected: String) throws {
        #expect(BackupJSONWriter.quoted(value) == expected)
        // And Foundation reads the literal back to the same string.
        let decoded = try JSONDecoder().decode([String].self, from: Data("[\(expected)]".utf8))
        #expect(decoded == [value])
    }

    @Test func numbersAreWrittenInFull() throws {
        let expected = """
        {
          "double": 42.5,
          "float": 0.5,
          "int": -7,
          "int16": 16,
          "int32": -32,
          "int64": -9223372036854775808,
          "int8": -8,
          "uint": 7,
          "uint16": 16,
          "uint32": 32,
          "uint64": 18446744073709551615,
          "uint8": 255
        }

        """
        #expect(try BackupJSONWriter.text(for: AllNumbers()) == expected)
    }

    @Test(arguments: [
        (40.0, "40.0"),
        (42.5, "42.5"),
        (0.1, "0.1"),
        (-0.25, "-0.25"),
        (92.4, "92.4"),
        (1.25, "1.25"),
        (0.0, "0.0"),
        (1e-7, "1e-07"),
        (1e21, "1e+21"),
        (123_456_789.125, "123456789.125"),
        (Double.leastNonzeroMagnitude, "5e-324"),
        (Double.greatestFiniteMagnitude, "1.7976931348623157e+308"),
    ])
    func doublesUseTheShortestExactText(value: Double, expected: String) throws {
        let text = try BackupJSONWriter.text(for: [value])
        #expect(text == "[\n  \(expected)\n]\n")
        #expect(try JSONDecoder().decode([Double].self, from: Data(text.utf8)) == [value])
    }

    @Test func nonFiniteNumbersAreRefusedWithTheirPath() {
        for value in [Double.nan, .infinity, -.infinity] {
            do {
                _ = try BackupJSONWriter.text(for: ["a": [1.0, value]])
                Issue.record("\(value) must not be written")
            } catch let EncodingError.invalidValue(_, context) {
                #expect(BackupCoder.pathText(context.codingPath) == "a[1]")
            } catch {
                Issue.record("unexpected error \(error)")
            }
        }
        #expect(throws: EncodingError.self) { _ = try BackupJSONWriter.text(for: Float.nan) }
    }

    @Test func everyContainerKindIsSupported() throws {
        let expected = """
        {
          "flag": true,
          "list": [
            1,
            null,
            [
              "a"
            ],
            {
              "inner": 2.5
            },
            [
              1,
              2
            ]
          ],
          "nested": {
            "inner": "value"
          },
          "nothing": null,
          "parent": "from super",
          "super": {
            "k": "v"
          }
        }

        """
        #expect(try BackupJSONWriter.text(for: ContainerShowcase()) == expected)
    }

    @Test func topLevelScalarsAndEmptyValues() throws {
        #expect(try BackupJSONWriter.text(for: "x") == "\"x\"\n")
        #expect(try BackupJSONWriter.text(for: 5) == "5\n")
        #expect(try BackupJSONWriter.text(for: true) == "true\n")
        #expect(try BackupJSONWriter.text(for: Int?.none) == "null\n")
        #expect(try BackupJSONWriter.text(for: [Int]()) == "[]\n")
        #expect(try BackupJSONWriter.text(for: [String: Int]()) == "{}\n")
        #expect(try BackupJSONWriter.text(for: Empty()) == "{}\n")
        #expect(try BackupJSONWriter.text(for: [[Int]]([[], [1]])) == "[\n  [],\n  [\n    1\n  ]\n]\n")
    }

    @Test func datesUUIDsAndURLsAreStrings() throws {
        struct Sample: Encodable {
            var id = Fixed.uuid(7)
            var at = Fixed.now
            var link = URL(string: "https://example.com/a/b?c=d")
        }
        let expected = """
        {
          "at": "2026-05-28T20:26:40.000Z",
          "id": "00000000-0000-0000-0000-000000000007",
          "link": "https://example.com/a/b?c=d"
        }

        """
        #expect(try BackupJSONWriter.text(for: Sample()) == expected)
    }

    @Test func dateOutOfRangeIsRefused() {
        #expect(throws: EncodingError.self) {
            _ = try BackupJSONWriter.text(for: [Date(timeIntervalSinceReferenceDate: .infinity)])
        }
    }

    @Test func recordsMatchFoundationsEncoding() throws {
        // The tree encoder must produce the same JSON value as JSONEncoder for every record type.
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = BackupDate.encodingStrategy
        func same<Value: Encodable>(_ value: Value) throws -> Bool {
            let ours = try JSONSerialization.jsonObject(with: Data(BackupJSONWriter.text(for: value).utf8))
            let theirs = try JSONSerialization.jsonObject(with: encoder.encode(value))
            return (ours as? NSDictionary) == (theirs as? NSDictionary)
        }
        #expect(try same(Fixtures.fullWorkout()))
        #expect(try same(Fixtures.fullPlan()))
        #expect(try same(Fixtures.fullExercise()))
        #expect(try same(Fixtures.fullBodyMeasurement()))
        #expect(try same(Fixtures.fullDailyNutrition()))
        #expect(try same(Fixtures.fullSavedFood()))
        #expect(try same(Fixtures.fullGoal()))
        #expect(try same(BackupFixtures.smallDocument()))
    }
}
