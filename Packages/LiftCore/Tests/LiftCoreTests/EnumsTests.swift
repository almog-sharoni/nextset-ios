import Foundation
import Testing
@testable import LiftCore

@Suite("Enums")
struct EnumsTests {
    // MARK: Raw values are part of the backup format and must never change.

    @Test func muscleGroupRawValues() {
        #expect(MuscleGroup.allCases.map(\.rawValue) == [
            "chest", "back", "shoulders", "sideDelts", "rearDelts", "biceps", "triceps", "forearms",
            "quads", "hamstrings", "glutes", "calves", "abs", "other",
        ])
    }

    @Test func equipmentRawValues() {
        #expect(Equipment.allCases.map(\.rawValue) == [
            "machine", "cable", "dumbbell", "barbell", "kettlebell", "bodyweight", "smithMachine",
            "band", "other",
        ])
    }

    @Test func loadTypeRawValues() {
        #expect(LoadType.allCases.map(\.rawValue) == [
            "total", "perHand", "perLeg", "platesOnly", "assistance",
        ])
    }

    @Test func setTypeRawValues() {
        #expect(SetType.allCases.map(\.rawValue) == ["warmup", "working", "drop", "failure"])
    }

    @Test func workoutStatusRawValues() {
        #expect(WorkoutStatus.allCases.map(\.rawValue) == ["open", "done"])
    }

    @Test func measurementKindRawValues() {
        #expect(MeasurementKind.allCases.map(\.rawValue) == ["weight", "waist", "other"])
    }

    @Test func cardioTypeRawValues() {
        #expect(CardioType.allCases.map(\.rawValue) == [
            "walk", "run", "treadmill", "bike", "elliptical", "stairs", "rower", "swim", "other",
        ])
    }

    @Test func weightUnitRawValues() {
        #expect(WeightUnit.allCases.map(\.rawValue) == ["kg", "lb"])
    }

    @Test func suggestionKindRawValues() {
        #expect(SuggestionKind.allCases.map(\.rawValue) == ["increase", "hold", "firstTime"])
    }

    // MARK: Fallbacks

    @Test func fallbacks() {
        #expect(MuscleGroup.unknownFallback == .other)
        #expect(Equipment.unknownFallback == .other)
        #expect(LoadType.unknownFallback == .total)
        #expect(SetType.unknownFallback == .working)
        #expect(WorkoutStatus.unknownFallback == .open)
        #expect(MeasurementKind.unknownFallback == .other)
        #expect(CardioType.unknownFallback == .other)
        #expect(WeightUnit.unknownFallback == .kg)
        #expect(SuggestionKind.unknownFallback == .hold)
    }

    /// Encodes every case, decodes it back, then decodes unknown and malformed values.
    private func checkCoding<E: LenientStringEnum>(
        _ type: E.Type,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        // Every case encodes as its plain raw string and decodes back to itself.
        let encoded = try TestJSON.string(Array(E.allCases))
        let expected = "[" + E.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",") + "]"
        #expect(encoded == expected, sourceLocation: sourceLocation)
        #expect(
            try TestJSON.decode([E].self, from: encoded) == Array(E.allCases),
            sourceLocation: sourceLocation
        )

        // Unknown strings, wrong case, empty strings and non-strings fall back without throwing.
        let malformed = #"["somethingNew", "", "CHEST", " kg", 7, 2.5, true, {"a": 1}, ["x"]]"#
        let decoded = try TestJSON.decode([E].self, from: malformed)
        #expect(decoded == Array(repeating: E.unknownFallback, count: 9), sourceLocation: sourceLocation)

        // `init(lenient:)` follows the same rule for raw strings from storage.
        for value in E.allCases {
            #expect(E(lenient: value.rawValue) == value, sourceLocation: sourceLocation)
        }
        #expect(E(lenient: nil) == E.unknownFallback, sourceLocation: sourceLocation)
        #expect(E(lenient: "somethingNew") == E.unknownFallback, sourceLocation: sourceLocation)
    }

    @Test func muscleGroupCoding() throws { try checkCoding(MuscleGroup.self) }
    @Test func equipmentCoding() throws { try checkCoding(Equipment.self) }
    @Test func loadTypeCoding() throws { try checkCoding(LoadType.self) }
    @Test func setTypeCoding() throws { try checkCoding(SetType.self) }
    @Test func workoutStatusCoding() throws { try checkCoding(WorkoutStatus.self) }
    @Test func measurementKindCoding() throws { try checkCoding(MeasurementKind.self) }
    @Test func cardioTypeCoding() throws { try checkCoding(CardioType.self) }
    @Test func weightUnitCoding() throws { try checkCoding(WeightUnit.self) }
    @Test func suggestionKindCoding() throws { try checkCoding(SuggestionKind.self) }

    @Test func enumsWorkAsDictionaryValuesAndOptionals() throws {
        struct Box: Codable, Equatable {
            var unit: WeightUnit?
            var byName: [String: LoadType]
        }
        let decoded = try TestJSON.decode(
            Box.self,
            from: #"{"unit": null, "byName": {"a": "perHand", "b": "future"}}"#
        )
        #expect(decoded == Box(unit: nil, byName: ["a": .perHand, "b": .total]))
        let unknownUnit = try TestJSON.decode(Box.self, from: #"{"unit": "stone", "byName": {}}"#)
        #expect(unknownUnit.unit == .kg)
    }

    // MARK: Helpers

    @Test func onlyWorkingSetsCountTowardsProgression() {
        #expect(SetType.working.countsTowardsProgression)
        #expect(!SetType.warmup.countsTowardsProgression)
        #expect(!SetType.drop.countsTowardsProgression)
        #expect(!SetType.failure.countsTowardsProgression)
    }

    @Test func onlyAssistanceInvertsProgress() {
        #expect(LoadType.assistance.lessWeightIsProgress)
        for loadType in LoadType.allCases where loadType != .assistance {
            #expect(!loadType.lessWeightIsProgress)
        }
    }

    @Test func enumsAreSendable() {
        requireSendable(MuscleGroup.self)
        requireSendable(Equipment.self)
        requireSendable(LoadType.self)
        requireSendable(SetType.self)
        requireSendable(WorkoutStatus.self)
        requireSendable(MeasurementKind.self)
        requireSendable(CardioType.self)
        requireSendable(WeightUnit.self)
        requireSendable(SuggestionKind.self)
    }
}
