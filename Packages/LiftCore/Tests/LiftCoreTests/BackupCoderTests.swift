import Foundation
import Testing
@testable import LiftCore

/// The parsed JSON of a document, for looking at what was really written.
private func jsonObject(_ document: BackupDocument) throws -> [String: Any] {
    let data = try BackupCoder.encode(document)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

/// A document with one workout that has one exercise with the given sets.
private func document(sets: [SetRecord], exerciseNotes: String = "", workoutNotes: String = "") -> BackupDocument {
    BackupDocument(
        exportedAt: Fixed.now,
        appVersion: "synthetic",
        contents: BackupContents(workouts: [
            WorkoutRecord(
                id: Fixed.uuid(1),
                name: "Synthetic",
                colorHex: "#000000",
                startedAt: Fixed.time(0),
                status: .done,
                notes: workoutNotes,
                exercises: [
                    WorkoutExerciseRecord(
                        id: Fixed.uuid(2),
                        exerciseID: Fixed.uuid(3),
                        order: 0,
                        notes: exerciseNotes,
                        plannedSets: 3,
                        repMin: 8,
                        repMax: 12,
                        restSeconds: 120,
                        stepKg: 2.5,
                        isFromPlan: false,
                        sets: sets,
                        updatedAt: Fixed.time(1)
                    ),
                ],
                updatedAt: Fixed.time(2)
            ),
        ])
    )
}

/// The error thrown by `body`, which must be a `BackupError`.
private func backupError(_ body: () throws -> Void) -> BackupError? {
    do {
        try body()
        return nil
    } catch let error as BackupError {
        return error
    } catch {
        Issue.record("not a BackupError: \(error)")
        return nil
    }
}

private let minimalHeader = #""schemaVersion": 1, "exportedAt": "2026-05-28T20:26:40.000Z""#

@Suite("Backup: coder")
struct BackupCoderTests {
    // MARK: Writing

    @Test func smallDocumentIsWrittenExactlyLikeThis() throws {
        let expected = """
        {
          "appVersion": "synthetic 1.0 (1)",
          "bodyMeasurements": [
            {
              "date": "2026-05-28T20:27:30.000Z",
              "id": "00000000-0000-0000-0000-000000000800",
              "isApproximate": true,
              "kind": "weight",
              "note": "",
              "updatedAt": "2026-05-28T20:27:40.000Z",
              "value": 92.4
            }
          ],
          "cardio": [
            {
              "date": "2026-05-29T21:26:40.000Z",
              "id": "00000000-0000-0000-0000-000000000301",
              "minutes": 30.0,
              "notes": "",
              "type": "walk",
              "updatedAt": "2026-05-29T21:28:20.000Z"
            }
          ],
          "dailyNutrition": [
            {
              "dayKey": "2026-05-28",
              "id": "00000000-0000-0000-0000-000000000820",
              "items": [
                {
                  "id": "00000000-0000-0000-0000-000000000810",
                  "loggedAt": "2026-05-28T20:35:00.000Z",
                  "name": "Synthetic shake",
                  "proteinGrams": 24.0,
                  "updatedAt": "2026-05-28T20:35:00.000Z"
                }
              ],
              "steps": 9000,
              "updatedAt": "2026-05-28T20:36:40.000Z"
            }
          ],
          "exercises": [
            {
              "equipment": "machine",
              "id": "00000000-0000-0000-0000-000000000500",
              "isArchived": false,
              "isCustom": false,
              "isFloorExercise": false,
              "loadType": "total",
              "muscleGroup": "chest",
              "name": "Synthetic Press",
              "neverSuggest": false,
              "repMax": 12,
              "repMin": 10,
              "restSeconds": 150,
              "stepKg": 2.5,
              "updatedAt": "2026-05-28T20:26:41.000Z"
            }
          ],
          "exportedAt": "2026-05-28T23:13:20.000Z",
          "goals": [
            {
              "id": "00000000-0000-0000-0000-000000000840",
              "targetMaxKg": 86.0,
              "targetMinKg": 84.0,
              "updatedAt": "2026-05-28T20:26:48.000Z"
            }
          ],
          "plans": [
            {
              "days": [
                {
                  "colorHex": "#C8202F",
                  "id": "00000000-0000-0000-0000-000000000600",
                  "items": [
                    {
                      "exerciseID": "00000000-0000-0000-0000-000000000500",
                      "id": "00000000-0000-0000-0000-000000000700",
                      "order": 0,
                      "plannedSets": 3,
                      "updatedAt": "2026-05-28T20:26:42.000Z"
                    }
                  ],
                  "name": "Day A",
                  "sortOrder": 0,
                  "updatedAt": "2026-05-28T20:26:43.000Z",
                  "weekday": 1
                }
              ],
              "id": "00000000-0000-0000-0000-000000000003",
              "isActive": true,
              "name": "Synthetic Plan",
              "sortOrder": 0,
              "updatedAt": "2026-05-28T20:26:44.000Z"
            }
          ],
          "savedFoods": [
            {
              "id": "00000000-0000-0000-0000-000000000830",
              "name": "Synthetic shake",
              "proteinGrams": 24.0,
              "updatedAt": "2026-05-28T20:26:47.000Z"
            }
          ],
          "schemaVersion": 1,
          "settings": {
            "weightUnit": "kg"
          },
          "workouts": [
            {
              "cardio": [
                {
                  "date": "2026-05-28T21:16:40.000Z",
                  "id": "00000000-0000-0000-0000-000000000300",
                  "minutes": 10.0,
                  "notes": "",
                  "type": "treadmill",
                  "updatedAt": "2026-05-28T21:26:40.000Z",
                  "workoutID": "00000000-0000-0000-0000-000000000001"
                }
              ],
              "colorHex": "#C8202F",
              "endedAt": "2026-05-28T21:28:20.000Z",
              "exercises": [
                {
                  "exerciseID": "00000000-0000-0000-0000-000000000500",
                  "id": "00000000-0000-0000-0000-000000000200",
                  "isFromPlan": true,
                  "notes": "",
                  "order": 0,
                  "plannedSets": 3,
                  "repMax": 12,
                  "repMin": 10,
                  "restSeconds": 150,
                  "sets": [
                    {
                      "completedAt": "2026-05-28T20:30:00.000Z",
                      "id": "00000000-0000-0000-0000-000000000101",
                      "order": 0,
                      "reps": 12,
                      "rir": 2.5,
                      "type": "working",
                      "updatedAt": "2026-05-28T20:30:00.000Z",
                      "weightKg": 40.0
                    },
                    {
                      "completedAt": "2026-05-28T20:33:20.000Z",
                      "id": "00000000-0000-0000-0000-000000000102",
                      "order": 1,
                      "reps": 10,
                      "type": "working",
                      "updatedAt": "2026-05-28T20:33:20.000Z",
                      "weightKg": 42.5
                    }
                  ],
                  "stepKg": 2.5,
                  "updatedAt": "2026-05-28T20:33:20.000Z"
                }
              ],
              "id": "00000000-0000-0000-0000-000000000001",
              "isDeload": false,
              "name": "Day A",
              "notFeelingWell": false,
              "notes": "אימון סינתטי",
              "planDayID": "00000000-0000-0000-0000-000000000600",
              "startedAt": "2026-05-28T20:28:20.000Z",
              "status": "done",
              "updatedAt": "2026-05-28T21:28:20.000Z"
            }
          ]
        }

        """
        #expect(try BackupCoder.encodeToString(BackupFixtures.smallDocument()) == expected)
    }

    @Test func emptyDocumentWritesEveryKey() throws {
        let expected = """
        {
          "appVersion": "",
          "bodyMeasurements": [],
          "cardio": [],
          "dailyNutrition": [],
          "exercises": [],
          "exportedAt": "2026-05-28T20:26:40.000Z",
          "goals": [],
          "plans": [],
          "savedFoods": [],
          "schemaVersion": 1,
          "settings": {},
          "workouts": []
        }

        """
        #expect(try BackupCoder.encodeToString(BackupDocument(exportedAt: Fixed.now, appVersion: "")) == expected)
    }

    @Test func outputIsByteStable() throws {
        let document = BackupFixtures.largeDocument()
        let first = try BackupCoder.encode(document)
        let second = try BackupCoder.encode(document)
        let fresh = try BackupCoder.encode(BackupFixtures.largeDocument())
        #expect(first == second)
        #expect(first == fresh)
        #expect(first.count > 1_000_000)
    }

    @Test(arguments: [1, 2, 3, 4, 5] as [UInt64])
    func outputDoesNotDependOnTheOrderOfTheRecords(seed: UInt64) throws {
        let document = BackupFixtures.largeDocument(workoutCount: 40)
        var random = SyntheticRandom(seed: seed)
        var shuffled = document
        shuffled.contents = document.contents.shuffled(using: &random)
        #expect(shuffled != document)
        #expect(try BackupCoder.encode(shuffled) == BackupCoder.encode(document))
    }

    @Test func writingWhatWasReadGivesTheSameBytes() throws {
        let first = try BackupCoder.encode(BackupFixtures.largeDocument())
        let second = try BackupCoder.encode(try BackupCoder.decode(first))
        #expect(first == second)
    }

    @Test func twoExportsDifferOnlyInTheExportedAtLine() throws {
        var document = BackupFixtures.largeDocument(workoutCount: 20)
        let first = try BackupCoder.encodeToString(document).split(separator: "\n", omittingEmptySubsequences: false)
        document.exportedAt = document.exportedAt.addingTimeInterval(86_400.5)
        let second = try BackupCoder.encodeToString(document).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(first.count == second.count)
        let different = zip(first, second).filter { $0 != $1 }
        #expect(different.count == 1)
        #expect(different.first?.0.contains("\"exportedAt\"") == true)
    }

    @Test func fileHasNoByteOrderMarkNoTabsAndOneFinalLineFeed() throws {
        let data = try BackupCoder.encode(BackupFixtures.largeDocument(workoutCount: 20))
        #expect(!data.starts(with: [0xEF, 0xBB, 0xBF]))
        #expect(data.first == UInt8(ascii: "{"))
        #expect(data.last == UInt8(ascii: "\n"))
        #expect(data.dropLast().last == UInt8(ascii: "}"))
        // Line breaks and tabs inside notes are escaped, so the raw bytes never contain them.
        #expect(!data.contains(UInt8(ascii: "\r")))
        #expect(!data.contains(UInt8(ascii: "\t")))
        #expect(String(data: data, encoding: .utf8) != nil)
    }

    @Test func topLevelKeysAreTheDocumentedOnes() throws {
        let object = try jsonObject(BackupFixtures.smallDocument())
        #expect(object.keys.sorted() == [
            "appVersion", "bodyMeasurements", "cardio", "dailyNutrition", "exercises", "exportedAt",
            "goals", "plans", "savedFoods", "schemaVersion", "settings", "workouts",
        ])
        #expect(object["schemaVersion"] as? Int == 1)
    }

    @Test func hebrewIsWrittenAsItIs() throws {
        let text = try BackupCoder.encodeToString(document(sets: [], exerciseNotes: "הערה, עם \"מרכאות\"", workoutNotes: "אימון טוב"))
        #expect(text.contains("\"notes\": \"אימון טוב\""))
        #expect(text.contains("\"notes\": \"הערה, עם \\\"מרכאות\\\"\""))
        #expect(!text.contains("\\u05"))
    }

    @Test func theExampleInTheFormatDocumentIsWhatTheCoderWrites() throws {
        // docs/IMPORT_FORMAT.md at the repository root; skipped when the package is used on its own.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        guard let text = try? String(contentsOf: root.appendingPathComponent("docs/IMPORT_FORMAT.md"), encoding: .utf8) else {
            return
        }
        let opening = try #require(text.range(of: "```json\n"))
        let closing = try #require(text.range(of: "\n```", range: opening.upperBound..<text.endIndex))
        let example = String(text[opening.upperBound..<closing.lowerBound]) + "\n"
        let document = try BackupCoder.decode(example)
        #expect(document.contents.count(of: .set) == 2)
        #expect(document.contents.allSets.map(\.rir) == [2.5, nil])
        #expect(document.bodyMeasurements.first?.isApproximate == true)
        #expect(try BackupCoder.encodeToString(document) == example)
        // The smallest file the document names.
        #expect(try BackupCoder.decode(#"{"schemaVersion": 1, "exportedAt": "2026-05-28T21:00:00Z"}"#).contents.isEmpty)
    }

    // MARK: Round trip

    @Test func largeDocumentRoundTrips() throws {
        let document = BackupFixtures.largeDocument()
        #expect(document.contents.count(of: .set) > 2000)
        #expect(document.contents.count(of: .workout) == 150)
        let decoded = try BackupCoder.decode(try BackupCoder.encode(document))
        #expect(decoded == document.canonicalized())
        #expect(decoded.schemaVersion == 1)
        #expect(decoded.exportedAt == document.exportedAt)
        #expect(decoded.appVersion == document.appVersion)
        #expect(decoded.settings == document.settings)
        for entity in MergeEntity.allCases {
            #expect(decoded.contents.count(of: entity) == document.contents.count(of: entity), "\(entity)")
        }
    }

    @Test func everySetSurvivesTheFile() throws {
        let document = BackupFixtures.largeDocument()
        let decoded = try BackupCoder.decode(try BackupCoder.encode(document))
        let original = Dictionary(uniqueKeysWithValues: document.contents.allSets.map { ($0.id, $0) })
        let restored = decoded.contents.allSets
        #expect(restored.count == original.count)
        var mismatches = 0
        for set in restored {
            guard let before = original[set.id] else {
                mismatches += 1
                continue
            }
            let same = set.order == before.order && set.type == before.type && set.weightKg == before.weightKg
                && set.reps == before.reps && set.rir == before.rir
                && set.completedAt?.timeIntervalSinceReferenceDate.bitPattern
                    == before.completedAt?.timeIntervalSinceReferenceDate.bitPattern
                && set.updatedAt.timeIntervalSinceReferenceDate.bitPattern
                    == before.updatedAt.timeIntervalSinceReferenceDate.bitPattern
            if !same { mismatches += 1 }
        }
        #expect(mismatches == 0)
        // The synthetic data really has the awkward cases.
        #expect(original.values.contains { $0.rir == nil })
        #expect(original.values.contains { $0.weightKg == nil })
        #expect(original.values.contains { $0.reps == nil })
        #expect(original.values.contains { $0.completedAt == nil })
        #expect(original.values.contains { $0.rir == 2.5 })
    }

    @Test func setsStayWithTheirExerciseAndWorkout() throws {
        let document = BackupFixtures.largeDocument()
        let decoded = try BackupCoder.decode(try BackupCoder.encode(document))
        func owners(_ contents: BackupContents) -> [UUID: [UUID]] {
            var result: [UUID: [UUID]] = [:]
            for workout in contents.workouts {
                for exercise in workout.exercises {
                    for set in exercise.sets {
                        result[set.id] = [workout.id, exercise.id, exercise.exerciseID]
                    }
                }
            }
            return result
        }
        #expect(owners(decoded.contents) == owners(document.contents))
    }

    @Test func blankRIRIsLeftOutOfTheFileAndStaysBlank() throws {
        let blank = SetRecord(id: Fixed.uuid(10), order: 0, weightKg: 40, reps: 10, rir: nil, updatedAt: Fixed.now)
        let zero = SetRecord(id: Fixed.uuid(11), order: 1, weightKg: 40, reps: 10, rir: 0, updatedAt: Fixed.now)
        let source = document(sets: [blank, zero])
        let object = try jsonObject(source)
        let workouts = try #require(object["workouts"] as? [[String: Any]])
        let exercises = try #require(workouts.first?["exercises"] as? [[String: Any]])
        let sets = try #require(exercises.first?["sets"] as? [[String: Any]])
        #expect(sets.count == 2)
        #expect(sets[0]["rir"] == nil)
        #expect(!sets[0].keys.contains("rir"))
        #expect(sets[1]["rir"] as? Double == 0)

        let decoded = try BackupCoder.decode(try BackupCoder.encode(source))
        #expect(decoded.contents.allSets.map(\.rir) == [nil, 0])
        #expect(!(try BackupCoder.encodeToString(source)).contains("null"))
    }

    @Test func everyBlankNumberStaysBlank() throws {
        let empty = SetRecord(id: Fixed.uuid(10), order: 0, weightKg: nil, reps: nil, rir: nil, completedAt: nil, updatedAt: Fixed.now)
        let decoded = try BackupCoder.decode(try BackupCoder.encode(document(sets: [empty])))
        let set = try #require(decoded.contents.allSets.first)
        #expect(set.weightKg == nil)
        #expect(set.reps == nil)
        #expect(set.rir == nil)
        #expect(set.completedAt == nil)
        #expect(set == empty)
    }

    @Test(arguments: [0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4])
    func rirValuesSurviveExactly(rir: Double) throws {
        let set = SetRecord(id: Fixed.uuid(10), order: 0, weightKg: 42.5, reps: 10, rir: rir, updatedAt: Fixed.now)
        let decoded = try BackupCoder.decode(try BackupCoder.encode(document(sets: [set])))
        #expect(decoded.contents.allSets.first?.rir == rir)
    }

    @Test func approximateMeasurementsStayApproximate() throws {
        let source = BackupDocument(
            exportedAt: Fixed.now,
            appVersion: "synthetic",
            contents: BackupContents(bodyMeasurements: [
                BodyMeasurementRecord(id: Fixed.uuid(1), date: Fixed.time(1), kind: .weight, value: 92, isApproximate: true, note: "בערך", updatedAt: Fixed.now),
                BodyMeasurementRecord(id: Fixed.uuid(2), date: Fixed.time(2), kind: .weight, value: 91.7, isApproximate: false, updatedAt: Fixed.now),
            ])
        )
        let decoded = try BackupCoder.decode(try BackupCoder.encode(source))
        #expect(decoded.bodyMeasurements.map(\.isApproximate) == [true, false])
        #expect(decoded.bodyMeasurements.map(\.value) == [92, 91.7])
        #expect(decoded.bodyMeasurements.first?.note == "בערך")
    }

    @Test func notesSurviveCharacterForCharacter() throws {
        for note in BackupFixtures.awkwardNotes + ["\u{0}\u{1}\u{1F}", "e\u{301} vs \u{E9}", "\u{200F}rtl mark", "👨‍👩‍👧 family"] {
            let decoded = try BackupCoder.decode(try BackupCoder.encode(document(sets: [], exerciseNotes: note, workoutNotes: note)))
            let workout = try #require(decoded.workouts.first)
            #expect(Array(workout.notes.unicodeScalars) == Array(note.unicodeScalars))
            #expect(Array((workout.exercises.first?.notes ?? "?").unicodeScalars) == Array(note.unicodeScalars))
        }
    }

    @Test func settingsRoundTripAndAreSorted() throws {
        var source = BackupDocument(exportedAt: Fixed.now, appVersion: "synthetic")
        source.settings = ["b": "2", "a": "1", "שפה": "עברית", "empty": "", "A": "x"]
        let text = try BackupCoder.encodeToString(source)
        #expect(try BackupCoder.decode(text).settings == source.settings)
        let expected = """
          "settings": {
            "A": "x",
            "a": "1",
            "b": "2",
            "empty": "",
            "שפה": "עברית"
          },
        """
        #expect(text.contains(expected))
    }

    @Test func decodedDocumentKeepsTheOrderOfTheFile() throws {
        let text = """
        {\(minimalHeader), "savedFoods": [
          {"id": "\(Fixed.uuid(2).uuidString)", "name": "B", "updatedAt": "2026-05-28T20:26:40Z"},
          {"id": "\(Fixed.uuid(1).uuidString)", "name": "A", "updatedAt": "2026-05-28T20:26:40Z"}
        ]}
        """
        let decoded = try BackupCoder.decode(text)
        #expect(decoded.savedFoods.map(\.name) == ["B", "A"])
        #expect(decoded.canonicalized().savedFoods.map(\.name) == ["A", "B"])
    }

    // MARK: Reading other versions

    @Test func minimalFileDecodesWithEverythingEmpty() throws {
        let decoded = try BackupCoder.decode("{\(minimalHeader)}")
        #expect(decoded.schemaVersion == 1)
        #expect(decoded.exportedAt == Fixed.now)
        #expect(decoded.appVersion == "")
        #expect(decoded.contents.isEmpty)
        #expect(decoded.contents == BackupContents())
    }

    @Test func nullArraysAndSettingsDecodeAsEmpty() throws {
        let decoded = try BackupCoder.decode("""
        {\(minimalHeader), "appVersion": null, "exercises": null, "plans": null, "workouts": null,
         "cardio": null, "bodyMeasurements": null, "dailyNutrition": null, "savedFoods": null,
         "goals": null, "settings": null}
        """)
        #expect(decoded.contents.isEmpty)
        #expect(decoded.appVersion == "")
    }

    @Test func unknownKeysAreIgnoredAtEveryLevel() throws {
        let source = BackupFixtures.smallDocument()
        var object = try jsonObject(source)
        object["futureTopLevel"] = ["a": 1]
        object["photos"] = [["id": "x"]]
        var workouts = try #require(object["workouts"] as? [[String: Any]])
        workouts[0]["futureWorkoutField"] = "x"
        var exercises = try #require(workouts[0]["exercises"] as? [[String: Any]])
        exercises[0]["tempo"] = "3-1-1"
        var sets = try #require(exercises[0]["sets"] as? [[String: Any]])
        sets[0]["velocity"] = 0.4
        sets[0]["nested"] = ["deep": [1, 2, 3]]
        exercises[0]["sets"] = sets
        workouts[0]["exercises"] = exercises
        object["workouts"] = workouts
        var plans = try #require(object["plans"] as? [[String: Any]])
        plans[0]["futurePlanField"] = true
        object["plans"] = plans
        let data = try JSONSerialization.data(withJSONObject: object)
        #expect(try BackupCoder.decode(data) == source.canonicalized())
    }

    @Test func recordsWithOnlyTheirRequiredFieldsDecode() throws {
        // What an older version, or a hand-made converter, might write: only the essentials.
        let stamp = "\"updatedAt\": \"2026-05-28T20:26:40Z\""
        let decoded = try BackupCoder.decode("""
        {\(minimalHeader), "workouts": [{
          "id": "\(Fixed.uuid(1).uuidString)",
          "startedAt": "2026-05-28T20:26:40Z",
          \(stamp),
          "exercises": [{
            "id": "\(Fixed.uuid(2).uuidString)",
            "exerciseID": "\(Fixed.uuid(3).uuidString)",
            "plannedSets": 3, "repMin": 10, "repMax": 12, "restSeconds": 150, "stepKg": 2.5,
            \(stamp),
            "sets": [{"id": "\(Fixed.uuid(4).uuidString)", "weightKg": 40, "reps": 12, \(stamp)}]
          }]
        }]}
        """)
        let workout = try #require(decoded.workouts.first)
        #expect(workout.name == "")
        #expect(workout.notes == "")
        #expect(workout.endedAt == nil)
        #expect(workout.cardio.isEmpty)
        let set = try #require(decoded.contents.allSets.first)
        #expect(set.weightKg == 40)
        #expect(set.reps == 12)
        #expect(set.rir == nil)
        #expect(set.completedAt == nil)
        #expect(set.type == .working)
        // And what is written back holds no invented RIR.
        #expect(!(try BackupCoder.encodeToString(decoded)).contains("\"rir\""))
    }

    @Test func aRecordWithoutUpdatedAtIsMalformed() {
        let error = backupError {
            _ = try BackupCoder.decode("{\(minimalHeader), \"savedFoods\": [{\"id\": \"\(Fixed.uuid(1).uuidString)\", \"name\": \"A\"}]}")
        }
        guard case let .malformed(path, _) = error else {
            Issue.record("expected malformed, got \(String(describing: error))")
            return
        }
        #expect(path == "savedFoods[0].updatedAt")
    }

    @Test func unknownEnumValuesDoNotFailTheFile() throws {
        var object = try jsonObject(BackupFixtures.smallDocument())
        var exercises = try #require(object["exercises"] as? [[String: Any]])
        exercises[0]["equipment"] = "hoverboard"
        exercises[0]["muscleGroup"] = "wings"
        object["exercises"] = exercises
        let decoded = try BackupCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.exercises.count == 1)
        #expect(decoded.exercises.first?.name == "Synthetic Press")
    }

    @Test func datesWithOffsetsAndWithoutFractionsAreRead() throws {
        let decoded = try BackupCoder.decode("""
        {"schemaVersion": 1, "exportedAt": "2026-05-28T23:26:40+03:00", "savedFoods": [
          {"id": "\(Fixed.uuid(1).uuidString)", "name": "A", "updatedAt": "2026-05-28T20:26:40.123456Z"}
        ]}
        """)
        #expect(decoded.exportedAt == Fixed.now)
        #expect(decoded.savedFoods.first?.updatedAt == BackupDate.date(from: "2026-05-28T20:26:40.123456Z"))
    }

    @Test func byteOrderMarkIsSkipped() throws {
        let plain = try BackupCoder.encode(BackupFixtures.smallDocument())
        let withMark = Data([0xEF, 0xBB, 0xBF]) + plain
        #expect(try BackupCoder.decode(withMark) == BackupCoder.decode(plain))
    }

    @Test func textAndDataDecodeTheSame() throws {
        let text = try BackupCoder.encodeToString(BackupFixtures.smallDocument())
        #expect(try BackupCoder.decode(text) == BackupCoder.decode(Data(text.utf8)))
        #expect(try BackupCoder.encode(BackupFixtures.smallDocument()) == Data(text.utf8))
    }

    @Test func duplicateRecordsInAFileAreTolerated() throws {
        var source = BackupFixtures.smallDocument()
        var object = try jsonObject(source)
        var foods = try #require(object["savedFoods"] as? [[String: Any]])
        foods.append(foods[0])
        object["savedFoods"] = foods
        let decoded = try BackupCoder.decode(try JSONSerialization.data(withJSONObject: object))
        #expect(decoded.savedFoods.count == 2)
        source = source.canonicalized()
        #expect(decoded.canonicalized() == source)
    }

    // MARK: Errors

    @Test func newerSchemaVersionIsRefusedWithATypedError() {
        let error = backupError { _ = try BackupCoder.decode(#"{"schemaVersion": 2, "exportedAt": "2026-05-28T20:26:40.000Z"}"#) }
        #expect(error == .unsupportedSchemaVersion(found: 2, supported: 1))
        #expect(BackupDocument.currentSchemaVersion == 1)
    }

    @Test func newerSchemaVersionIsRefusedBeforeAnythingElseIsRead() {
        // A future format may change every other key; the version check must come first.
        let error = backupError {
            _ = try BackupCoder.decode(#"{"schemaVersion": 99, "exportedAt": 12345, "workouts": "moved elsewhere", "exercises": {"a": 1}}"#)
        }
        #expect(error == .unsupportedSchemaVersion(found: 99, supported: BackupDocument.currentSchemaVersion))
    }

    @Test(arguments: [0, -1, -100])
    func schemaVersionBelowOneIsInvalid(version: Int) {
        let error = backupError { _ = try BackupCoder.decode("{\"schemaVersion\": \(version), \"exportedAt\": \"2026-05-28T20:26:40Z\"}") }
        #expect(error == .invalidSchemaVersion(found: version))
    }

    @Test(arguments: [
        #"{"exportedAt": "2026-05-28T20:26:40Z"}"#,
        #"{}"#,
        #"{"schemaVersion": "1", "exportedAt": "2026-05-28T20:26:40Z"}"#,
        #"{"schemaVersion": null}"#,
        #"{"schemaVersion": 1.5}"#,
        #"{"schemaVersion": true}"#,
        #"{"schemaVersion": [1]}"#,
        #"[]"#,
        #"[{"schemaVersion": 1}]"#,
        #""schemaVersion""#,
        #"42"#,
    ])
    func jsonWithoutASchemaVersionIsNotABackup(text: String) {
        #expect(backupError { _ = try BackupCoder.decode(text) } == .missingSchemaVersion)
    }

    @Test(arguments: [
        "",
        "   ",
        "not json",
        "{",
        #"{"schemaVersion": 1, "exportedAt": "2026-05-28T20:26:40Z""#,
        #"{"schemaVersion": 1,, }"#,
        "Workout date,Workout,Exercise\r\n2026-05-28T20:26:40,Day A,Press\r\n",
    ])
    func textThatIsNotJSONIsReportedAsSuch(text: String) {
        guard case .invalidJSON = backupError({ _ = try BackupCoder.decode(text) }) else {
            Issue.record("expected invalidJSON for \(text)")
            return
        }
    }

    @Test func truncatedFileIsNotJSON() throws {
        let data = try BackupCoder.encode(BackupFixtures.smallDocument())
        for length in [1, 10, data.count / 2, data.count - 3] {
            guard case .invalidJSON = backupError({ _ = try BackupCoder.decode(data.prefix(length)) }) else {
                Issue.record("expected invalidJSON for the first \(length) bytes")
                continue
            }
        }
    }

    @Test func aFileWithoutMovementIDsRestoresAndWritesNone() throws {
        let text = """
        {\(minimalHeader), "exercises": [{"id": "\(Fixed.uuid(1))", "updatedAt": "2026-05-28T20:26:40.000Z",
         "name": "Synthetic Row", "repMin": 8, "repMax": 12, "stepKg": 2.5, "restSeconds": 90}]}
        """
        let decoded = try BackupCoder.decode(Data(text.utf8))
        #expect(decoded.contents.exercises.map(\.movementID) == [nil])
        let written = String(decoding: try BackupCoder.encode(decoded), as: UTF8.self)
        #expect(!written.contains("movementID"))
    }

    @Test func aMovementIDSurvivesTheRoundTripEvenWhenItIsUnknown() throws {
        var exercise = Fixtures.fullExercise()
        exercise.movementID = "from-a-later-version"
        let file = BackupDocument(exportedAt: Fixed.now, appVersion: "synthetic", contents: BackupContents(exercises: [exercise]))
        #expect(try BackupCoder.decode(BackupCoder.encode(file)).contents.exercises == [exercise])
    }

    @Test func missingExportedAtIsMalformed() {
        guard case let .malformed(path, _) = backupError({ _ = try BackupCoder.decode(#"{"schemaVersion": 1}"#) }) else {
            Issue.record("expected malformed")
            return
        }
        #expect(path == "exportedAt")
    }

    @Test(arguments: [
        ("startedAt", "\"2026-05-28\"", "workouts[0].startedAt"),
        ("startedAt", "\"yesterday\"", "workouts[0].startedAt"),
        ("startedAt", "1780000000", "workouts[0].startedAt"),
        ("id", "\"not-a-uuid\"", "workouts[0].id"),
        ("id", "7", "workouts[0].id"),
        ("exercises", "{}", "workouts[0].exercises"),
        ("exercises", "[1]", "workouts[0].exercises[0]"),
    ])
    func badValuesAreReportedWithTheirPath(key: String, value: String, expectedPath: String) throws {
        var fields: [String: String] = [
            "id": "\"\(Fixed.uuid(1).uuidString)\"",
            "startedAt": "\"2026-05-28T20:26:40Z\"",
        ]
        fields[key] = value
        let workout = fields.sorted { $0.key < $1.key }.map { "\"\($0.key)\": \($0.value)" }.joined(separator: ", ")
        let error = backupError { _ = try BackupCoder.decode("{\(minimalHeader), \"workouts\": [{\(workout)}]}") }
        guard case let .malformed(path, reason) = error else {
            Issue.record("expected malformed, got \(String(describing: error))")
            return
        }
        #expect(path == expectedPath)
        #expect(!reason.isEmpty)
    }

    @Test func aBadValueDeepInsideIsReportedWithItsFullPath() throws {
        var object = try jsonObject(BackupFixtures.smallDocument())
        var workouts = try #require(object["workouts"] as? [[String: Any]])
        var exercises = try #require(workouts[0]["exercises"] as? [[String: Any]])
        var sets = try #require(exercises[0]["sets"] as? [[String: Any]])
        sets[1]["reps"] = "ten"
        exercises[0]["sets"] = sets
        workouts[0]["exercises"] = exercises
        object["workouts"] = workouts
        let data = try JSONSerialization.data(withJSONObject: object)
        let error = backupError { _ = try BackupCoder.decode(data) }
        guard case let .malformed(path, _) = error else {
            Issue.record("expected malformed, got \(String(describing: error))")
            return
        }
        #expect(path == "workouts[0].exercises[0].sets[1].reps")
        #expect(error?.description.contains("workouts[0].exercises[0].sets[1].reps") == true)
    }

    @Test func aRecordWithoutAnIDIsMalformed() {
        let error = backupError {
            _ = try BackupCoder.decode("{\(minimalHeader), \"exercises\": [{\"name\": \"No id\"}]}")
        }
        guard case let .malformed(path, reason) = error else {
            Issue.record("expected malformed, got \(String(describing: error))")
            return
        }
        #expect(path == "exercises[0].id")
        #expect(reason.contains("id"))
    }

    @Test func settingsMustBeTexts() {
        let error = backupError { _ = try BackupCoder.decode("{\(minimalHeader), \"settings\": {\"a\": 1}}") }
        guard case let .malformed(path, _) = error else {
            Issue.record("expected malformed, got \(String(describing: error))")
            return
        }
        #expect(path == "settings.a")
    }

    @Test func writingAnUnsupportedSchemaVersionIsRefused() {
        var document = BackupFixtures.smallDocument()
        document.schemaVersion = 2
        #expect(backupError { _ = try BackupCoder.encode(document) } == .unsupportedSchemaVersion(found: 2, supported: 1))
        document.schemaVersion = 0
        #expect(backupError { _ = try BackupCoder.encode(document) } == .invalidSchemaVersion(found: 0))
    }

    @Test func aNumberThatIsNotFiniteCannotBeWritten() {
        let set = SetRecord(id: Fixed.uuid(10), order: 0, weightKg: .nan, reps: 10, updatedAt: Fixed.now)
        let error = backupError { _ = try BackupCoder.encode(document(sets: [set])) }
        guard case let .unencodable(path, reason) = error else {
            Issue.record("expected unencodable, got \(String(describing: error))")
            return
        }
        #expect(path == "workouts[0].exercises[0].sets[0].weightKg")
        #expect(!reason.isEmpty)
    }

    @Test func aDateOutOfRangeCannotBeWritten() {
        let document = BackupDocument(exportedAt: Date(timeIntervalSinceReferenceDate: .infinity), appVersion: "")
        guard case let .unencodable(path, _) = backupError({ _ = try BackupCoder.encode(document) }) else {
            Issue.record("expected unencodable")
            return
        }
        #expect(path == "exportedAt")
    }

    @Test func errorsDescribeThemselves() {
        let errors: [BackupError] = [
            .invalidJSON(reason: "r"),
            .missingSchemaVersion,
            .invalidSchemaVersion(found: 0),
            .unsupportedSchemaVersion(found: 3, supported: 1),
            .malformed(path: "a[0].b", reason: "r"),
            .malformed(path: "", reason: "r"),
            .unencodable(path: "a", reason: "r"),
            .unencodable(path: "", reason: "r"),
        ]
        #expect(Set(errors.map(\.description)).count == errors.count)
        #expect(BackupError.unsupportedSchemaVersion(found: 3, supported: 1).description.contains("3"))
        #expect(BackupError.malformed(path: "a[0].b", reason: "r").description.contains("a[0].b"))
        requireSendable(BackupError.self)
    }

    @Test func pathTextJoinsKeysAndIndexes() {
        #expect(BackupCoder.pathText([]) == "")
        #expect(BackupCoder.pathText([BackupIndexKey(3)]) == "[3]")
    }
}

// MARK: - Canonical form

@Suite("Backup: canonical form")
struct BackupCanonicalTests {
    private func food(_ number: Int, _ name: String, at seconds: TimeInterval = 0) -> SavedFoodRecord {
        SavedFoodRecord(id: Fixed.uuid(number), name: name, updatedAt: Fixed.time(seconds))
    }

    private func set(_ number: Int, order: Int, reps: Int = 10, at seconds: TimeInterval = 0) -> SetRecord {
        SetRecord(id: Fixed.uuid(number), order: order, weightKg: 40, reps: reps, updatedAt: Fixed.time(seconds))
    }

    private func workoutExercise(_ number: Int, order: Int = 0, sets: [SetRecord] = [], at seconds: TimeInterval = 0) -> WorkoutExerciseRecord {
        WorkoutExerciseRecord(
            id: Fixed.uuid(number), exerciseID: Fixed.uuid(900), order: order, plannedSets: 3, repMin: 8, repMax: 12,
            restSeconds: 120, stepKg: 2.5, isFromPlan: false, sets: sets, updatedAt: Fixed.time(seconds)
        )
    }

    private func workout(_ number: Int, start: TimeInterval = 0, exercises: [WorkoutExerciseRecord] = [], cardio: [CardioRecord] = [], at seconds: TimeInterval = 0) -> WorkoutRecord {
        WorkoutRecord(
            id: Fixed.uuid(number), name: "W\(number)", colorHex: "#000000", startedAt: Fixed.time(start), status: .done,
            exercises: exercises, cardio: cardio, updatedAt: Fixed.time(seconds)
        )
    }

    private func cardio(_ number: Int, workoutID: UUID? = nil, date: TimeInterval = 0, minutes: Double = 10, at seconds: TimeInterval = 0) -> CardioRecord {
        CardioRecord(id: Fixed.uuid(number), workoutID: workoutID, date: Fixed.time(date), type: CardioType.walk, minutes: minutes, updatedAt: Fixed.time(seconds))
    }

    @Test func canonicalizingTwiceChangesNothing() {
        let once = BackupFixtures.largeDocument().contents.canonicalized()
        #expect(once.canonicalized() == once)
    }

    @Test func aCanonicalDocumentThatWasWrittenAndReadIsUnchanged() throws {
        let canonical = BackupFixtures.largeDocument(workoutCount: 30).canonicalized()
        #expect(try BackupCoder.decode(try BackupCoder.encode(canonical)) == canonical)
    }

    @Test(arguments: [21, 22, 23] as [UInt64])
    func theOrderOfTheInputDoesNotMatter(seed: UInt64) {
        let contents = BackupFixtures.largeDocument(workoutCount: 40).contents
        var random = SyntheticRandom(seed: seed)
        #expect(contents.shuffled(using: &random).canonicalized() == contents.canonicalized())
    }

    @Test func nothingIsLostOrInvented() {
        let contents = BackupFixtures.largeDocument().contents
        let canonical = contents.canonicalized()
        for entity in MergeEntity.allCases {
            #expect(canonical.count(of: entity) == contents.count(of: entity), "\(entity)")
            #expect(Set(canonical.allIDs(of: entity)) == Set(contents.allIDs(of: entity)), "\(entity)")
        }
        #expect(canonical.settings == contents.settings)
    }

    @Test func namesAreSortedByTheirBytes() {
        let contents = BackupContents(savedFoods: [
            food(1, "banana"), food(2, "Apple"), food(3, "apple"), food(4, "תפוח"), food(5, "Éclair"), food(6, ""), food(7, "apple 2"),
        ])
        #expect(contents.canonicalized().savedFoods.map(\.name) == ["", "Apple", "apple", "apple 2", "banana", "Éclair", "תפוח"])
    }

    @Test func equalKeysAreOrderedByUUID() {
        let contents = BackupContents(savedFoods: [food(3, "same"), food(1, "same"), food(2, "same")])
        #expect(contents.canonicalized().savedFoods.map(\.id) == [Fixed.uuid(1), Fixed.uuid(2), Fixed.uuid(3)])
    }

    @Test func topLevelRecordsHaveAFixedOrder() {
        let contents = BackupContents(
            plans: [
                PlanRecord(id: Fixed.uuid(1), name: "Second", isActive: false, sortOrder: 1, updatedAt: Fixed.now),
                PlanRecord(id: Fixed.uuid(2), name: "First", isActive: true, sortOrder: 0, updatedAt: Fixed.now),
            ],
            workouts: [workout(1, start: 300), workout(2, start: 100), workout(3, start: 200)],
            cardio: [cardio(11, date: 50), cardio(12, date: 10)],
            bodyMeasurements: [
                BodyMeasurementRecord(id: Fixed.uuid(21), date: Fixed.time(9), kind: .weight, value: 90, updatedAt: Fixed.now),
                BodyMeasurementRecord(id: Fixed.uuid(22), date: Fixed.time(3), kind: .waist, value: 90, updatedAt: Fixed.now),
            ],
            dailyNutrition: [
                DailyNutritionRecord(id: Fixed.uuid(31), dayKey: "2026-05-29", updatedAt: Fixed.now),
                DailyNutritionRecord(id: Fixed.uuid(32), dayKey: "2026-05-28", items: [
                    NutritionItemRecord(id: Fixed.uuid(41), name: "late", loggedAt: Fixed.time(900), updatedAt: Fixed.now),
                    NutritionItemRecord(id: Fixed.uuid(42), name: "early", loggedAt: Fixed.time(100), updatedAt: Fixed.now),
                ], updatedAt: Fixed.now),
            ],
            goals: [
                GoalRecord(id: Fixed.uuid(52), updatedAt: Fixed.now),
                GoalRecord(id: Fixed.uuid(51), updatedAt: Fixed.now),
            ]
        ).canonicalized()
        #expect(contents.plans.map(\.name) == ["First", "Second"])
        #expect(contents.workouts.map(\.id) == [Fixed.uuid(2), Fixed.uuid(3), Fixed.uuid(1)])
        #expect(contents.cardio.map(\.id) == [Fixed.uuid(12), Fixed.uuid(11)])
        #expect(contents.bodyMeasurements.map(\.id) == [Fixed.uuid(22), Fixed.uuid(21)])
        #expect(contents.dailyNutrition.map(\.dayKey) == ["2026-05-28", "2026-05-29"])
        #expect(contents.dailyNutrition.first?.items.map(\.name) == ["early", "late"])
        #expect(contents.goals.map(\.id) == [Fixed.uuid(51), Fixed.uuid(52)])
    }

    @Test func childrenAreSortedByTheirOrderField() {
        let contents = BackupContents(workouts: [
            workout(1, exercises: [
                workoutExercise(20, order: 2),
                workoutExercise(21, order: 0, sets: [set(30, order: 2), set(31, order: 0), set(32, order: 1)]),
                workoutExercise(22, order: 1),
            ]),
        ]).canonicalized()
        #expect(contents.workouts[0].exercises.map(\.id) == [Fixed.uuid(21), Fixed.uuid(22), Fixed.uuid(20)])
        #expect(contents.workouts[0].exercises[0].sets.map(\.id) == [Fixed.uuid(31), Fixed.uuid(32), Fixed.uuid(30)])
        // The stored order values are kept as they are, not renumbered.
        #expect(contents.workouts[0].exercises.map(\.order) == [0, 1, 2])
    }

    @Test func childrenWithTheSameOrderKeepTheirArrayOrder() {
        let sets = [set(33, order: 0), set(31, order: 0), set(32, order: 0)]
        let contents = BackupContents(workouts: [workout(1, exercises: [workoutExercise(20, sets: sets)])]).canonicalized()
        #expect(contents.workouts[0].exercises[0].sets.map(\.id) == sets.map(\.id))
        #expect(contents.workouts[0].exercises[0].sets.map(\.id) == contents.workouts[0].exercises[0].orderedSets.map(\.id))
    }

    @Test func planDaysAndItemsAreSorted() {
        let plan = PlanRecord(id: Fixed.uuid(1), name: "P", isActive: true, days: [
            PlanDayRecord(id: Fixed.uuid(11), name: "B", colorHex: "#000000", sortOrder: 1, updatedAt: Fixed.now),
            PlanDayRecord(id: Fixed.uuid(12), name: "A", colorHex: "#000000", sortOrder: 0, items: [
                PlanItemRecord(id: Fixed.uuid(21), exerciseID: Fixed.uuid(900), order: 1, plannedSets: 3, updatedAt: Fixed.now),
                PlanItemRecord(id: Fixed.uuid(22), exerciseID: Fixed.uuid(900), order: 0, plannedSets: 3, updatedAt: Fixed.now),
            ], updatedAt: Fixed.now),
        ], updatedAt: Fixed.now)
        let canonical = BackupContents(plans: [plan]).canonicalized()
        #expect(canonical.plans[0].days.map(\.name) == ["A", "B"])
        #expect(canonical.plans[0].days[0].items.map(\.id) == [Fixed.uuid(22), Fixed.uuid(21)])
    }

    @Test func ofTwoRecordsWithOneUUIDTheNewerIsKept() {
        let older = food(1, "older", at: 10)
        let newer = food(1, "newer", at: 20)
        #expect(BackupContents(savedFoods: [older, newer]).canonicalized().savedFoods == [newer])
        #expect(BackupContents(savedFoods: [newer, older]).canonicalized().savedFoods == [newer])
    }

    @Test func ofTwoRecordsWithOneUUIDAndOneTimeTheFirstIsKept() {
        let first = food(1, "first", at: 10)
        let second = food(1, "second", at: 10)
        #expect(BackupContents(savedFoods: [first, second]).canonicalized().savedFoods == [first])
    }

    @Test func aSetListedUnderTwoExercisesStaysOnlyUnderTheNewerOne() {
        let contents = BackupContents(workouts: [
            workout(1, exercises: [
                workoutExercise(20, order: 0, sets: [set(30, order: 0, reps: 8, at: 10)]),
                workoutExercise(21, order: 1, sets: [set(30, order: 0, reps: 9, at: 20)]),
            ]),
        ]).canonicalized()
        #expect(contents.workouts[0].exercises[0].sets.isEmpty)
        #expect(contents.workouts[0].exercises[1].sets.map(\.reps) == [9])
        #expect(contents.count(of: .set) == 1)
    }

    @Test func cardioInsideAWorkoutGetsThatWorkoutsID() {
        let contents = BackupContents(workouts: [
            workout(1, cardio: [cardio(10, workoutID: nil), cardio(11, workoutID: Fixed.uuid(77), date: 5)]),
        ]).canonicalized()
        #expect(contents.workouts[0].cardio.map(\.workoutID) == [Fixed.uuid(1), Fixed.uuid(1)])
        #expect(contents.cardio.isEmpty)
    }

    @Test func topLevelCardioThatNamesAWorkoutMovesIntoIt() {
        let contents = BackupContents(
            workouts: [workout(1, cardio: [cardio(10, date: 50)])],
            cardio: [cardio(11, workoutID: Fixed.uuid(1), date: 20), cardio(12)]
        ).canonicalized()
        #expect(contents.workouts[0].cardio.map(\.id) == [Fixed.uuid(11), Fixed.uuid(10)])
        #expect(contents.cardio.map(\.id) == [Fixed.uuid(12)])
    }

    @Test func topLevelCardioThatNamesAMissingWorkoutStandsAlone() {
        let contents = BackupContents(cardio: [cardio(11, workoutID: Fixed.uuid(404))]).canonicalized()
        #expect(contents.cardio.map(\.id) == [Fixed.uuid(11)])
        #expect(contents.cardio.first?.workoutID == nil)
    }

    @Test func cardioListedInsideAndOutsideAWorkoutIsKeptOnce() {
        let inside = cardio(10, minutes: 10, at: 5)
        let outsideSameTime = cardio(10, minutes: 99, at: 5)
        let outsideNewer = cardio(10, minutes: 20, at: 6)

        let tie = BackupContents(workouts: [workout(1, cardio: [inside])], cardio: [outsideSameTime]).canonicalized()
        #expect(tie.workouts[0].cardio.map(\.minutes) == [10])
        #expect(tie.cardio.isEmpty)

        let newer = BackupContents(workouts: [workout(1, cardio: [inside])], cardio: [outsideNewer]).canonicalized()
        #expect(newer.workouts[0].cardio.isEmpty)
        #expect(newer.cardio.map(\.minutes) == [20])
    }

    @Test func countsAndEmptiness() {
        #expect(BackupContents().isEmpty)
        #expect(!BackupContents(settings: ["a": "b"]).isEmpty)
        #expect(!BackupContents(goals: [GoalRecord(id: Fixed.uuid(1), updatedAt: Fixed.now)]).isEmpty)
        let small = BackupFixtures.smallDocument().contents
        let expected: [MergeEntity: Int] = [
            .exercise: 1, .plan: 1, .planDay: 1, .planItem: 1, .workout: 1, .workoutExercise: 1, .set: 2, .cardio: 2,
            .bodyMeasurement: 1, .dailyNutrition: 1, .nutritionItem: 1, .savedFood: 1, .goal: 1, .setting: 1,
        ]
        for entity in MergeEntity.allCases {
            #expect(small.count(of: entity) == expected[entity], "\(entity)")
        }
        for entity in MergeEntity.allCases where entity != .setting {
            #expect(BackupFixtures.largeDocument().contents.count(of: entity) == BackupFixtures.largeDocument().contents.allIDs(of: entity).count)
        }
    }

    @Test func documentForwardsToItsContents() {
        var document = BackupDocument(exportedAt: Fixed.now, appVersion: "v")
        let small = BackupFixtures.smallDocument().contents
        document.exercises = small.exercises
        document.plans = small.plans
        document.workouts = small.workouts
        document.cardio = small.cardio
        document.bodyMeasurements = small.bodyMeasurements
        document.dailyNutrition = small.dailyNutrition
        document.savedFoods = small.savedFoods
        document.goals = small.goals
        document.settings = small.settings
        #expect(document.contents == small)
        #expect(document.exercises == small.exercises)
        #expect(document.workouts == small.workouts)
        #expect(document.schemaVersion == BackupDocument.currentSchemaVersion)
        #expect(document.canonicalized().exportedAt == Fixed.now)
        #expect(document.canonicalized().appVersion == "v")
        #expect(document.canonicalized().contents == small.canonicalized())
        requireSendable(BackupDocument.self)
        requireSendable(BackupContents.self)
    }
}
